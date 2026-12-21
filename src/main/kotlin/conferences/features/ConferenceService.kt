package conferences.features

import conferences.common.MissingEntity
import conferences.common.Page
import conferences.common.Pagination
import conferences.common.checkInput
import conferences.common.paidType
import conferences.common.positiveId
import conferences.database.Bookings
import conferences.database.Conferences
import conferences.database.DatabaseAccess
import conferences.database.Sessions
import conferences.database.jdbcConnection
import org.jetbrains.exposed.v1.core.SortOrder
import org.jetbrains.exposed.v1.core.eq
import org.jetbrains.exposed.v1.jdbc.select
import org.jetbrains.exposed.v1.jdbc.selectAll
import java.sql.Connection
import java.sql.ResultSet
import java.time.LocalDateTime

class ConferenceService(
    private val database: DatabaseAccess,
    private val repositories: Repositories,
) {
    suspend fun purchase(input: PurchaseInput): Ticket {
        val participantId = input.participantId.positiveId("participantId")
        val conferenceId = input.conferenceId.positiveId("conferenceId")
        val paidType = input.paidType.paidType()
        return database.query {
            jdbcConnection.firstRow("SELECT * FROM register_with_ticket(?, ?, ?)", participantId, conferenceId, paidType) {
                Ticket(
                    it.getLong("id"), it.getLong("registration_id"), it.getBigDecimal("paid_price").toPlainString(),
                    it.getObject("date", LocalDateTime::class.java).toString(), it.getString("paid_type"),
                )
            }
        }
    }

    suspend fun cancel(registrationId: Long): Registration = database.query {
        jdbcConnection.firstRow("SELECT * FROM cancel_conference_registration(?)", registrationId) {
            Registration(
                it.getLong("id"), it.getLong("participant_id"), it.getLong("conference_id"), it.getString("status"),
            )
        }
    }

    suspend fun book(sessionId: Long, input: BookingInput): Booking {
        val registrationId = input.registrationId.positiveId("registrationId")
        return database.query {
            jdbcConnection.firstRow("SELECT * FROM book_session(?, ?)", sessionId, registrationId) {
                Booking(it.getLong("session_id"), it.getLong("registration_id"))
            }
        }
    }

    suspend fun bookings(sessionId: Long, pagination: Pagination): Page<Booking> = database.query {
        if (Sessions.select(Sessions.id).where { Sessions.id eq sessionId }.firstOrNull() == null) {
            throw MissingEntity("Session $sessionId was not found")
        }
        val items = Bookings.selectAll().where { Bookings.sessionId eq sessionId }
            .orderBy(Bookings.registrationId, SortOrder.ASC).limit(pagination.limit).offset(pagination.offset)
            .map { Booking(it[Bookings.sessionId], it[Bookings.registrationId]) }
        pagination.page(items)
    }

    suspend fun addProgram(conferenceId: Long, input: ProgramInput): Program {
        checkInput(input.sessions.isNotEmpty(), "Provide at least one session")
        return database.query {
            if (Conferences.select(Conferences.id).where { Conferences.id eq conferenceId }.firstOrNull() == null) {
                throw MissingEntity("Conference $conferenceId was not found")
            }
            val sessions = input.sessions.map { entry ->
                val session = repositories.sessions.insert(
                    SessionInput(conferenceId, entry.roomId, entry.title, entry.startTime, entry.endTime, entry.capacity),
                )
                val reports = entry.reports.map { report ->
                    repositories.reports.insert(
                        ReportInput(session.id, report.speakerId, report.title, report.durationMinutes, report.description),
                    )
                }
                ProgramSession(session, reports)
            }
            Program(conferenceId, sessions)
        }
    }
}

private fun <T> Connection.firstRow(sql: String, vararg arguments: Any, map: (ResultSet) -> T): T =
    prepareStatement(sql).use { statement ->
        arguments.forEachIndexed { index, argument -> statement.setObject(index + 1, argument) }
        statement.executeQuery().use { rows ->
            check(rows.next()) { "A database operation returned no result" }
            map(rows)
        }
    }
