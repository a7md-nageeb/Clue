import Foundation

/// Home search: forgiving matching over a note's title, text and category.
/// FuzzySearch.kt on Android follows the same rules, so both apps find the
/// same notes for the same words.
///
/// Every word of the query has to match somewhere. A word matches, best
/// first, as the start of a word, anywhere inside the text, the start of a
/// word with a typo after its first letter (one for 4–7 letters, two from 8), or its letters in
/// order close together ("wfpss" finds "wifi pass"). Case and accents are
/// ignored. Better matches come first; equal ones keep the list's order.
public enum FuzzySearch {
    public static func filter(_ items: [Item], query: String) -> [Item] {
        let words = tokens(query)
        guard !words.isEmpty else { return items }
        let scored = items.enumerated().compactMap { index, item -> (Int, Double, Item)? in
            score(words, title: item.title, content: item.content, category: item.category)
                .map { (index, $0, item) }
        }
        return scored
            .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
            .map(\.2)
    }

    /// The note's score for the query words, or nil when a word matches nowhere.
    static func score(_ words: [[Character]], title: String, content: String, category: String) -> Double? {
        let fields: [([Character], Double)] = [
            (normalize(title), 1.0),
            (normalize(content), 0.8),
            (normalize(category.replacingOccurrences(of: "-", with: " ")), 0.6),
        ]
        var total = 0.0
        for word in words {
            let best = fields.map { wordScore(word, in: $0.0) * $0.1 }.max() ?? 0
            if best <= 0 { return nil }
            total += best
        }
        return total
    }

    static func tokens(_ query: String) -> [[Character]] {
        normalize(query).split(whereSeparator: \.isWhitespace).map(Array.init)
    }

    static func normalize(_ text: String) -> [Character] {
        Array(text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil).lowercased())
    }

    static func wordScore(_ word: [Character], in text: [Character]) -> Double {
        guard !word.isEmpty, !text.isEmpty else { return 0 }
        if let start = find(word, in: text) {
            return isWordStart(text, start) ? 100 : 80
        }
        // Anything fuzzier needs a few letters, or single keys match everything.
        guard word.count >= 3 else { return 0 }
        let allowed = word.count >= 8 ? 2 : word.count >= 4 ? 1 : 0
        if allowed > 0 {
            var best = Int.max
            // Against the start of each word with the same first letter, a little
            // shorter or longer than the query.
            for start in text.indices where text[start] == word[0] && isWordStart(text, start) {
                for length in max(1, word.count - allowed)...(word.count + allowed) where start + length <= text.count {
                    best = min(best, editDistance(word, Array(text[start..<(start + length)])))
                }
            }
            if best <= allowed { return 60 - Double(best) * 10 }
        }
        if let span = shortestSpan(word, in: text) {
            let tightness = Double(word.count) / Double(span)
            if tightness >= 0.5 { return 20 + 20 * tightness }
        }
        return 0
    }

    private static func isWordStart(_ text: [Character], _ index: Int) -> Bool {
        index == 0 || !(text[index - 1].isLetter || text[index - 1].isNumber)
    }

    private static func find(_ word: [Character], in text: [Character]) -> Int? {
        guard word.count <= text.count else { return nil }
        var found: Int?
        for start in 0...(text.count - word.count) where text[start] == word[0] {
            if Array(text[start..<(start + word.count)]) == word {
                if isWordStart(text, start) { return start }
                if found == nil { found = start }
            }
        }
        return found
    }

    /// The shortest stretch of `text` holding the word's letters in order.
    private static func shortestSpan(_ word: [Character], in text: [Character]) -> Int? {
        var best: Int?
        for start in text.indices where text[start] == word[0] {
            var w = 1
            var i = start + 1
            while w < word.count, i < text.count {
                if text[i] == word[w] { w += 1 }
                i += 1
            }
            if w == word.count { best = min(best ?? .max, i - start) }
        }
        return best
    }

    /// Edits (insert, delete, change, swap two neighbours) to turn `a` into `b`.
    static func editDistance(_ a: [Character], _ b: [Character]) -> Int {
        if a.isEmpty { return b.count }
        if b.isEmpty { return a.count }
        var d = Array(repeating: Array(repeating: 0, count: b.count + 1), count: a.count + 1)
        for i in 0...a.count { d[i][0] = i }
        for j in 0...b.count { d[0][j] = j }
        for i in 1...a.count {
            for j in 1...b.count {
                let cost = a[i - 1] == b[j - 1] ? 0 : 1
                d[i][j] = min(d[i - 1][j] + 1, d[i][j - 1] + 1, d[i - 1][j - 1] + cost)
                if i > 1, j > 1, a[i - 1] == b[j - 2], a[i - 2] == b[j - 1] {
                    d[i][j] = min(d[i][j], d[i - 2][j - 2] + 1)
                }
            }
        }
        return d[a.count][b.count]
    }
}
