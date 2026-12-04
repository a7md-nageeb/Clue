package com.forgottenthings.clue.core

import java.text.Normalizer

/**
 * Home search: forgiving matching over a note's title, text and category.
 * FuzzySearch.swift on iOS and the Mac follows the same rules, so both apps
 * find the same notes for the same words.
 *
 * Every word of the query has to match somewhere. A word matches, best
 * first, as the start of a word, anywhere inside the text, the start of a
 * word with a typo after its first letter (one for 4–7 letters, two from 8), or its letters in
 * order close together ("wfpss" finds "wifi pass"). Case and accents are
 * ignored. Better matches come first; equal ones keep the list's order.
 */
object FuzzySearch {
    fun filter(items: List<Item>, query: String): List<Item> {
        val words = tokens(query)
        if (words.isEmpty()) return items
        return items.mapIndexedNotNull { index, item ->
            score(words, item.title, item.content, item.category)?.let { Triple(index, it, item) }
        }
            .sortedWith(compareByDescending<Triple<Int, Double, Item>> { it.second }.thenBy { it.first })
            .map { it.third }
    }

    /** The note's score for the query words, or null when a word matches nowhere. */
    internal fun score(words: List<String>, title: String, content: String, category: String): Double? {
        val fields = listOf(
            normalize(title) to 1.0,
            normalize(content) to 0.8,
            normalize(category.replace('-', ' ')) to 0.6,
        )
        var total = 0.0
        for (word in words) {
            val best = fields.maxOf { (text, weight) -> wordScore(word, text) * weight }
            if (best <= 0) return null
            total += best
        }
        return total
    }

    internal fun tokens(query: String): List<String> =
        normalize(query).split(Regex("\\s+")).filter { it.isNotEmpty() }

    internal fun normalize(text: String): String =
        Normalizer.normalize(text, Normalizer.Form.NFD).replace(Regex("\\p{Mn}+"), "").lowercase()

    internal fun wordScore(word: String, text: String): Double {
        if (word.isEmpty() || text.isEmpty()) return 0.0
        find(word, text)?.let { start -> return if (isWordStart(text, start)) 100.0 else 80.0 }
        // Anything fuzzier needs a few letters, or single keys match everything.
        if (word.length < 3) return 0.0
        val allowed = if (word.length >= 8) 2 else if (word.length >= 4) 1 else 0
        if (allowed > 0) {
            var best = Int.MAX_VALUE
            // Against the start of each word with the same first letter, a little
            // shorter or longer than the query.
            for (start in text.indices) {
                if (text[start] != word[0] || !isWordStart(text, start)) continue
                for (length in maxOf(1, word.length - allowed)..(word.length + allowed)) {
                    if (start + length > text.length) break
                    best = minOf(best, editDistance(word, text.substring(start, start + length)))
                }
            }
            if (best <= allowed) return 60.0 - best * 10
        }
        shortestSpan(word, text)?.let { span ->
            val tightness = word.length.toDouble() / span
            if (tightness >= 0.5) return 20 + 20 * tightness
        }
        return 0.0
    }

    private fun isWordStart(text: String, index: Int): Boolean =
        index == 0 || !text[index - 1].isLetterOrDigit()

    private fun find(word: String, text: String): Int? {
        var found: Int? = null
        var start = text.indexOf(word)
        while (start >= 0) {
            if (isWordStart(text, start)) return start
            if (found == null) found = start
            start = text.indexOf(word, start + 1)
        }
        return found
    }

    /** The shortest stretch of `text` holding the word's letters in order. */
    private fun shortestSpan(word: String, text: String): Int? {
        var best: Int? = null
        for (start in text.indices) {
            if (text[start] != word[0]) continue
            var w = 1
            var i = start + 1
            while (w < word.length && i < text.length) {
                if (text[i] == word[w]) w++
                i++
            }
            if (w == word.length) best = minOf(best ?: Int.MAX_VALUE, i - start)
        }
        return best
    }

    /** Edits (insert, delete, change, swap two neighbours) to turn `a` into `b`. */
    internal fun editDistance(a: String, b: String): Int {
        if (a.isEmpty()) return b.length
        if (b.isEmpty()) return a.length
        val d = Array(a.length + 1) { IntArray(b.length + 1) }
        for (i in 0..a.length) d[i][0] = i
        for (j in 0..b.length) d[0][j] = j
        for (i in 1..a.length) {
            for (j in 1..b.length) {
                val cost = if (a[i - 1] == b[j - 1]) 0 else 1
                d[i][j] = minOf(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + cost)
                if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1]) {
                    d[i][j] = minOf(d[i][j], d[i - 2][j - 2] + 1)
                }
            }
        }
        return d[a.length][b.length]
    }
}
