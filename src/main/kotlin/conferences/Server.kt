package conferences

import conferences.database.DatabaseAccess
import conferences.database.applicationDataSource
import conferences.features.AnalyticsRepository
import conferences.features.ConferenceService
import conferences.features.Repositories
import conferences.features.conferenceRoutes
import conferences.plugins.configureHttp
import io.ktor.http.ContentType
import io.ktor.server.application.Application
import io.ktor.server.engine.embeddedServer
import io.ktor.server.netty.Netty
import io.ktor.server.plugins.swagger.swaggerUI
import io.ktor.server.response.respondBytes
import io.ktor.server.response.respondRedirect
import io.ktor.server.response.respondText
import io.ktor.server.routing.get
import io.ktor.server.routing.routing
import org.jetbrains.exposed.v1.jdbc.Database

private const val OPENAPI_RESOURCE = "openapi/conferences.json"
private const val SWAGGER_VERSION = "5.31.0"
private const val SWAGGER_ASSETS = "/swagger-assets"
private const val SWAGGER_ASSET_PATH = "$SWAGGER_ASSETS@$SWAGGER_VERSION"

fun main() {
    val port = System.getenv("PORT")?.let { value ->
        requireNotNull(value.toIntOrNull()?.takeIf { it in 1..65535 }) { "PORT must be between 1 and 65535" }
    } ?: 8080
    applicationDataSource().use { dataSource ->
        val database = DatabaseAccess(Database.connect(dataSource))
        embeddedServer(Netty, host = System.getenv("HOST") ?: "0.0.0.0", port = port) {
            conferenceModule(database)
        }.start(wait = true)
    }
}

fun Application.conferenceModule(database: DatabaseAccess) {
    configureHttp()
    val repositories = Repositories(database)
    val analytics = AnalyticsRepository(database)
    val loader = Repositories::class.java
    val specification = requireNotNull(loader.getResource("/$OPENAPI_RESOURCE")).readText()

    routing {
        get("/") { call.respondRedirect("/swagger") }
        get("/openapi.json") { call.respondText(specification, ContentType.Application.Json) }
        val assets = mapOf(
            "swagger-ui.css" to ContentType.Text.CSS,
            "swagger-ui-bundle.js" to ContentType.Application.JavaScript,
            "swagger-ui-standalone-preset.js" to ContentType.Application.JavaScript,
            "favicon-32x32.png" to ContentType.Image.PNG,
        )
        assets.forEach { (name, type) ->
            val resource = "/META-INF/resources/webjars/swagger-ui/$SWAGGER_VERSION/$name"
            val bytes = requireNotNull(loader.getResourceAsStream(resource)) { "Missing Swagger asset $name" }
                .use { it.readBytes() }
            get("$SWAGGER_ASSET_PATH/$name") { call.respondBytes(bytes, type) }
        }
        swaggerUI(path = "swagger", swaggerFile = OPENAPI_RESOURCE) {
            version = SWAGGER_VERSION
            packageLocation = SWAGGER_ASSETS
            faviconLocation = "$SWAGGER_ASSET_PATH/favicon-32x32.png"
        }
        conferenceRoutes(repositories, ConferenceService(database, repositories), analytics)
    }
}
