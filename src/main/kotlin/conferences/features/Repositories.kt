package conferences.features

import conferences.common.asDate
import conferences.common.asLocalDateTime
import conferences.common.asPrice
import conferences.common.checkInput
import conferences.common.optionalText
import conferences.common.paidType
import conferences.common.positiveId
import conferences.common.positiveNumber
import conferences.common.registrationStatus
import conferences.common.requiredText
import conferences.database.Conferences
import conferences.database.CrudRepository
import conferences.database.DatabaseAccess
import conferences.database.EntityRepository
import conferences.database.Participants
import conferences.database.Registrations
import conferences.database.Reports
import conferences.database.Rooms
import conferences.database.Sessions
import conferences.database.Tickets
import org.jetbrains.exposed.v1.core.Column
import org.jetbrains.exposed.v1.core.Op
import org.jetbrains.exposed.v1.core.eq
import org.jetbrains.exposed.v1.core.greaterEq
import org.jetbrains.exposed.v1.core.like
import org.jetbrains.exposed.v1.core.lowerCase
import org.jetbrains.exposed.v1.core.or
import java.util.Locale

class Repositories(database: DatabaseAccess) {
    val conferences = CrudRepository<ConferenceInput, Conference>(
        database, Conferences,
        map = { row ->
            Conference(
                row[Conferences.id], row[Conferences.name], row[Conferences.startDate].toString(),
                row[Conferences.endDate].toString(), row[Conferences.location], row[Conferences.basePrice].toPlainString(),
                row[Conferences.description],
            )
        },
        write = { row, input ->
            val start = input.startDate.asDate("startDate")
            val end = input.endDate.asDate("endDate")
            checkInput(!end.isBefore(start), "endDate must be on or after startDate")
            row[Conferences.name] = input.name.requiredText("name", 200)
            row[Conferences.description] = input.description.optionalText("description", 4000)
            row[Conferences.startDate] = start
            row[Conferences.endDate] = end
            row[Conferences.location] = input.location.requiredText("location", 200)
            row[Conferences.basePrice] = input.basePrice.asPrice()
        },
        filters = mapOf(
            "q" to textFilter(Conferences.name, Conferences.location),
            "startFrom" to { Conferences.startDate greaterEq it.asDate("startFrom") },
        ),
        sorts = mapOf("name" to Conferences.name, "startDate" to Conferences.startDate),
    )

    val participants = CrudRepository<ParticipantInput, Participant>(
        database, Participants,
        map = { row ->
            Participant(
                row[Participants.id], row[Participants.firstName], row[Participants.lastName],
                row[Participants.email], row[Participants.organization],
            )
        },
        write = { row, input ->
            val email = input.email.requiredText("email", 100)
            checkInput(Regex("[^\\s@]+@[^\\s@]+").matches(email), "email must contain a local part and a domain")
            row[Participants.firstName] = input.firstName.requiredText("firstName", 30)
            row[Participants.lastName] = input.lastName.requiredText("lastName", 40)
            row[Participants.email] = email
            row[Participants.organization] = input.organization.optionalText("organization", 50)
        },
        filters = mapOf("q" to textFilter(Participants.firstName, Participants.lastName, Participants.email)),
        sorts = mapOf("lastName" to Participants.lastName, "email" to Participants.email),
    )

    val rooms = CrudRepository<RoomInput, Room>(
        database, Rooms,
        map = { row -> Room(row[Rooms.id], row[Rooms.name], row[Rooms.building], row[Rooms.capacity]) },
        write = { row, input ->
            row[Rooms.name] = input.name.requiredText("name", 100)
            row[Rooms.building] = input.building.requiredText("building", 100)
            row[Rooms.capacity] = input.capacity.positiveNumber("capacity")
        },
        filters = mapOf("q" to textFilter(Rooms.name, Rooms.building)),
        sorts = mapOf("name" to Rooms.name, "capacity" to Rooms.capacity),
    )

    val sessions = CrudRepository<SessionInput, Session>(
        database, Sessions,
        map = { row ->
            Session(
                row[Sessions.id], row[Sessions.conferenceId], row[Sessions.roomId], row[Sessions.title],
                row[Sessions.startTime].toString(), row[Sessions.endTime].toString(), row[Sessions.capacity],
            )
        },
        write = { row, input ->
            val start = input.startTime.asLocalDateTime("startTime")
            val end = input.endTime.asLocalDateTime("endTime")
            checkInput(end.isAfter(start), "endTime must be after startTime")
            row[Sessions.conferenceId] = input.conferenceId.positiveId("conferenceId")
            row[Sessions.roomId] = input.roomId.positiveId("roomId")
            row[Sessions.title] = input.title.requiredText("title", 200)
            row[Sessions.startTime] = start
            row[Sessions.endTime] = end
            row[Sessions.capacity] = input.capacity.positiveNumber("capacity")
        },
        filters = mapOf(
            "q" to textFilter(Sessions.title),
            "conferenceId" to { Sessions.conferenceId eq it.positiveId("conferenceId") },
            "roomId" to { Sessions.roomId eq it.positiveId("roomId") },
        ),
        sorts = mapOf("title" to Sessions.title, "startTime" to Sessions.startTime, "capacity" to Sessions.capacity),
    )

    val reports = CrudRepository<ReportInput, Report>(
        database, Reports,
        map = { row ->
            Report(
                row[Reports.id], row[Reports.sessionId], row[Reports.speakerId], row[Reports.title],
                row[Reports.durationMinutes], row[Reports.description],
            )
        },
        write = { row, input ->
            row[Reports.sessionId] = input.sessionId.positiveId("sessionId")
            row[Reports.speakerId] = input.speakerId.positiveId("speakerId")
            row[Reports.title] = input.title.requiredText("title", 200)
            row[Reports.durationMinutes] = input.durationMinutes.positiveNumber("durationMinutes")
            row[Reports.description] = input.description.optionalText("description", 4000)
        },
        filters = mapOf(
            "q" to textFilter(Reports.title),
            "sessionId" to { Reports.sessionId eq it.positiveId("sessionId") },
            "speakerId" to { Reports.speakerId eq it.positiveId("speakerId") },
        ),
        sorts = mapOf("title" to Reports.title, "durationMinutes" to Reports.durationMinutes),
    )

    val registrations = CrudRepository<RegistrationInput, Registration>(
        database, Registrations,
        map = { row ->
            Registration(
                row[Registrations.id], row[Registrations.participantId], row[Registrations.conferenceId],
                row[Registrations.status],
            )
        },
        write = { row, input ->
            checkInput(input.status.registrationStatus() != "cancelled", "Use the cancellation operation")
            row[Registrations.participantId] = input.participantId.positiveId("participantId")
            row[Registrations.conferenceId] = input.conferenceId.positiveId("conferenceId")
            row[Registrations.status] = input.status
        },
        filters = mapOf(
            "conferenceId" to { Registrations.conferenceId eq it.positiveId("conferenceId") },
            "participantId" to { Registrations.participantId eq it.positiveId("participantId") },
            "status" to { Registrations.status eq it.registrationStatus() },
        ),
        sorts = mapOf("status" to Registrations.status),
    )

    val tickets = EntityRepository(
        database, Tickets,
        map = { row ->
            Ticket(
                row[Tickets.id], row[Tickets.registrationId], row[Tickets.paidPrice].toPlainString(),
                row[Tickets.purchasedAt].toString(), row[Tickets.paidType],
            )
        },
        filters = mapOf(
            "registrationId" to { Tickets.registrationId eq it.positiveId("registrationId") },
            "paidType" to { Tickets.paidType eq it.paidType() },
        ),
        sorts = mapOf("purchasedAt" to Tickets.purchasedAt, "paidPrice" to Tickets.paidPrice),
    )
}

private fun textFilter(vararg columns: Column<String>): (String) -> Op<Boolean> = { input ->
    val value = input.requiredText("q", 200).lowercase(Locale.ROOT)
    val escaped = value.replace("\\", "\\\\").replace("%", "\\%").replace("_", "\\_")
    columns.map<Column<String>, Op<Boolean>> { it.lowerCase() like "%$escaped%" }.reduce { left, right -> left or right }
}
