import Foundation
import Testing
@testable import ClueKit

/// The same tests as IconSearchTests.kt, on the shared cases in
/// docs/native-migration/icon-search-cases.json (IconSearchCases).
@Suite("Icon search")
struct IconSearchTests {
    @Test(arguments: IconSearchCases.searches)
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
        #expect(results.firstIndex(of: "fish")! < results.firstIndex(of: "fish-diagonal")!)
    }

    @Test func emptyQueryFindsNothing() {
        #expect(IconSearch.search("   ").isEmpty)
    }

    @Test func everyCatalogIconHasTags() {
        #expect(IconTags.entries.count == 760)
        #expect(IconTags.entries.allSatisfy { !$0.name.isEmpty && !$0.tags.isEmpty })
    }

    @Test func splitsCodeNames() {
        #expect(IconSearch.words(ofId: "shoppingCart") == "shopping cart")
        #expect(IconSearch.words(ofId: "fish-alt2") == "fish")
        #expect(IconSearch.words(ofId: "gift-alt1") == "gift")
        #expect(IconSearch.words(ofId: "shopping-cart") == "shopping cart")
        #expect(IconSearch.words(ofId: "battery-25%") == "battery 25%")
        #expect(IconSearch.words(ofId: "tower-bigBen") == "tower big ben")
    }

    @Test(arguments: IconSearchCases.suggestions)
    func suggestsIconsFromTheNote(title: String, content: String, icon: String) {
        let top = Array(IconSearch.suggestions(title: title, content: content).prefix(3))
        #expect(top.contains(icon), "\(title) → \(top)")
    }

    @Test func everyIconIsInOneGroup() {
        #expect(IconTags.groups.count == 14)
        let grouped = IconTags.groups.flatMap(\.icons)
        #expect(grouped.count == Set(grouped).count)
        #expect(Set(grouped) == Set(IconTags.entries.map(\.id)))
    }

    @Test func namesIcons() {
        #expect(IconSearch.name(ofId: "shopping-cart") == "Shopping cart")
    }

    @Test func oldIconNamesDrawTheirNewIcon() {
        #expect(IconRenames.current("shoppingCart") == "shopping-cart")
        #expect(IconRenames.current("search") == "magnifying-glass")
        #expect(IconRenames.current("car") == "car")
        #expect(Set(IconRenames.names("chat-bubbles")) == ["chat-bubbles", "messages", "politics-debate"])
        let ids = Set(IconTags.entries.map(\.id))
        #expect(IconRenames.map.values.allSatisfy(ids.contains))
    }

    @Test func noSuggestionsForEmptyOrCommonWords() {
        #expect(IconSearch.suggestions(title: "", content: "").isEmpty)
        #expect(IconSearch.suggestions(title: "the and for", content: "123 456").isEmpty)
    }
}
