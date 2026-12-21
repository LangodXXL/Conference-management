package conferences.common

import kotlinx.serialization.Serializable

@Serializable
data class Page<T>(val items: List<T>, val limit: Int, val offset: Long)

data class Pagination(val limit: Int, val offset: Long) {
    fun <T> page(items: List<T>): Page<T> = Page(items, limit, offset)
}

fun Map<String, String>.pagination(): Pagination {
    val limit = get("limit")?.let { it.toIntOrNull()?.takeIf { value -> value in 1..100 }
        ?: throw InvalidRequest("limit must be an integer from 1 to 100") } ?: 20
    val offset = get("offset")?.let { it.toLongOrNull()?.takeIf { value -> value >= 0 }
        ?: throw InvalidRequest("offset must be a non-negative integer") } ?: 0L
    return Pagination(limit, offset)
}
