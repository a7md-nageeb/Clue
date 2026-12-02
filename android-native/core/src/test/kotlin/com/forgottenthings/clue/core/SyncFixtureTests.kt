package com.forgottenthings.clue.core

import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertFailsWith

class SyncFixtureTests {
    private fun JsonObject.isFormatError() = (this["error"] as? JsonPrimitive)?.content == "format"

    @Test fun download() = runBlocking<Unit> {
        val userId = (Fixtures.download["user_id"] as JsonPrimitive).content
        for (c in Fixtures.cases(Fixtures.download)) {
            val store = Fixtures.store()
            val before = c.rows("local_before")
            for (row in before) store.save(Fixtures.localItem(row))
            (c["checkpoint_before"] as? JsonPrimitive)?.let { store.setCursor(it.content.toLong(), userId) }

            val pages = c["pages"]!!.jsonArray.map { page ->
                page.jsonArray.map { change ->
                    val o = change.jsonObject
                    ItemChange(o.cursor(), RemoteItem.fromJson(Fixtures.remoteRow(o["row"]!!.jsonObject)).item)
                }
            }.toMutableList()
            val run = suspend {
                downloadItemChanges(store, userId, { if (pages.isEmpty()) emptyList() else pages.removeAt(0) }, { true })
            }
            val ids = before.map { it.string("id") }.toMutableSet()
            pages.forEach { page -> page.forEach { ids += it.item.id } }

            if (c.isFormatError()) assertFailsWith<SyncFormatException>(c.name()) { run() } else run()

            assertLocalRows(store, c.rows("local_after"), ids, c.name())
            assertEquals((c["checkpoint_after"] as JsonPrimitive).content.toLong(), store.syncCursor(userId), c.name())
        }
    }

    @Test fun upload() = runBlocking<Unit> {
        val userId = (Fixtures.upload["user_id"] as JsonPrimitive).content
        for (c in Fixtures.cases(Fixtures.upload)) {
            val store = Fixtures.store()
            val before = c.rows("local_before")
            for (row in before) store.save(Fixtures.localItem(row))
            val sentRow = before.first()
            val sent = store.item(sentRow.string("id"))!!
            (c["edit_during_flight"] as? JsonObject)?.let { store.save(Fixtures.localItem(JsonObject(sentRow + it))) }

            val raw = c["response"]!!.jsonObject
            val item = raw["item"]
            val response = UploadResponse.fromJson(
                JsonObject(raw + ("item" to (if (item is JsonObject) Fixtures.remoteRow(item) else JsonNull)))
            )
            if (c.isFormatError()) {
                assertFailsWith<SyncFormatException>(c.name()) { applyUploadResponse(store, userId, sent, response) }
            } else {
                val requeue = applyUploadResponse(store, userId, sent, response)
                assertEquals((c["requeue"] as JsonPrimitive).content.toBoolean(), requeue, c.name())
            }
            assertLocalRows(store, c.rows("local_after"), before.map { it.string("id") }.toSet(), c.name())
        }
    }

    @Test fun payload() {
        for (c in Fixtures.cases(Fixtures.payload)) {
            val sent = SyncItemParams(Fixtures.localItem(c["local"]!!.jsonObject)).toJson()
            assertEquals(normalized(c["p_item"]!!.jsonObject), normalized(sent["p_item"]!!.jsonObject), c.name())
            assertEquals(c["p_expected_revision"], sent["p_expected_revision"], c.name())
        }
    }

    /** Timestamps compared as instants; everything else as JSON values. */
    private fun normalized(o: JsonObject): Map<String, Any?> {
        val timeKeys = setOf("created_at", "updated_at", "deleted_at", "archived_at")
        return o.mapValues { (key, value: JsonElement) ->
            if (key in timeKeys && value is JsonPrimitive && value.isString) Timestamp.parse(value.content) else value
        }
    }
}
