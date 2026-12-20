plugins {
    kotlin("jvm") version "2.4.21"
    application
}

group = "conferences"
version = "1.0-SNAPSHOT"

repositories {
    mavenCentral()
}

dependencies {
    implementation("org.flywaydb:flyway-core:11.8.2")
    runtimeOnly("org.flywaydb:flyway-database-postgresql:11.8.2")
    runtimeOnly("org.postgresql:postgresql:42.7.15")
}

kotlin {
    jvmToolchain(17)
}

application {
    mainClass.set("conferences.database.MigrationsKt")
}
