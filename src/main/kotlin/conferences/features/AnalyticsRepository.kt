package conferences.features

import conferences.common.MissingEntity
import conferences.common.Page
import conferences.common.Pagination
import conferences.database.DatabaseAccess
import conferences.database.jdbcConnection
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonObject

class AnalyticsRepository(private val database: DatabaseAccess) {
    private val reports = mapOf(
        "conference-revenue" to loadQuery("01_conference_revenue.sql"),
        "session-popularity" to loadQuery("02_session_popularity.sql"),
        "conference-attendance" to loadQuery("03_conference_attendance.sql"),
        "room-utilization" to loadQuery("04_room_utilization.sql"),
        "ticket-sales-trend" to loadQuery("05_ticket_sales_trend.sql"),
        "repeat-speakers" to loadQuery("06_repeat_speakers.sql"),
        "paid-without-bookings" to loadQuery("07_paid_without_bookings.sql"),
        "conferences-without-program" to loadQuery("08_conferences_without_program.sql"),
        "registration-summary" to "SELECT * FROM conference_registration_summary ORDER BY conference_id",
        "session-availability" to "SELECT * FROM session_availability ORDER BY session_id",
        "conference-statistics" to "SELECT * FROM conference_statistics ORDER BY conference_id",
    )

    suspend fun report(name: String, pagination: Pagination): Page<JsonObject> {
        val sql = reports[name] ?: throw MissingEntity("Unknown analytics report '$name'")
        return database.query {
            jdbcConnection.prepareStatement("SELECT row_to_json(report) FROM ($sql LIMIT ? OFFSET ?) report")
                .use { statement ->
                    statement.setInt(1, pagination.limit)
                    statement.setLong(2, pagination.offset)
                    statement.executeQuery().use { rows ->
                        pagination.page(buildList {
                            while (rows.next()) add(Json.parseToJsonElement(rows.getString(1)).jsonObject)
                        })
                    }
                }
        }
    }

    suspend fun refreshConferenceStatistics(): Unit = database.query {
        jdbcConnection.createStatement().use { it.execute("CALL refresh_conference_statistics()") }
    }

    private fun loadQuery(file: String): String = requireNotNull(javaClass.getResource("/analytics/$file"))
        .readText().trim().removeSuffix(";")
}
