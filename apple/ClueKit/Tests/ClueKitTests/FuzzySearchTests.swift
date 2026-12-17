import Foundation
import Testing
@testable import ClueKit

/// The same cases as FuzzySearchTests.kt.
@Suite("Fuzzy search")
struct FuzzySearchTests {
    let now = Date(timeIntervalSince1970: 1_795_348_800)

    func note(_ title: String, _ content: String, icon: String? = nil) -> Item {
        Item(userId: nil, title: title, content: content, icon: icon, createdAt: now, updatedAt: now, syncStatus: .pendingInsert)
    }

    var notes: [Item] {
        [
            note("Wi-Fi password", "sunny-garden-42", icon: "wifi"),
            note("Parking spot", "Level B2, row 14", icon: "car"),
            note("Hotel room", "412", icon: "bed"),
            note("", "Café on Rue Cler"),
            note("Passport number", "A18422", icon: "person-square"),
        ]
    }

    func titles(_ query: String) -> [String] {
        FuzzySearch.filter(notes, query: query).map { $0.title.isEmpty ? $0.content : $0.title }
    }

    @Test func emptyQueryKeepsEverythingInOrder() {
        #expect(titles("  ") == notes.map { $0.title.isEmpty ? $0.content : $0.title })
    }

    @Test func matchesInsideWordsAndIgnoresCase() {
        #expect(titles("PASS") == ["Wi-Fi password", "Passport number"])
        #expect(titles("garden") == ["Wi-Fi password"])
    }

    @Test func ignoresAccents() {
        #expect(titles("cafe") == ["Café on Rue Cler"])
    }

    @Test func forgivesTypos() {
        #expect(titles("parkng") == ["Parking spot"])
        #expect(titles("hotle") == ["Hotel room"])
        #expect(titles("pasport") == ["Passport number"])
    }

    @Test func matchesLettersInOrder() {
        #expect(titles("wfpss") == ["Wi-Fi password"])
    }

    @Test func everyWordHasToMatch() {
        #expect(titles("parking 14") == ["Parking spot"])
        #expect(titles("parking 99") == [])
    }

    @Test func searchesTheCategory() {
        #expect(titles("car") == ["Parking spot"])
    }

    @Test func shortWordsDoNotMatchLoosely() {
        #expect(titles("zq") == [])
        #expect(titles("xyz") == [])
    }

    @Test func titleMatchesRankAboveContentMatches() {
        let list = [note("Gym locker", "code 4471"), note("Locker code", "4471")]
        #expect(FuzzySearch.filter(list, query: "code").map(\.title) == ["Locker code", "Gym locker"])
    }

    @Test func editDistanceCountsSwapsAsOneEdit() {
        #expect(FuzzySearch.editDistance(Array("hotle"), Array("hotel")) == 1)
        #expect(FuzzySearch.editDistance(Array("kitten"), Array("sitting")) == 3)
    }
}
