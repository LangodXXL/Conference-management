package conferences.common

import java.math.BigDecimal
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.format.DateTimeParseException

class InvalidRequest(message: String) : RuntimeException(message)
class MissingEntity(message: String) : RuntimeException(message)

fun checkInput(valid: Boolean, message: String) {
    if (!valid) throw InvalidRequest(message)
}

fun String?.positiveId(field: String): Long =
    this?.toLongOrNull()?.takeIf { it > 0 } ?: throw InvalidRequest("$field must be a positive integer")

fun Long.positiveId(field: String): Long {
    checkInput(this > 0, "$field must be a positive integer")
    return this
}

fun String.requiredText(field: String, maxLength: Int): String {
    val value = trim()
    checkInput(value.isNotEmpty() && value.length <= maxLength, "$field must have 1–$maxLength characters")
    return value
}

fun String?.optionalText(field: String, maxLength: Int): String? =
    this?.let { it.requiredText(field, maxLength) }

fun String.asDate(field: String): LocalDate = try {
    LocalDate.parse(this)
} catch (_: DateTimeParseException) {
    throw InvalidRequest("$field must be a date in YYYY-MM-DD format")
}

fun String.asLocalDateTime(field: String): LocalDateTime = try {
    LocalDateTime.parse(this)
} catch (_: DateTimeParseException) {
    throw InvalidRequest("$field must be a local date and time in ISO 8601 format")
}

fun String.asPrice(): BigDecimal {
    val value = toBigDecimalOrNull()
    checkInput(value != null && value.scale() in 0..2 && value.signum() > 0 &&
        value <= BigDecimal("99999999.99"), "basePrice must be a positive decimal up to 99999999.99")
    return requireNotNull(value)
}

fun String.paidType(): String {
    checkInput(this in setOf("online", "offline"), "paidType must be online or offline")
    return this
}

fun String.registrationStatus(): String {
    checkInput(this in setOf("registered", "attended", "cancelled"), "Invalid registration status")
    return this
}

fun Int.positiveNumber(field: String): Int {
    checkInput(this > 0, "$field must be a positive integer")
    return this
}
