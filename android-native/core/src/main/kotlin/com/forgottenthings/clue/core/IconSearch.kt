package com.forgottenthings.clue.core

/** One icon's search data, from docs/native-migration/icon-tags.json. */
data class IconEntry(
    /** The icon's code name, as notes store it ("shopping-cart"). */
    val id: String,
    /** Readable name ("Shopping cart"). */
    val name: String,
    val tags: List<String>,
    /** The icon pack's own keywords (its Figma descriptions): weaker than [tags]. */
    val keywords: List<String> = emptyList(),
)

/**
 * Finding icons by what people call them, and suggesting icons for a note.
 * IconSearch.swift on iOS and the Mac follows the same rules.
 */
object IconSearch {
    /**
     * Icons matching every word of [query], best first. Matching is as
     * forgiving as the notes search (FuzzySearch): the readable name and the
     * code name count most, then the tags. Variants ("… (alt)") sort just
     * below their main icon; equal matches keep the catalog's order.
     */
    fun search(query: String, entries: List<IconEntry> = IconTags.entries): List<String> {
        val words = FuzzySearch.tokens(query)
        if (words.isEmpty()) return emptyList()
        val prepared = prepared(entries)
        val phrase = words.joinToString(" ")
        val scored = mutableListOf<Pair<Int, Double>>()
        entries@ for ((index, entry) in prepared.withIndex()) {
            // The whole query is the icon's name: "wifi" puts Wi-Fi above Wi-Fi off.
            var total = if (entry.plainName == phrase || entry.idWords == phrase) 30.0 else 0.0
            for (word in words) {
                val best = entry.score(word)
                if (best <= 0) continue@entries
                total += best
            }
            scored += index to total * (if (entry.isVariant) 0.97 else 1.0)
        }
        return scored.sortedWith(compareByDescending<Pair<Int, Double>> { it.second }.thenBy { it.first })
            .map { prepared[it.first].id }
    }

    /**
     * Up to [limit] icons for a note, from the words of its title and text.
     * Only clear matches count (a whole word, the start of a word, or one typo in a
     * longer word), title words count double, and common words are ignored.
     */
    fun suggestions(title: String, content: String, limit: Int = 8, entries: List<IconEntry> = IconTags.entries): List<String> {
        val titleWords = noteWords(title)
        val contentWords = noteWords(content).filter { it !in titleWords }
        if (titleWords.isEmpty() && contentWords.isEmpty()) return emptyList()
        val words = titleWords.map { it to 2.0 } + contentWords.take(40).map { it to 1.0 }
        val prepared = prepared(entries)
        val scored = mutableListOf<Pair<Int, Double>>()
        for ((index, entry) in prepared.withIndex()) {
            if (entry.isVariant) continue
            var total = 0.0
            for ((word, weight) in words) {
                val best = entry.score(word, keywords = false)
                // A clear match only: the start of a word, or a typo in a longer word.
                if (best >= 50) total += best * weight
            }
            if (total > 0) scored += index to total
        }
        return scored.sortedWith(compareByDescending<Pair<Int, Double>> { it.second }.thenBy { it.first })
            .take(limit)
            .map { prepared[it.first].id }
    }

    /** The icon's readable name ("Shopping cart"), for labels and tooltips. */
    fun nameOf(id: String): String = names[id] ?: wordsOfId(id).replaceFirstChar { it.uppercase() }

    private val names: Map<String, String> by lazy { IconTags.entries.associate { it.id to it.name } }

    /** "shopping-cart" → "shopping cart", "battery-25%" → "battery 25%", "gift-alt1" → "gift". */
    fun wordsOfId(id: String): String {
        val base = id.removeSuffix("-alt1").removeSuffix("-alt2")
        val out = StringBuilder()
        var previous: Char? = null
        for (character in base) {
            val p = previous
            when {
                character == '-' || character == '_' -> out.append(' ')
                character.isUpperCase() && p != null && (p.isLowerCase() || p.isDigit()) -> out.append(' ').append(character)
                character.isDigit() && p != null && p.isLetter() -> out.append(' ').append(character)
                else -> out.append(character)
            }
            previous = character
        }
        return out.toString().lowercase().split(' ').filter { it.isNotEmpty() }.joinToString(" ")
    }

    internal fun noteWords(text: String): List<String> =
        FuzzySearch.tokens(text.map { if (it.isLetterOrDigit()) it else ' ' }.joinToString(""))
            .filter { it.length >= 3 && !it.all(Char::isDigit) && it !in stopWords }
            .distinct()

    internal val stopWords = setOf(
        "the", "and", "for", "with", "from", "this", "that", "are", "was", "you", "your", "our", "his", "her",
        "its", "not", "but", "all", "any", "can", "has", "have", "had", "will", "just", "into", "about",
        "what", "when", "where", "who", "how", "out", "off", "too", "very", "also", "than", "then",
        "there", "here", "they", "them", "their", "were", "been", "being", "one", "two", "new", "old",
        "get", "got", "use", "used", "need", "note", "notes", "number", "code", "info",
    )

    /** Normalized fields, built once per entry list. */
    internal class Prepared(
        val id: String,
        val name: String,
        val idWords: String,
        val tags: String,
        val keywords: String,
        val isVariant: Boolean,
        /** Whole words of the name and code name, then of the tags: a whole-word
         *  hit beats a prefix ("car" ranks Car above Credit card). */
        val nameWords: Set<String>,
        val tagWords: Set<String>,
        /** The name's letters and digits only, words split by single spaces. */
        val plainName: String,
    ) {
        /**
         * `keywords = false` leaves out the icon pack's keywords: they're broad
         * ("insurance" on a hospital), fine for a search but too loose for
         * suggesting an icon, and they'd double its cost.
         */
        fun score(word: String, keywords: Boolean = true): Double {
            val best = maxOf(
                FuzzySearch.wordScore(word, name),
                FuzzySearch.wordScore(word, idWords),
                FuzzySearch.wordScore(word, tags) * 0.85,
                if (keywords) FuzzySearch.wordScore(word, this.keywords) * 0.7 else 0.0,
            )
            if (best <= 0) return 0.0
            return best + if (word in nameWords) 20 else if (word in tagWords) 10 else 0
        }
    }

    @Volatile private var cache: Pair<List<IconEntry>, List<Prepared>>? = null

    private fun wordSet(text: String): Set<String> =
        text.split(Regex("[^\\p{L}\\p{N}]+")).filter { it.isNotEmpty() }.toSet()

    private fun prepared(entries: List<IconEntry>): List<Prepared> {
        cache?.let { (list, items) -> if (list === entries) return items }
        val items = entries.map { entry ->
            val name = FuzzySearch.normalize(entry.name)
            val idWords = FuzzySearch.normalize(wordsOfId(entry.id))
            val tags = FuzzySearch.normalize(entry.tags.joinToString(", "))
            Prepared(
                id = entry.id,
                name = name,
                idWords = idWords,
                tags = tags,
                keywords = FuzzySearch.normalize(entry.keywords.joinToString(", ")),
                isVariant = entry.id.endsWith("-alt1") || entry.id.endsWith("-alt2") || entry.name.endsWith("(alt)"),
                nameWords = wordSet(name) + wordSet(idWords),
                tagWords = wordSet(tags),
                plainName = name.split(Regex("[^\\p{L}\\p{N}]+")).filter { it.isNotEmpty() }.joinToString(" "),
            )
        }
        cache = entries to items
        return items
    }
}
