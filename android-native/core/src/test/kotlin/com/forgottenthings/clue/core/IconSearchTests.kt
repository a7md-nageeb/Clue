package com.forgottenthings.clue.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * The same cases as IconSearchTests.swift. Each search should find its icon
 * among the first few results, as someone would type it.
 */
class IconSearchTests {
    private val searches = listOf(
        "groceries" to "shoppingCart",
        "internet" to "wifi",
        "wifi" to "wifi",
        "flight" to "plane",
        "ice cream" to "iceCream",
        "door code" to "key",
        "parking" to "car",
        "hotel" to "bed",
        "bank card" to "creditCard",
        "password" to "lock-locked",
        "passport" to "passport",
        "blood type" to "droplet",
        "luggage" to "suitcase",
        "spotify" to "logo-spotify",
        "home address" to "house",
        "shopping cart" to "shoppingCart",
        "credt card" to "creditCard",
        "car" to "car",
    )

    @Test fun findsTheIcon() {
        val misses = searches.mapNotNull { (query, icon) ->
            val top = IconSearch.search(query).take(5)
            if (icon in top) null else "$query → $top"
        }
        assertEquals(emptyList(), misses)
    }

    @Test fun exactNamesComeFirst() {
        assertEquals("car", IconSearch.search("car").first())
        assertEquals("wifi", IconSearch.search("wifi").first())
    }

    @Test fun variantsFollowTheirMainIcon() {
        val results = IconSearch.search("fish")
        assertTrue(results.indexOf("fish") < results.indexOf("fish-alt2"))
    }

    @Test fun emptyQueryFindsNothing() {
        assertTrue(IconSearch.search("   ").isEmpty())
    }

    @Test fun everyCatalogIconHasTags() {
        assertEquals(722, IconTags.entries.size)
        assertTrue(IconTags.entries.all { it.name.isNotEmpty() && it.tags.isNotEmpty() })
    }

    @Test fun splitsCodeNames() {
        assertEquals("shopping cart", IconSearch.wordsOfId("shoppingCart"))
        assertEquals("fish", IconSearch.wordsOfId("fish-alt2"))
        assertEquals("battery 25%", IconSearch.wordsOfId("battery-25%"))
        assertEquals("tower big ben", IconSearch.wordsOfId("tower-bigBen"))
    }

    @Test fun suggestsIconsFromTheNote() {
        assertTrue("wifi" in IconSearch.suggestions("Wi-Fi password", "sunny-garden-42").take(3))
        assertTrue("plane" in IconSearch.suggestions("Flight to Dubai", "EK 202, seat 14A").take(3))
        assertTrue("car" in IconSearch.suggestions("Parking spot", "Level B2").take(3))
        assertTrue("bed" in IconSearch.suggestions("Hotel room", "412").take(3))
    }

    @Test fun noSuggestionsForEmptyOrCommonWords() {
        assertTrue(IconSearch.suggestions("", "").isEmpty())
        assertTrue(IconSearch.suggestions("the and for", "123 456").isEmpty())
    }
}
