package conferences.database

import org.flywaydb.core.Flyway

fun main(args: Array<String>) {
    val command = if (args.isEmpty()) "migrate" else args.single()
    require(command in setOf("migrate", "legacy", "original-schema")) {
        "Expected migrate, legacy or original-schema"
    }

    val configuration = Flyway.configure()
        .dataSource(requiredEnv("DB_URL"), requiredEnv("DB_USER"), System.getenv("DB_PASSWORD"))
        .defaultSchema("public")
        .baselineVersion("1")

    if (command == "original-schema") {
        configuration.target("1")
    }

    val flyway = configuration.load()
    if (command == "legacy") {
        flyway.baseline()
    }
    flyway.migrate()
}

private fun requiredEnv(name: String): String =
    requireNotNull(System.getenv(name)?.takeIf { it.isNotBlank() }) {
        "Missing environment variable $name"
    }
