import Foundation

/// One icon's search data, from docs/native-migration/icon-tags.json.
public struct IconEntry: Sendable {
    /// The icon's code name, as notes store it ("shopping-cart").
    public let id: String
    /// Readable name ("Shopping cart").
    public let name: String
    public let tags: [String]
    /// The icon pack's own keywords (its Figma descriptions): weaker than `tags`.
    public let keywords: [String]

    public init(id: String, name: String, tags: [String], keywords: [String] = []) {
        self.id = id
        self.name = name
        self.tags = tags
        self.keywords = keywords
    }
}

/// Finding icons by what people call them, and suggesting icons for a note.
/// IconSearch.kt on Android follows the same rules.
public enum IconSearch {
    /// Icons matching every word of `query`, best first. Matching is as
    /// forgiving as the notes search (FuzzySearch): the readable name and the
    /// code name count most, then the tags. Variants ("… (alt)") sort just
    /// below their main icon; equal matches keep the catalog's order.
    public static func search(_ query: String, in entries: [IconEntry] = IconTags.entries) -> [String] {
        let words = FuzzySearch.tokens(query)
        guard !words.isEmpty else { return [] }
        let prepared = Prepared.shared(entries)
        let phrase = words.map { String($0) }.joined(separator: " ")
        var scored: [(Int, Double)] = []
        for (index, entry) in prepared.enumerated() {
            // The whole query is the icon's name: "wifi" puts Wi-Fi above Wi-Fi off.
            var total = entry.plainName == phrase || String(entry.idWords) == phrase ? 30.0 : 0
            var matched = true
            for word in words {
                let best = entry.score(word)
                if best <= 0 { matched = false; break }
                total += best
            }
            if matched { scored.append((index, total * (entry.isVariant ? 0.97 : 1))) }
        }
        return scored
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
            .map { prepared[$0.0].id }
    }

    /// Up to `limit` icons for a note, from the words of its title and text.
    /// Only clear matches count (a whole word, the start of a word, or one typo in a
    /// longer word), title words count double, and common words are ignored.
    public static func suggestions(
        title: String, content: String, limit: Int = 8, in entries: [IconEntry] = IconTags.entries
    ) -> [String] {
        let titleWords = noteWords(title)
        let contentWords = noteWords(content).filter { !titleWords.contains($0) }
        guard !titleWords.isEmpty || !contentWords.isEmpty else { return [] }
        let words = titleWords.map { ($0, 2.0) } + contentWords.prefix(40).map { ($0, 1.0) }
        let prepared = Prepared.shared(entries)
        var scored: [(Int, Double)] = []
        for (index, entry) in prepared.enumerated() where !entry.isVariant {
            var total = 0.0
            for (word, weight) in words {
                let best = entry.score(word, keywords: false)
                // A clear match only: the start of a word, or a typo in a longer word.
                if best >= 50 { total += best * weight }
            }
            if total > 0 { scored.append((index, total)) }
        }
        return scored
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
            .prefix(limit)
            .map { prepared[$0.0].id }
    }

    /// The icon's readable name ("Shopping cart"), for labels and tooltips.
    public static func name(ofId id: String) -> String {
        names[id] ?? words(ofId: id).capitalizedFirst
    }

    private static let names: [String: String] = Dictionary(
        IconTags.entries.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })

    /// "shopping-cart" → "shopping cart", "battery-25%" → "battery 25%", "gift-alt1" → "gift".
    public static func words(ofId id: String) -> String {
        let base = id.hasSuffix("-alt1") || id.hasSuffix("-alt2") ? String(id.dropLast(5)) : id
        var out = ""
        var previous: Character?
        for character in base {
            if character == "-" || character == "_" {
                out.append(" ")
            } else if character.isUppercase, let p = previous, p.isLowercase || p.isNumber {
                out.append(" ")
                out.append(character)
            } else if character.isNumber, let p = previous, p.isLetter {
                out.append(" ")
                out.append(character)
            } else {
                out.append(character)
            }
            previous = character
        }
        return out.lowercased().split(separator: " ").joined(separator: " ")
    }

    static func noteWords(_ text: String) -> [[Character]] {
        var seen = Set<String>()
        return FuzzySearch.tokens(text.map { $0.isLetter || $0.isNumber ? $0 : " " }.reduce(into: "") { $0.append($1) })
            .filter { $0.count >= 3 && !$0.allSatisfy(\.isNumber) && !stopWords.contains(String($0)) }
            .filter { seen.insert(String($0)).inserted }
    }

    static let stopWords: Set<String> = [
        "the", "and", "for", "with", "from", "this", "that", "are", "was", "you", "your", "our", "his", "her",
        "its", "not", "but", "all", "any", "can", "has", "have", "had", "will", "just", "into", "about",
        "what", "when", "where", "who", "how", "out", "off", "too", "very", "also", "than", "then",
        "there", "here", "they", "them", "their", "were", "been", "being", "one", "two", "new", "old",
        "get", "got", "use", "used", "need", "note", "notes", "number", "code", "info",
    ]

    /// Normalized fields, built once per entry list.
    struct Prepared {
        let id: String
        let name: [Character]
        let idWords: [Character]
        let tags: [Character]
        let keywords: [Character]
        let isVariant: Bool
        /// Whole words of the name and code name, then of the tags: a whole-word
        /// hit beats a prefix ("car" ranks Car above Credit card).
        let nameWords: Set<String>
        let tagWords: Set<String>
        /// The name's letters and digits only, words split by single spaces ("wi fi" → "wifi").
        let plainName: String

        /// `keywords: false` leaves out the icon pack's keywords: they're broad
        /// ("insurance" on a hospital), fine for a search but too loose for
        /// suggesting an icon, and they'd double its cost.
        func score(_ word: [Character], keywords useKeywords: Bool = true) -> Double {
            let best = max(
                FuzzySearch.wordScore(word, in: name),
                FuzzySearch.wordScore(word, in: idWords),
                FuzzySearch.wordScore(word, in: tags) * 0.85,
                useKeywords ? FuzzySearch.wordScore(word, in: keywords) * 0.7 : 0
            )
            guard best > 0 else { return 0 }
            let key = String(word)
            return best + (nameWords.contains(key) ? 20 : tagWords.contains(key) ? 10 : 0)
        }

        static func wordSet(_ text: [Character]) -> Set<String> {
            Set(String(text).split { !($0.isLetter || $0.isNumber) }.map(String.init))
        }

        nonisolated(unsafe) private static var cache: (count: Int, firstId: String?, items: [Prepared])?
        private static let lock = NSLock()

        static func shared(_ entries: [IconEntry]) -> [Prepared] {
            lock.lock()
            defer { lock.unlock() }
            if let cache, cache.count == entries.count, cache.firstId == entries.first?.id { return cache.items }
            let items = entries.map { entry in
                let name = FuzzySearch.normalize(entry.name)
                let idWords = FuzzySearch.normalize(words(ofId: entry.id))
                let tags = FuzzySearch.normalize(entry.tags.joined(separator: ", "))
                let keywords = FuzzySearch.normalize(entry.keywords.joined(separator: ", "))
                return Prepared(
                    id: entry.id,
                    name: name,
                    idWords: idWords,
                    tags: tags,
                    keywords: keywords,
                    isVariant: entry.id.hasSuffix("-alt1") || entry.id.hasSuffix("-alt2") || entry.name.hasSuffix("(alt)"),
                    nameWords: wordSet(name).union(wordSet(idWords)),
                    tagWords: wordSet(tags),
                    plainName: String(name).split { !($0.isLetter || $0.isNumber) }.joined(separator: " ")
                )
            }
            cache = (entries.count, entries.first?.id, items)
            return items
        }
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
