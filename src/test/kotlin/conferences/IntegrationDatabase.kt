package conferences

import com.zaxxer.hikari.HikariConfig
import com.zaxxer.hikari.HikariDataSource
import conferences.database.DatabaseAccess
import org.flywaydb.core.Flyway
import org.jetbrains.exposed.v1.jdbc.Database
import org.testcontainers.postgresql.PostgreSQLContainer
import java.nio.file.Files
import java.nio.file.Path
import java.sql.Connection
import java.sql.DriverManager
import java.time.LocalDate
import java.time.ZoneId
import java.util.UUID

internal class IntegrationDatabase : AutoCloseable {
    private val container = PostgreSQLContainer("postgres:16.16-bookworm")
    private val migrationUser = "conference_migrator"
    private val appUser = "conference_app"
    private val migrationPassword = UUID.randomUUID().toString()
    private val appPassword = UUID.randomUUID().toString()
    private lateinit var pool: HikariDataSource
    lateinit var access: DatabaseAccess
        private set

    fun start() {
        container.start()
        val url = container.jdbcUrl
        DriverManager.getConnection(url, container.username, container.password).use { admin ->
            val databaseName = admin.value("SELECT quote_ident(current_database())")
            admin.execute("CREATE ROLE conference_migrator LOGIN NOINHERIT PASSWORD '$migrationPassword'")
            admin.execute("ALTER DATABASE $databaseName OWNER TO conference_migrator")
            admin.execute(securityScript("create-app-role"))
            admin.execute("ALTER ROLE conference_app PASSWORD '$appPassword'")
        }
        Flyway.configure().dataSource(url, migrationUser, migrationPassword).load().migrate()
        owner().use { it.execute(securityScript("grant-app-access")) }
        pool = HikariDataSource(HikariConfig().apply {
            jdbcUrl = url
            username = appUser
            password = appPassword
            maximumPoolSize = 4
        })
        access = DatabaseAccess(Database.connect(pool))
    }

    fun owner(): Connection = DriverManager.getConnection(container.jdbcUrl, migrationUser, migrationPassword)

    fun app(): Connection = DriverManager.getConnection(container.jdbcUrl, appUser, appPassword)

    fun clear() = owner().use {
        it.execute("TRUNCATE conferences, participants, rooms, change_audit RESTART IDENTITY CASCADE")
        it.execute("CALL refresh_conference_statistics()")
    }

    override fun close() {
        if (::pool.isInitialized) pool.close()
        container.stop()
    }

    private fun securityScript(name: String): String =
        Files.readString(Path.of("sql/security/$name.sql")).removePrefix("\\set ON_ERROR_STOP on\n")
}

internal val today: LocalDate
    get() = LocalDate.now(ZoneId.of("Europe/Moscow"))

internal fun Connection.execute(sql: String) {
    createStatement().use { it.execute(sql) }
}

internal fun Connection.value(sql: String, vararg arguments: Any): Any? =
    prepareStatement(sql).use { statement ->
        arguments.forEachIndexed { index, argument -> statement.setObject(index + 1, argument) }
        statement.executeQuery().use { rows ->
            check(rows.next()) { "Query returned no row" }
            rows.getObject(1)
        }
    }

internal fun Connection.id(sql: String, vararg arguments: Any): Long =
    (value(sql, *arguments) as Number).toLong()

internal fun Connection.conference(name: String = "Database Conference", start: LocalDate = today.plusDays(5)): Long =
    id(
        "INSERT INTO conferences (name, start_date, end_date, location, base_price) VALUES (?, ?, ?, 'Moscow', 1500) RETURNING id",
        name, start, start,
    )

internal fun Connection.participant(email: String): Long =
    id("INSERT INTO participants (first_name, last_name, email) VALUES ('Ada', 'Lovelace', ?) RETURNING id", email)

internal fun Connection.room(capacity: Int = 20): Long =
    id("INSERT INTO rooms (name, building, capacity) VALUES ('Hall', 'Campus', ?) RETURNING id", capacity)

internal fun Connection.session(conferenceId: Long, roomId: Long, capacity: Int, hour: Int = 10): Long =
    id(
        """
        INSERT INTO sessions (conference_id, room_id, title, start_time, end_time, capacity)
        VALUES (?, ?, 'SQL', ?, ?, ?) RETURNING id
        """.trimIndent(),
        conferenceId, roomId, today.plusDays(5).atTime(hour, 0), today.plusDays(5).atTime(hour + 1, 0), capacity,
    )

internal fun Connection.registration(participantId: Long, conferenceId: Long, status: String = "registered"): Long =
    id(
        "INSERT INTO registrations (participant_id, conference_id, status) VALUES (?, ?, ?) RETURNING id",
        participantId, conferenceId, status,
    )

internal fun Connection.purchase(participantId: Long, conferenceId: Long): Long =
    id("SELECT registration_id FROM register_with_ticket(?, ?, 'online')", participantId, conferenceId)

internal fun Connection.book(sessionId: Long, registrationId: Long): Long =
    id("SELECT registration_id FROM book_session(?, ?)", sessionId, registrationId)
