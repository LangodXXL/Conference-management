package conferences.database

import com.zaxxer.hikari.HikariConfig
import com.zaxxer.hikari.HikariDataSource
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.jetbrains.exposed.v1.jdbc.Database
import org.jetbrains.exposed.v1.jdbc.JdbcTransaction
import org.jetbrains.exposed.v1.jdbc.transactions.transaction
import java.sql.Connection

fun applicationDataSource(): HikariDataSource = HikariDataSource(HikariConfig().apply {
    jdbcUrl = requiredEnv("APP_DB_URL")
    username = requiredEnv("APP_DB_USER")
    password = System.getenv("APP_DB_PASSWORD")
    maximumPoolSize = 10
    transactionIsolation = "TRANSACTION_READ_COMMITTED"
})

private fun requiredEnv(name: String): String =
    requireNotNull(System.getenv(name)?.takeIf(String::isNotBlank)) { "Missing environment variable $name" }

class DatabaseAccess(private val database: Database) {
    suspend fun <T> query(action: JdbcTransaction.() -> T): T = withContext(Dispatchers.IO) {
        transaction(database) {
            maxAttempts = 1
            action()
        }
    }
}

val JdbcTransaction.jdbcConnection: Connection
    get() = connection.connection as Connection
