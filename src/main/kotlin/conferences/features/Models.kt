package conferences.features

import kotlinx.serialization.Serializable

@Serializable
data class ConferenceInput(
    val name: String,
    val startDate: String,
    val endDate: String,
    val location: String,
    val basePrice: String,
    val description: String? = null,
)

@Serializable
data class Conference(
    val id: Long,
    val name: String,
    val startDate: String,
    val endDate: String,
    val location: String,
    val basePrice: String,
    val description: String?,
)

@Serializable
data class ParticipantInput(
    val firstName: String,
    val lastName: String,
    val email: String,
    val organization: String? = null,
)

@Serializable
data class Participant(
    val id: Long,
    val firstName: String,
    val lastName: String,
    val email: String,
    val organization: String?,
)

@Serializable
data class RoomInput(val name: String, val building: String, val capacity: Int)

@Serializable
data class Room(val id: Long, val name: String, val building: String, val capacity: Int)

@Serializable
data class SessionInput(
    val conferenceId: Long,
    val roomId: Long,
    val title: String,
    val startTime: String,
    val endTime: String,
    val capacity: Int,
)

@Serializable
data class Session(
    val id: Long,
    val conferenceId: Long,
    val roomId: Long,
    val title: String,
    val startTime: String,
    val endTime: String,
    val capacity: Int,
)

@Serializable
data class ReportInput(
    val sessionId: Long,
    val speakerId: Long,
    val title: String,
    val durationMinutes: Int,
    val description: String? = null,
)

@Serializable
data class Report(
    val id: Long,
    val sessionId: Long,
    val speakerId: Long,
    val title: String,
    val durationMinutes: Int,
    val description: String?,
)

@Serializable
data class RegistrationInput(val participantId: Long, val conferenceId: Long, val status: String = "registered")

@Serializable
data class Registration(val id: Long, val participantId: Long, val conferenceId: Long, val status: String)

@Serializable
data class Ticket(
    val id: Long,
    val registrationId: Long,
    val paidPrice: String,
    val purchasedAt: String,
    val paidType: String,
)

@Serializable
data class Booking(val sessionId: Long, val registrationId: Long)

@Serializable
data class PurchaseInput(val participantId: Long, val conferenceId: Long, val paidType: String)

@Serializable
data class BookingInput(val registrationId: Long)

@Serializable
data class ProgramInput(val sessions: List<ProgramSessionInput>)

@Serializable
data class ProgramSessionInput(
    val roomId: Long,
    val title: String,
    val startTime: String,
    val endTime: String,
    val capacity: Int,
    val reports: List<ProgramReportInput>,
)

@Serializable
data class ProgramReportInput(
    val speakerId: Long,
    val title: String,
    val durationMinutes: Int,
    val description: String? = null,
)

@Serializable
data class Program(val conferenceId: Long, val sessions: List<ProgramSession>)

@Serializable
data class ProgramSession(val session: Session, val reports: List<Report>)
