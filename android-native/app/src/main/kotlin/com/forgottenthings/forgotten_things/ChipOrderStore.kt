package com.forgottenthings.forgotten_things

import android.content.Context
import android.util.Log
import androidx.core.content.edit
import com.forgottenthings.clue.core.ChipOrder
import com.forgottenthings.clue.core.SavedChipOrder
import io.github.jan.supabase.SupabaseClient
import io.github.jan.supabase.postgrest.from
import io.github.jan.supabase.postgrest.postgrest
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.boolean
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.long

/**
 * The home chip order for the signed-in account (or the guest), saved on
 * this device and synced through `user_settings`. The newest change wins.
 * Same as AppModel.swift's chip order.
 */
class ChipOrderStore(context: Context, private val client: SupabaseClient) {
    private val prefs = context.getSharedPreferences("clue", Context.MODE_PRIVATE)
    private var userId: String? = null
    private val _order = MutableStateFlow(load(null))
    val order: StateFlow<SavedChipOrder> = _order

    fun accountChanged(id: String?) {
        if (id == userId) return
        userId = id
        _order.value = load(id)
    }

    /** Saves a new order for the visible chips. Call [sync] after. */
    fun setVisible(visible: List<String>): Boolean {
        val merged = ChipOrder.merge(visible, _order.value.order)
        if (merged == _order.value.order) return false
        update(merged)
        return true
    }

    /** Puts back an earlier order exactly (Cancel while arranging). Call [sync] after. */
    fun restore(order: List<String>): Boolean {
        if (order == _order.value.order) return false
        update(order)
        return true
    }

    /** Back to alphabetical (Developer Tools). */
    fun reset() = update(emptyList())

    private fun update(order: List<String>) {
        // Never older than what's here, even if this device's clock is behind.
        val at = maxOf(System.currentTimeMillis(), _order.value.updatedAt + 1)
        _order.value = SavedChipOrder(order, at, pending = userId != null)
        save(_order.value, userId)
    }

    /** Sends a pending change, or picks up a newer order from another device. A failure leaves the change pending for the next pass. */
    suspend fun sync() {
        val owner = userId ?: return
        val local = _order.value
        try {
            val remote = if (local.pending) saveRemote(local) else fetchRemote(owner)
            // The account changed, or the order changed again, while waiting.
            if (userId != owner || _order.value != local) return
            _order.value = when {
                remote != null && remote.updatedAt >= local.updatedAt -> remote
                local.pending -> local.copy(pending = false)
                else -> return
            }
            save(_order.value, owner)
        } catch (error: Exception) {
            if (error is kotlinx.coroutines.CancellationException) throw error
            Log.e("Clue", "Chip order sync failed: ${error.message}")
        }
    }

    private suspend fun fetchRemote(owner: String): SavedChipOrder? {
        val result = client.from("user_settings").select(
            io.github.jan.supabase.postgrest.query.Columns.list("home_chip_order", "home_chip_order_updated_at"),
        ) {
            filter { eq("user_id", owner) }
            limit(1)
        }
        return Json.parseToJsonElement(result.data).jsonArray.firstOrNull()?.let(::remote)
    }

    private suspend fun saveRemote(local: SavedChipOrder): SavedChipOrder? {
        val params = JsonObject(mapOf(
            "p_order" to JsonArray(local.order.map(::JsonPrimitive)),
            "p_updated_at" to JsonPrimitive(local.updatedAt),
        ))
        val result = client.postgrest.rpc("save_home_chip_order", params)
        return remote(Json.parseToJsonElement(result.data))
    }

    private fun remote(json: JsonElement): SavedChipOrder? {
        val row = (json as? JsonArray)?.firstOrNull()?.jsonObject ?: json as? JsonObject ?: return null
        return SavedChipOrder(
            order = row["home_chip_order"]?.jsonArray?.map { it.jsonPrimitive.content } ?: emptyList(),
            updatedAt = row["home_chip_order_updated_at"]?.jsonPrimitive?.long ?: 0,
        )
    }

    private fun key(id: String?) = "chip_order.${id ?: "guest"}"

    private fun load(id: String?): SavedChipOrder = runCatching {
        val text = prefs.getString(key(id), null) ?: return SavedChipOrder()
        val json = Json.parseToJsonElement(text).jsonObject
        SavedChipOrder(
            order = json["order"]!!.jsonArray.map { it.jsonPrimitive.content },
            updatedAt = json["updatedAt"]!!.jsonPrimitive.long,
            pending = json["pending"]?.jsonPrimitive?.boolean ?: false,
        )
    }.getOrDefault(SavedChipOrder())

    private fun save(order: SavedChipOrder, id: String?) {
        val json = JsonObject(mapOf(
            "order" to JsonArray(order.order.map(::JsonPrimitive)),
            "updatedAt" to JsonPrimitive(order.updatedAt),
            "pending" to JsonPrimitive(order.pending),
        ))
        prefs.edit { putString(key(id), json.toString()) }
    }
}
