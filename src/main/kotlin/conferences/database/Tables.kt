package conferences.database

import org.jetbrains.exposed.v1.core.Table
import org.jetbrains.exposed.v1.javatime.date
import org.jetbrains.exposed.v1.javatime.datetime

open class EntityTable(name: String) : Table(name) {
    val id = long("id").autoIncrement()
    override val primaryKey = PrimaryKey(id)
}

object Conferences : EntityTable("conferences") {
    val name = varchar("name", 200)
    val description = text("description", eagerLoading = true).nullable()
    val startDate = date("start_date")
    val endDate = date("end_date")
    val location = varchar("location", 200)
    val basePrice = decimal("base_price", 10, 2)
}

object Participants : EntityTable("participants") {
    val firstName = varchar("first_name", 30)
    val lastName = varchar("last_name", 40)
    val email = varchar("email", 100)
    val organization = varchar("organization", 50).nullable()
}

object Rooms : EntityTable("rooms") {
    val name = varchar("name", 100)
    val building = varchar("building", 100)
    val capacity = integer("capacity")
}

object Sessions : EntityTable("sessions") {
    val conferenceId = long("conference_id")
    val roomId = long("room_id")
    val title = varchar("title", 200)
    val startTime = datetime("start_time")
    val endTime = datetime("end_time")
    val capacity = integer("capacity")
}

object Reports : EntityTable("reports") {
    val sessionId = long("session_id")
    val speakerId = long("speaker_id")
    val title = varchar("title", 200)
    val description = text("description", eagerLoading = true).nullable()
    val durationMinutes = integer("duration_minutes")
}

object Registrations : EntityTable("registrations") {
    val participantId = long("participant_id")
    val conferenceId = long("conference_id")
    val status = varchar("status", 20)
}

object Tickets : EntityTable("tickets") {
    val registrationId = long("registration_id")
    val paidPrice = decimal("paid_price", 11, 2)
    val purchasedAt = datetime("date")
    val paidType = varchar("paid_type", 10)
}

object Bookings : Table("session_registrations") {
    val sessionId = long("session_id")
    val registrationId = long("registration_id")
    override val primaryKey = PrimaryKey(sessionId, registrationId)
}
