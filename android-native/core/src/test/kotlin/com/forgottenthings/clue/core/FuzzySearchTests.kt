package com.forgottenthings.clue.core

import kotlin.test.Test
import kotlin.test.assertEquals

/** The same cases as FuzzySearchTests.swift. */
class FuzzySearchTests {
    private val now = 1_795_348_800_000L

    private fun note(title: String, content: String, icon: String? = null) =
        Item(userId = null, title = title, content = content, icon = icon, createdAt = now, updatedAt = now, syncStatus = ItemSyncStatus.PendingInsert)

    private val notes = listOf(
        note("Wi-Fi password", "sunny-garden-42", icon = "wifi"),
        note("Parking spot", "Level B2, row 14", icon = "car"),
        note("Hotel room", "412", icon = "bed"),
        note("", "Café on Rue Cler"),
        note("Passport number", "A18422", icon = "person-square"),
    )

    private fun label(item: Item) = item.title.ifEmpty { item.content }
    private fun titles(query: String) = FuzzySearch.filter(notes, query).map(::label)

    @Test fun emptyQueryKeepsEverythingInOrder() {
        assertEquals(notes.map(::label), titles("  "))
    }

    @Test fun matchesInsideWordsAndIgnoresCase() {
        assertEquals(listOf("Wi-Fi password", "Passport number"), titles("PASS"))
        assertEquals(listOf("Wi-Fi password"), titles("garden"))
    }

    @Test fun ignoresAccents() {
        assertEquals(listOf("Café on Rue Cler"), titles("cafe"))
    }

    @Test fun forgivesTypos() {
        assertEquals(listOf("Parking spot"), titles("parkng"))
        assertEquals(listOf("Hotel room"), titles("hotle"))
        assertEquals(listOf("Passport number"), titles("pasport"))
    }

    @Test fun matchesLettersInOrder() {
        assertEquals(listOf("Wi-Fi password"), titles("wfpss"))
    }

    @Test fun everyWordHasToMatch() {
        assertEquals(listOf("Parking spot"), titles("parking 14"))
        assertEquals(emptyList(), titles("parking 99"))
    }

    @Test fun searchesTheCategory() {
        assertEquals(listOf("Parking spot"), titles("car"))
    }

    @Test fun shortWordsDoNotMatchLoosely() {
        assertEquals(emptyList(), titles("zq"))
        assertEquals(emptyList(), titles("xyz"))
    }

    @Test fun titleMatchesRankAboveContentMatches() {
        val list = listOf(note("Gym locker", "code 4471"), note("Locker code", "4471"))
        assertEquals(listOf("Locker code", "Gym locker"), FuzzySearch.filter(list, "code").map { it.title })
    }

    @Test fun editDistanceCountsSwapsAsOneEdit() {
        assertEquals(1, FuzzySearch.editDistance("hotle", "hotel"))
        assertEquals(3, FuzzySearch.editDistance("kitten", "sitting"))
    }
}
