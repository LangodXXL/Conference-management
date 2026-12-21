package conferences.plugins

import conferences.common.InvalidRequest
import conferences.common.MissingEntity
import io.ktor.http.HttpStatusCode
import io.ktor.serialization.kotlinx.json.json
import io.ktor.server.application.Application
import io.ktor.server.application.install
import io.ktor.server.application.log
import io.ktor.server.plugins.BadRequestException
import io.ktor.server.plugins.ContentTransformationException
import io.ktor.server.plugins.UnsupportedMediaTypeException
import io.ktor.server.plugins.contentnegotiation.ContentNegotiation
import io.ktor.server.plugins.statuspages.StatusPages
import io.ktor.server.response.respond
import kotlinx.coroutines.CancellationException
import kotlinx.serialization.Serializable
import org.postgresql.util.PSQLException
import java.sql.SQLException

@Serializable
data class ApiError(val code: String, val message: String)

fun Application.configureHttp() {
    val logger = log
    install(ContentNegotiation) { json() }
    install(StatusPages) {
        exception<InvalidRequest> { call, error ->
            call.respond(HttpStatusCode.BadRequest, ApiError("invalid_request", error.message.orEmpty()))
        }
        exception<MissingEntity> { call, error ->
            call.respond(HttpStatusCode.NotFound, ApiError("not_found", error.message.orEmpty()))
        }
        exception<BadRequestException> { call, _ ->
            call.respond(HttpStatusCode.BadRequest, ApiError("invalid_request", "Check the request body and parameters"))
        }
        exception<ContentTransformationException> { call, _ ->
            call.respond(HttpStatusCode.BadRequest, ApiError("invalid_body", "Request body does not match the JSON schema"))
        }
        exception<UnsupportedMediaTypeException> { call, _ ->
            call.respond(HttpStatusCode.UnsupportedMediaType, ApiError("unsupported_media_type", "Send application/json"))
        }
        exception<SQLException> { call, error ->
            val postgres = generateSequence<Throwable>(error) { it.cause }
                .filterIsInstance<PSQLException>().firstOrNull()
            val failure = databaseFailure(postgres?.sqlState ?: error.sqlState, postgres?.serverErrorMessage?.constraint)
            if (failure.first == HttpStatusCode.InternalServerError) logger.error("Database request failed", error)
            call.respond(failure.first, failure.second)
        }
        status(HttpStatusCode.NotFound) { call, status ->
            call.respond(status, ApiError("not_found", "Endpoint was not found"))
        }
        exception<Exception> { call, error ->
            if (error is CancellationException) throw error
            logger.error("Request failed", error)
            call.respond(HttpStatusCode.InternalServerError, ApiError("internal_error", "Request could not be completed"))
        }
    }
}

private fun databaseFailure(state: String?, constraint: String?): Pair<HttpStatusCode, ApiError> = when (state) {
    "P0002" -> HttpStatusCode.NotFound to ApiError("not_found", "Requested record was not found")
    "23505" -> HttpStatusCode.Conflict to ApiError(
        constraint ?: "duplicate_record",
        if (constraint == "uq_ticket_registration") "This registration already has a ticket" else "Record already exists",
    )
    "23503" -> HttpStatusCode.Conflict to ApiError(
        constraint ?: "related_record",
        "Related record is missing or still referenced",
    )
    "23P01" -> HttpStatusCode.Conflict to ApiError("session_room_overlap", "The room already hosts an overlapping session")
    "23514" -> when (constraint) {
        "ticket_sales_closed" -> HttpStatusCode.Conflict to ApiError(constraint, "Ticket sales have closed")
        "session_booking_capacity" -> HttpStatusCode.Conflict to ApiError(constraint, "Section capacity is exhausted")
        "session_room_capacity" -> HttpStatusCode.UnprocessableEntity to ApiError(constraint, "Session exceeds room capacity")
        "session_registration_active" -> HttpStatusCode.Conflict to ApiError(
            constraint, "The operation requires an active registration for the session conference",
        )
        "ticket_purchase_immutable", "paid_registration_immutable" -> HttpStatusCode.Conflict to ApiError(
            constraint, "The operation would change purchase history",
        )
        "session_report_duration" -> HttpStatusCode.UnprocessableEntity to ApiError(
            constraint, "Total report duration exceeds the session duration",
        )
        else -> HttpStatusCode.UnprocessableEntity to ApiError(constraint ?: "invalid_data", "Database rule rejected the operation")
    }
    "23502", "22001", "22003", "22007", "22008", "22P02" ->
        HttpStatusCode.BadRequest to ApiError("invalid_data", "A supplied value is outside the supported range")
    "40001", "40P01" -> HttpStatusCode.Conflict to ApiError("transaction_conflict", "Retry the complete operation")
    else -> HttpStatusCode.InternalServerError to ApiError("database_error", "Database request failed")
}
