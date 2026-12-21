plugins {
    kotlin("jvm") version "2.4.21"
    kotlin("plugin.serialization") version "2.4.21"
    application
}

group = "conferences"
version = "1.0-SNAPSHOT"

repositories {
    mavenCentral()
}

val ktorVersion = "3.6.2"
val exposedVersion = "1.6.2"

dependencies {
    implementation("io.ktor:ktor-server-netty-jvm:$ktorVersion")
    implementation("io.ktor:ktor-server-content-negotiation-jvm:$ktorVersion")
    implementation("io.ktor:ktor-serialization-kotlinx-json-jvm:$ktorVersion")
    implementation("io.ktor:ktor-server-status-pages-jvm:$ktorVersion")
    implementation("io.ktor:ktor-server-swagger-jvm:$ktorVersion")
    implementation("org.jetbrains.exposed:exposed-core:$exposedVersion")
    implementation("org.jetbrains.exposed:exposed-jdbc:$exposedVersion")
    implementation("org.jetbrains.exposed:exposed-java-time:$exposedVersion")
    implementation("com.zaxxer:HikariCP:6.3.2")
    implementation("org.postgresql:postgresql:42.7.15")
    implementation("org.flywaydb:flyway-core:11.8.2")
    runtimeOnly("org.flywaydb:flyway-database-postgresql:11.8.2")
    runtimeOnly("ch.qos.logback:logback-classic:1.5.18")
    runtimeOnly("org.webjars:swagger-ui:5.31.0")
}

kotlin {
    jvmToolchain(17)
}

application {
    mainClass.set("conferences.database.MigrationsKt")
}

tasks.processResources {
    from("sql/analytics") {
        into("analytics")
    }
}

tasks.register<JavaExec>("runServer") {
    classpath = sourceSets.main.get().runtimeClasspath
    mainClass.set("conferences.ServerKt")
}
