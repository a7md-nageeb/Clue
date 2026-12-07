package com.forgottenthings.forgotten_things

import com.forgottenthings.clue.core.ItemChange
import com.forgottenthings.clue.core.RemoteItem
import com.forgottenthings.clue.core.SyncBackend
import com.forgottenthings.clue.core.SyncFormatException
import com.forgottenthings.clue.core.SyncItemParams
import com.forgottenthings.clue.core.UploadResponse
import io.github.jan.supabase.SupabaseClient
import io.github.jan.supabase.exceptions.HttpRequestException
import io.github.jan.supabase.postgrest.from
import io.github.jan.supabase.postgrest.postgrest
import io.github.jan.supabase.postgrest.query.Order
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.jsonArray
import java.io.IOException

/**
 * Talks to the Clue Supabase project: `sync_item` for writes, the `items`
 * table for the change feed. Same as SupabaseSyncBackend.swift.
 */
class SupabaseSyncBackend(private val client: SupabaseClient) : SyncBackend {
    override suspend fun syncItem(params: SyncItemParams): UploadResponse = network {
        val result = client.postgrest.rpc("sync_item", params.toJson())
        UploadResponse.fromJson(Json.parseToJsonElement(result.data))
    }

    override suspend fun fetchChanges(userId: String, after: Long, limit: Int): List<ItemChange> = network {
        val result = client.from("items").select {
            filter {
                eq("user_id", userId)
                gt("sync_cursor", after)
            }
            order("sync_cursor", Order.ASCENDING)
            limit(limit.toLong())
        }
        Json.parseToJsonElement(result.data).jsonArray.map { json ->
            val row = RemoteItem.fromJson(json)
            ItemChange(row.syncCursor ?: throw SyncFormatException("Row without sync_cursor"), row.item, keepsLocalColor = !row.hasIconColor)
        }
    }

    /** The engine stops a push on [IOException]; supabase-kt reports network failures as [HttpRequestException]. */
    private inline fun <T> network(block: () -> T): T = try {
        block()
    } catch (error: HttpRequestException) {
        throw IOException(error.message, error)
    }
}
