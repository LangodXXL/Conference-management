package conferences.database

import conferences.common.InvalidRequest
import conferences.common.MissingEntity
import conferences.common.Page
import conferences.common.pagination
import org.jetbrains.exposed.v1.core.Expression
import org.jetbrains.exposed.v1.core.Op
import org.jetbrains.exposed.v1.core.ResultRow
import org.jetbrains.exposed.v1.core.SortOrder
import org.jetbrains.exposed.v1.core.and
import org.jetbrains.exposed.v1.core.eq
import org.jetbrains.exposed.v1.core.statements.UpdateBuilder
import org.jetbrains.exposed.v1.jdbc.deleteWhere
import org.jetbrains.exposed.v1.jdbc.insert
import org.jetbrains.exposed.v1.jdbc.selectAll
import org.jetbrains.exposed.v1.jdbc.update

open class EntityRepository<V>(
    protected val database: DatabaseAccess,
    protected val table: EntityTable,
    private val map: (ResultRow) -> V,
    private val filters: Map<String, (String) -> Op<Boolean>> = emptyMap(),
    private val sorts: Map<String, Expression<*>> = emptyMap(),
) {
    suspend fun list(parameters: Map<String, String>): Page<V> {
        val pagination = parameters.pagination()
        val key = parameters["sort"] ?: "id"
        val sort = if (key == "id") table.id else sorts[key] ?: throw InvalidRequest("Unsupported sort field '$key'")
        val order = when (parameters["order"] ?: "asc") {
            "asc" -> SortOrder.ASC
            "desc" -> SortOrder.DESC
            else -> throw InvalidRequest("order must be asc or desc")
        }
        val conditions = filters.mapNotNull { (name, filter) -> parameters[name]?.let(filter) }

        return database.query {
            val query = table.selectAll()
            conditions.reduceOrNull { left, right -> left and right }?.let { condition ->
                query.where { condition }
            }
            query.orderBy(sort, order)
            if (sort != table.id) query.orderBy(table.id, SortOrder.ASC)
            pagination.page(query.limit(pagination.limit).offset(pagination.offset).map(map))
        }
    }

    suspend fun get(id: Long): V = database.query { find(id) }

    protected fun find(id: Long): V = table.selectAll().where { table.id eq id }
        .map(map).singleOrNull() ?: missing(id)

    protected fun missing(id: Long): Nothing = throw MissingEntity("${table.tableName} record $id was not found")
}

class CrudRepository<I, V>(
    database: DatabaseAccess,
    table: EntityTable,
    map: (ResultRow) -> V,
    private val write: (UpdateBuilder<*>, I) -> Unit,
    filters: Map<String, (String) -> Op<Boolean>> = emptyMap(),
    sorts: Map<String, Expression<*>> = emptyMap(),
) : EntityRepository<V>(database, table, map, filters, sorts) {
    suspend fun create(input: I): V = database.query { insert(input) }

    internal fun insert(input: I): V {
        val id = table.insert { write(it, input) }[table.id]
        return find(id)
    }

    suspend fun replace(id: Long, input: I): V = database.query {
        val changed = table.update({ table.id eq id }) { write(it, input) }
        if (changed == 0) missing(id)
        find(id)
    }

    suspend fun remove(id: Long): Unit = database.query {
        if (table.deleteWhere { table.id eq id } == 0) missing(id)
    }
}
