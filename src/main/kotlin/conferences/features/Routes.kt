package conferences.features

import conferences.common.pagination
import conferences.common.positiveId
import conferences.database.CrudRepository
import conferences.database.EntityRepository
import io.ktor.http.ContentType
import io.ktor.http.HttpStatusCode
import io.ktor.server.application.ApplicationCall
import io.ktor.server.plugins.UnsupportedMediaTypeException
import io.ktor.server.request.contentType
import io.ktor.server.request.receive
import io.ktor.server.response.respond
import io.ktor.server.routing.Route
import io.ktor.server.routing.delete
import io.ktor.server.routing.get
import io.ktor.server.routing.post
import io.ktor.server.routing.put
import io.ktor.server.routing.route

fun Route.conferenceRoutes(repositories: Repositories, service: ConferenceService, analytics: AnalyticsRepository) {
    crud("/conferences", repositories.conferences)
    crud("/participants", repositories.participants)
    crud("/rooms", repositories.rooms)
    crud("/sessions", repositories.sessions)
    crud("/reports", repositories.reports)
    crud("/registrations", repositories.registrations)
    readRoutes("/tickets", repositories.tickets)

    post("/registrations/purchase") {
        call.respond(HttpStatusCode.Created, service.purchase(call.receiveJson<PurchaseInput>()))
    }
    post("/registrations/{id}/cancel") {
        call.respond(service.cancel(call.id()))
    }
    post("/sessions/{id}/bookings") {
        call.respond(HttpStatusCode.Created, service.book(call.id(), call.receiveJson<BookingInput>()))
    }
    get("/sessions/{id}/bookings") {
        call.respond(service.bookings(call.id(), call.queryValues().pagination()))
    }
    post("/conferences/{id}/program") {
        call.respond(HttpStatusCode.Created, service.addProgram(call.id(), call.receiveJson<ProgramInput>()))
    }
    get("/analytics/{report}") {
        call.respond(analytics.report(call.parameters["report"].orEmpty(), call.queryValues().pagination()))
    }
    post("/analytics/conference-statistics/refresh") {
        analytics.refreshConferenceStatistics()
        call.respond(HttpStatusCode.NoContent)
    }
}

private inline fun <reified I : Any, reified V : Any> Route.crud(path: String, repository: CrudRepository<I, V>) {
    readRoutes(path, repository)
    route(path) {
        post {
            call.respond(HttpStatusCode.Created, repository.create(call.receiveJson<I>()))
        }
        put("/{id}") {
            call.respond(repository.replace(call.id(), call.receiveJson<I>()))
        }
        delete("/{id}") {
            repository.remove(call.id())
            call.respond(HttpStatusCode.NoContent)
        }
    }
}

private inline fun <reified V : Any> Route.readRoutes(path: String, repository: EntityRepository<V>) {
    route(path) {
        get { call.respond(repository.list(call.queryValues())) }
        get("/{id}") { call.respond(repository.get(call.id())) }
    }
}

private fun ApplicationCall.id(): Long = parameters["id"].positiveId("id")

private fun ApplicationCall.queryValues(): Map<String, String> =
    request.queryParameters.entries().associate { (name, values) -> name to values.first() }

private suspend inline fun <reified T : Any> ApplicationCall.receiveJson(): T {
    val type = request.contentType()
    if (!type.match(ContentType.Application.Json)) throw UnsupportedMediaTypeException(type)
    return receive<T>()
}
