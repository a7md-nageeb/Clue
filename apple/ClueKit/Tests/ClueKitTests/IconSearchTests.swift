import Foundation
import Testing
@testable import ClueKit

/// The same cases as IconSearchTests.kt. Each search should find its icon
/// among the first few results, as someone would type it.
@Suite("Icon search")
struct IconSearchTests {
    static let searches: [(String, String)] = [
        ("groceries", "shoppingCart"),
        ("internet", "wifi"),
        ("wifi", "wifi"),
        ("flight", "plane"),
        ("ice cream", "iceCream"),
        ("door code", "key"),
        ("parking", "car"),
        ("hotel", "bed"),
        ("bank card", "creditCard"),
        ("password", "lock-locked"),
        ("passport", "passport"),
        ("blood type", "droplet"),
        ("luggage", "suitcase"),
        ("spotify", "logo-spotify"),
        ("home address", "house"),
        ("shopping cart", "shoppingCart"),
        ("credt card", "creditCard"),
        ("car", "car"),
    ]

    @Test(arguments: searches)
    func findsTheIcon(query: String, icon: String) {
        let top = Array(IconSearch.search(query).prefix(5))
        #expect(top.contains(icon), "\(query) → \(top)")
    }

    @Test func exactNamesComeFirst() {
        #expect(IconSearch.search("car").first == "car")
        #expect(IconSearch.search("wifi").first == "wifi")
    }

    @Test func variantsFollowTheirMainIcon() {
        let results = IconSearch.search("fish")
        #expect(results.firstIndex(of: "fish")! < results.firstIndex(of: "fish-alt2")!)
    }

    @Test func emptyQueryFindsNothing() {
        #expect(IconSearch.search("   ").isEmpty)
    }

    @Test func everyCatalogIconHasTags() {
        #expect(IconTags.entries.count == 722)
        #expect(IconTags.entries.allSatisfy { !$0.name.isEmpty && !$0.tags.isEmpty })
    }

    @Test func splitsCodeNames() {
        #expect(IconSearch.words(ofId: "shoppingCart") == "shopping cart")
        #expect(IconSearch.words(ofId: "fish-alt2") == "fish")
        #expect(IconSearch.words(ofId: "battery-25%") == "battery 25%")
        #expect(IconSearch.words(ofId: "tower-bigBen") == "tower big ben")
    }

    @Test func suggestsIconsFromTheNote() {
        #expect(IconSearch.suggestions(title: "Wi-Fi password", content: "sunny-garden-42").prefix(3).contains("wifi"))
        #expect(IconSearch.suggestions(title: "Flight to Dubai", content: "EK 202, seat 14A").prefix(3).contains("plane"))
        #expect(IconSearch.suggestions(title: "Parking spot", content: "Level B2").prefix(3).contains("car"))
        #expect(IconSearch.suggestions(title: "Hotel room", content: "412").prefix(3).contains("bed"))
    }

    @Test func noSuggestionsForEmptyOrCommonWords() {
        #expect(IconSearch.suggestions(title: "", content: "").isEmpty)
        #expect(IconSearch.suggestions(title: "the and for", content: "123 456").isEmpty)
    }
}
