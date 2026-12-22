package conferences

import io.ktor.client.HttpClient
import io.ktor.client.request.request
import io.ktor.client.request.setBody
import io.ktor.client.statement.bodyAsText
import io.ktor.http.ContentType
import io.ktor.http.HttpMethod
import io.ktor.http.HttpStatusCode
import io.ktor.http.contentType
import io.ktor.server.testing.testApplication
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long
import org.junit.jupiter.api.AfterAll
import org.junit.jupiter.api.Assertions.assertEquals
import org.junit.jupiter.api.Assertions.assertFalse
import org.junit.jupiter.api.Assertions.assertTrue
import org.junit.jupiter.api.BeforeAll
import org.junit.jupiter.api.BeforeEach
import org.junit.jupiter.api.Test
import org.junit.jupiter.api.TestInstance
import org.junit.jupiter.api.assertThrows
import org.junit.jupiter.params.ParameterizedTest
import org.junit.jupiter.params.provider.ValueSource
import java.math.BigDecimal
import java.sql.Connection
import java.sql.SQLException
import java.util.concurrent.CountDownLatch
import java.util.concurrent.Executors
import java.util.concurrent.TimeUnit

@TestInstance(TestInstance.Lifecycle.PER_CLASS)
class ConferenceIntegrationTest {
    private val db = IntegrationDatabase()

    @BeforeAll
    fun start() = db.start()

    @BeforeEach
    fun clear() = db.clear()

    @AfterAll
    fun stop() = db.close()

    @Test
    fun `crud filters ordering pagination and validation through the application role`() = testApplication {
        application { conferenceModule(db.access) }
        val datestamp = today.plusDays(5)
        val conference = """{"name":"Kotlin","startDate":"$datestamp","endDate":"$datestamp","location":"Moscow","basePrice":"1500"}"""
        val conferenceId = client.post("/conferences", conference).id()
        val person = """{"firstName":"Ada","lastName":"Lovelace","email":"ada@example.test"}"""
        val personId = client.post("/participants", person).id()
        val room = """{"name":"Hall","building":"Campus","capacity":20}"""
        val roomId = client.post("/rooms", room).id()
        val session = """{"conferenceId":$conferenceId,"roomId":$roomId,"title":"SQL","startTime":"${datestamp}T10:00","endTime":"${datestamp}T11:00","capacity":5}"""
        val sessionId = client.post("/sessions", session).id()
        val report = """{"sessionId":$sessionId,"speakerId":$personId,"title":"Transactions","durationMinutes":20}"""
        val reportId = client.post("/reports", report).id()
        val registration = """{"participantId":$personId,"conferenceId":$conferenceId}"""
        val registrationId = client.post("/registrations", registration).id()

        val entities = listOf(
            "/registrations/$registrationId" to registration.replace("}", ""","status":"attended"}"""),
            "/reports/$reportId" to report.replace("20", "25"),
            "/sessions/$sessionId" to session.replace("\"capacity\":5", "\"capacity\":6"),
            "/rooms/$roomId" to room.replace("20", "21"),
            "/participants/$personId" to person.replace("Lovelace", "Byron"),
            "/conferences/$conferenceId" to conference.replace("Kotlin", "Kotlin Dev"),
        )
        for ((path, updated) in entities) {
            assertEquals(path.substringAfterLast('/').toLong(), client.get(path).id())
            val replaced = client.call(HttpMethod.Put, path, HttpStatusCode.OK, updated)
            assertEquals(replaced, client.get(path))
        }
        client.post("/conferences", conference.replace("Kotlin", "Kotlin Workshop"))
        val filtered = client.get("/conferences?q=Kotlin&sort=name&order=desc&limit=1&offset=1")
        assertEquals(conferenceId, filtered.items().single().id())
        assertEquals(1L, filtered.number("offset"))
        assertEquals(reportId, client.get("/reports?sessionId=$sessionId&speakerId=$personId").items().single().id())
        assertEquals("invalid_request", client.error("/conferences?limit=0", HttpStatusCode.BadRequest))
        client.call(HttpMethod.Post, "/participants", HttpStatusCode.BadRequest, "{}")
        client.call(HttpMethod.Post, "/participants", HttpStatusCode.UnsupportedMediaType, person, ContentType.Text.Plain)

        for ((path, _) in entities) {
            client.call(HttpMethod.Delete, path, HttpStatusCode.NoContent)
            assertEquals("not_found", client.error(path, HttpStatusCode.NotFound))
        }
    }

    @Test
    fun `program purchase booking and cancellation stay atomic`() = testApplication {
        application { conferenceModule(db.access) }
        val fixture = db.owner().use { owner ->
            listOf(owner.conference(), owner.conference("Closed", today.minusDays(1)), owner.participant("a@test.invalid"),
                owner.room(), owner.participant("b@test.invalid"))
        }
        val (conference, past, participant, room, otherParticipant) = fixture
        val date = today.plusDays(5)
        val entry = """{"roomId":$room,"title":"SQL","startTime":"${date}T10:00","endTime":"${date}T11:00","capacity":1,"reports":[{"speakerId":$participant,"title":"Locks","durationMinutes":45}]}"""
        val invalid = entry.replace("T11:00", "T12:00").replace("T10:00", "T11:00").replace("45", "61")
        val programPath = "/conferences/$conference/program"
        val error = client.call(HttpMethod.Post, programPath, HttpStatusCode.UnprocessableEntity,
            """{"sessions":[$entry,$invalid]}""")
        assertEquals("session_report_duration", error.string("code"))
        assertTrue(client.get("/sessions?conferenceId=$conference").items().isEmpty())
        assertTrue(client.get("/reports").items().isEmpty())

        val program = client.post(programPath, """{"sessions":[$entry]}""")
        val session = program.getValue("sessions").jsonArray.single().jsonObject.getValue("session").jsonObject.id()
        val purchase = """{"participantId":$participant,"conferenceId":$conference,"paidType":"online"}"""
        val closedPurchase = """{"participantId":$participant,"conferenceId":$past,"paidType":"online"}"""
        val closed = client.call(HttpMethod.Post, "/registrations/purchase", HttpStatusCode.Conflict, closedPurchase)
        assertEquals("ticket_sales_closed", closed.string("code"))
        assertTrue(client.get("/registrations?conferenceId=$past").items().isEmpty())
        db.owner().use { assertEquals(0L, it.value("SELECT count(*) FROM change_audit")) }

        val ticket = client.post("/registrations/purchase", purchase)
        val registration = ticket.number("registrationId")
        assertEquals("1500.00", ticket.string("paidPrice"))
        val duplicate = client.call(HttpMethod.Post, "/registrations/purchase", HttpStatusCode.Conflict, purchase)
        assertEquals("uq_ticket_registration", duplicate.string("code"))
        val bookings = "/sessions/$session/bookings"
        client.post(bookings, """{"registrationId":$registration}""")
        val second = client.post("/registrations", """{"participantId":$otherParticipant,"conferenceId":$conference}""").id()
        val full = client.call(HttpMethod.Post, bookings, HttpStatusCode.Conflict, """{"registrationId":$second}""")
        assertEquals("session_booking_capacity", full.string("code"))
        assertEquals(1, client.get(bookings).items().size)
        val cancelled = client.call(HttpMethod.Post, "/registrations/$registration/cancel", HttpStatusCode.OK)
        assertEquals("cancelled", cancelled.string("status"))
        assertTrue(client.get(bookings).items().isEmpty())
        assertEquals(ticket, client.get("/tickets/${ticket.id()}"))
        db.owner().use { owner ->
            assertEquals(1L, owner.value("SELECT count(*) FROM change_audit WHERE entity_name='tickets' AND operation='INSERT' AND changed_at IS NOT NULL AND old_data IS NULL AND new_data->>'paid_price'='1500.00'"))
            assertEquals(1L, owner.value("SELECT count(*) FROM change_audit WHERE entity_name='registrations' AND operation='UPDATE' AND old_data->>'status'='registered' AND new_data->>'status'='cancelled'"))
        }
    }

    @Test
    fun `cancellation failure restores bookings and leaves the ticket and audit intact`() {
        db.owner().use { owner ->
            val event = owner.conference()
            val registration = owner.purchase(owner.participant("one@test.invalid"), event)
            val session = owner.session(event, owner.room(), 1)
            owner.book(session, registration)
            val auditSize = owner.value("SELECT count(*) FROM change_audit")
            owner.execute(
                """
                CREATE FUNCTION reject_test_cancellation() RETURNS trigger LANGUAGE plpgsql AS $$
                BEGIN
                    RAISE EXCEPTION 'test rejection' USING ERRCODE = 'check_violation';
                END
                $$;
                CREATE TRIGGER reject_test_cancellation BEFORE UPDATE OF status ON registrations
                FOR EACH ROW WHEN (NEW.status = 'cancelled') EXECUTE FUNCTION reject_test_cancellation();
                """.trimIndent(),
            )
            try {
                db.app().use { application ->
                    assertState("23514") { application.value("SELECT status FROM cancel_conference_registration(?)", registration) }
                }
                assertEquals("registered", owner.value("SELECT status FROM registrations WHERE id=?", registration))
                assertEquals(1L, owner.value("SELECT count(*) FROM session_registrations WHERE session_id=?", session))
                assertEquals(1L, owner.value("SELECT count(*) FROM tickets WHERE registration_id=?", registration))
                assertEquals(auditSize, owner.value("SELECT count(*) FROM change_audit"))
            } finally {
                owner.execute("DROP TRIGGER reject_test_cancellation ON registrations; DROP FUNCTION reject_test_cancellation()")
            }
        }
    }

    @Test
    fun `database enforces constraints and isolates application permissions`() {
        db.owner().use { owner ->
            val event = owner.conference()
            val room = owner.room(3)
            val session = owner.session(event, room, 1)
            val participant = owner.participant("speaker@test.invalid")
            val cancelled = owner.registration(participant, event, "cancelled")
            val other = owner.registration(participant, owner.conference("Other"))
            assertState("23P01") { owner.session(event, room, 1) }
            assertState("23514") { owner.session(event, room, 4, 11) }
            assertState("23514") { owner.book(session, cancelled) }
            assertState("23514") { owner.book(session, other) }
            assertState("23503") { owner.registration(999L, event) }
            owner.id("INSERT INTO reports (session_id, speaker_id, title, duration_minutes) VALUES (?, ?, 'Full', 60) RETURNING id", session, participant)
            assertState("23514") {
                owner.id("INSERT INTO reports (session_id, speaker_id, title, duration_minutes) VALUES (?, ?, 'Too long', 1) RETURNING id", session, participant)
            }
            val start = today.plusDays(5).atStartOfDay()
            val pricing = "SELECT conference_ticket_price(?, ?)"
            assertEquals("1500.00", owner.value(pricing, event, start.minusHours(24).minusSeconds(1)).toString())
            assertEquals("2000.00", owner.value(pricing, event, start.minusHours(24)).toString())
            assertState("23514") { owner.value(pricing, event, start) }
        }
        db.app().use { application ->
            assertFalse(application.value("SELECT has_schema_privilege('public', 'CREATE')") as Boolean)
            assertState("42501") { application.value("SELECT count(*) FROM change_audit") }
            assertState("42501") { application.execute("DELETE FROM tickets") }
            assertState("42501") { application.execute("DELETE FROM session_registrations") }
        }
    }

    @ParameterizedTest
    @ValueSource(ints = [Connection.TRANSACTION_READ_COMMITTED, Connection.TRANSACTION_REPEATABLE_READ])
    fun `only one connection can book the last place`(isolation: Int) {
        db.owner().use { owner ->
            val event = owner.conference()
            val session = owner.session(event, owner.room(), 1)
            val first = owner.registration(owner.participant("first@test.invalid"), event)
            val second = owner.registration(owner.participant("second@test.invalid"), event)
            db.app().use { winner ->
                val winnerPid = winner.id("SELECT pg_backend_pid()")
                winner.autoCommit = false
                winner.book(session, first)
                val worker = Executors.newSingleThreadExecutor()
                val started = CountDownLatch(1)
                try {
                    val result = worker.submit<String> {
                        db.app().use { contender ->
                            contender.transactionIsolation = isolation
                            contender.autoCommit = false
                            contender.execute("SET LOCAL statement_timeout = '10s'")
                            started.countDown()
                            val failure = assertThrows<SQLException> { contender.book(session, second) }
                            contender.rollback()
                            failure.sqlState
                        }
                    }
                    assertTrue(started.await(5, TimeUnit.SECONDS))
                    awaitBlocking(owner, winnerPid)
                    winner.commit()
                    assertEquals(if (isolation == Connection.TRANSACTION_READ_COMMITTED) "23514" else "40001",
                        result.get(10, TimeUnit.SECONDS))
                    assertEquals(first, owner.id("SELECT registration_id FROM session_registrations WHERE session_id=?", session))
                    assertEquals(1L, owner.value("SELECT count(*) FROM session_registrations WHERE session_id=?", session))
                } finally {
                    winner.rollback()
                    worker.shutdownNow()
                }
            }
        }
    }

    @Test
    fun `analytical reports and materialized view match the control data`() = testApplication {
        application { conferenceModule(db.access) }
        db.owner().use { owner ->
            val future = owner.conference("Future")
            val historical = owner.conference("Historical", today.minusDays(2))
            val first = owner.participant("first@test.invalid")
            val second = owner.participant("second@test.invalid")
            val third = owner.participant("third@test.invalid")
            val room = owner.room()
            val reserved = owner.session(future, room, 4)
            owner.session(future, room, 2, 11)
            owner.book(reserved, owner.purchase(first, future))
            owner.book(reserved, owner.purchase(second, future))
            owner.registration(first, historical, "attended")
            owner.registration(second, historical)
            owner.registration(third, historical, "cancelled")
            owner.id("INSERT INTO reports (session_id, speaker_id, title, duration_minutes) VALUES (?, ?, 'SQL', 30) RETURNING id", reserved, first)
        }
        val revenue = client.get("/analytics/conference-revenue").items()
        assertEquals(listOf(2L, 0L), revenue.map { it.number("sold_tickets") })
        assertEquals(listOf(BigDecimal("3000.00"), BigDecimal("0.00")), revenue.map { it.decimal("gross_revenue") })
        assertEquals(1L, revenue.first().number("revenue_rank"))

        val popularity = client.get("/analytics/session-popularity").items()
        assertEquals(listOf(BigDecimal("50.00"), BigDecimal("0.00")), popularity.map { it.decimal("occupancy_pct") })
        assertEquals(listOf(1L, 2L), popularity.map { it.number("occupancy_rank") })

        val attendance = client.get("/analytics/conference-attendance").items().single()
        assertEquals(BigDecimal("50.00"), attendance.decimal("attendance_pct"))
        assertEquals(1L, attendance.number("cancelled_count"))

        val specification = client.get("/openapi.json")
        val analytics = specification.getValue("paths").jsonObject.getValue("/analytics/{report}").jsonObject
        val reports = analytics.getValue("get").jsonObject.getValue("parameters").jsonArray.first().jsonObject
            .getValue("schema").jsonObject.getValue("enum").jsonArray.map { it.jsonPrimitive.content }
        reports.forEach { client.get("/analytics/$it").items() }
        assertTrue(client.get("/analytics/conference-statistics").items().isEmpty())
        client.call(HttpMethod.Post, "/analytics/conference-statistics/refresh", HttpStatusCode.NoContent)
        assertEquals(30L, client.get("/analytics/conference-statistics").items().first().number("total_duration"))
    }
}

private fun awaitBlocking(observer: Connection, winnerPid: Long) {
    val deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(5)
    while (System.nanoTime() < deadline) {
        val blocked = observer.value(
            "SELECT EXISTS (SELECT 1 FROM pg_stat_activity WHERE CAST(? AS integer) = ANY(pg_blocking_pids(pid)))",
            winnerPid,
        ) as Boolean
        if (blocked) return
        Thread.sleep(25)
    }
    error("Second connection did not wait for the first transaction")
}

private fun assertState(expected: String, block: () -> Unit) {
    assertEquals(expected, assertThrows<SQLException>(block).sqlState)
}

private suspend fun HttpClient.call(
    method: HttpMethod,
    path: String,
    expected: HttpStatusCode,
    body: String? = null,
    type: ContentType = ContentType.Application.Json,
): JsonObject {
    val response = request(path) {
        this.method = method
        if (body != null) {
            contentType(type)
            setBody(body)
        }
    }
    val raw = response.bodyAsText()
    assertEquals(expected, response.status, "$method $path: $raw")
    return if (raw.isEmpty()) JsonObject(emptyMap()) else Json.parseToJsonElement(raw).jsonObject
}

private suspend fun HttpClient.get(path: String): JsonObject = call(HttpMethod.Get, path, HttpStatusCode.OK)

private suspend fun HttpClient.post(path: String, body: String): JsonObject =
    call(HttpMethod.Post, path, HttpStatusCode.Created, body)

private suspend fun HttpClient.error(path: String, status: HttpStatusCode): String =
    call(HttpMethod.Get, path, status).string("code")

private fun JsonObject.id(): Long = number("id")
private fun JsonObject.items(): List<JsonObject> = getValue("items").jsonArray.map { it.jsonObject }
private fun JsonObject.number(name: String): Long = getValue(name).jsonPrimitive.long
private fun JsonObject.string(name: String): String = getValue(name).jsonPrimitive.content

private fun JsonObject.decimal(name: String): BigDecimal = string(name).toBigDecimal().setScale(2)
