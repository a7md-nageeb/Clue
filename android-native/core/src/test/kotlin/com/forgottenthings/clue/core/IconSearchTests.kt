package com.forgottenthings.clue.core

import kotlin.test.Test
import kotlin.test.assertEquals
import kotlin.test.assertTrue

/**
 * The same tests as IconSearchTests.swift, on the shared cases in
 * docs/native-migration/icon-search-cases.json (IconSearchCases).
 */
class IconSearchTests {
    @Test fun findsTheIcon() {
        val misses = IconSearchCases.searches.mapNotNull { (query, icon) ->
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
        assertTrue(results.indexOf("fish") < results.indexOf("fish-diagonal"))
    }

    @Test fun emptyQueryFindsNothing() {
        assertTrue(IconSearch.search("   ").isEmpty())
    }

    @Test fun everyCatalogIconHasTags() {
        assertEquals(760, IconTags.entries.size)
        assertTrue(IconTags.entries.all { it.name.isNotEmpty() && it.tags.isNotEmpty() })
    }

    @Test fun splitsCodeNames() {
        assertEquals("shopping cart", IconSearch.wordsOfId("shoppingCart"))
        assertEquals("fish", IconSearch.wordsOfId("fish-alt2"))
        assertEquals("gift", IconSearch.wordsOfId("gift-alt1"))
        assertEquals("shopping cart", IconSearch.wordsOfId("shopping-cart"))
        assertEquals("battery 25%", IconSearch.wordsOfId("battery-25%"))
        assertEquals("tower big ben", IconSearch.wordsOfId("tower-bigBen"))
    }

    @Test fun suggestsIconsFromTheNote() {
        val misses = IconSearchCases.suggestions.mapNotNull { (title, content, icon) ->
            val top = IconSearch.suggestions(title, content).take(3)
            if (icon in top) null else "$title → $top"
        }
        assertEquals(emptyList(), misses)
    }

    @Test fun everyIconIsInOneGroup() {
        assertEquals(14, IconTags.groups.size)
        val grouped = IconTags.groups.flatMap { it.second }
        assertEquals(grouped.size, grouped.toSet().size)
        assertEquals(IconTags.entries.map { it.id }.toSet(), grouped.toSet())
    }

    @Test fun namesIcons() {
        assertEquals("Shopping cart", IconSearch.nameOf("shopping-cart"))
    }

    @Test fun oldIconNamesDrawTheirNewIcon() {
        assertEquals("shopping-cart", IconRenames.current("shoppingCart"))
        assertEquals("magnifying-glass", IconRenames.current("search"))
        assertEquals("car", IconRenames.current("car"))
        assertEquals(setOf("chat-bubbles", "messages", "politics-debate"), IconRenames.names("chat-bubbles").toSet())
    }

    @Test fun noSuggestionsForEmptyOrCommonWords() {
        assertTrue(IconSearch.suggestions("", "").isEmpty())
        assertTrue(IconSearch.suggestions("the and for", "123 456").isEmpty())
    }
}
