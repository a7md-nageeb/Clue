// Display names for the fixed app vocabulary that lives in ClueKit or in the
// generated IconCatalog. The stored values stay English; these are what the
// UI shows, so they go through the string catalog.
import ClueKit
import Foundation

extension IconColor {
    /// The name shown under the color dot and read by VoiceOver.
    var localizedName: String {
        switch self {
        case .grey: String(localized: "Default", comment: "Icon color: no color picked")
        case .blue: String(localized: "Blue", comment: "Icon color")
        case .red: String(localized: "Red", comment: "Icon color")
        case .yellow: String(localized: "Yellow", comment: "Icon color")
        case .green: String(localized: "Green", comment: "Icon color")
        case .purple: String(localized: "Purple", comment: "Icon color")
        }
    }
}

extension NoteSort {
    /// The sort option's title in the sort menu.
    var titleResource: LocalizedStringResource {
        switch self {
        case .newest: LocalizedStringResource("Newest first", comment: "Sort option")
        case .oldest: LocalizedStringResource("Oldest first", comment: "Sort option")
        case .lastEdited: LocalizedStringResource("Last edited", comment: "Sort option")
        case .alphabetical: LocalizedStringResource("A–Z", comment: "Sort option: alphabetical")
        }
    }

    var localizedTitle: String { String(localized: titleResource) }
}

extension IconCatalog {
    /// A category heading in Choose Icon. IconCatalog.swift is generated, so
    /// its English names are mapped here; an unknown name shows as is.
    static func localizedCategoryName(_ name: String) -> String {
        switch name {
        case "Passwords & codes": String(localized: "Passwords & codes", comment: "Icon category")
        case "Money & cards": String(localized: "Money & cards", comment: "Icon category")
        case "Travel": String(localized: "Travel", comment: "Icon category")
        case "Home & places": String(localized: "Home & places", comment: "Icon category")
        case "Health": String(localized: "Health", comment: "Icon category")
        case "Shopping": String(localized: "Shopping", comment: "Icon category")
        case "Work & study": String(localized: "Work & study", comment: "Icon category")
        case "Devices": String(localized: "Devices", comment: "Icon category")
        case "Food": String(localized: "Food", comment: "Icon category")
        case "Nature": String(localized: "Nature", comment: "Icon category")
        case "People": String(localized: "People", comment: "Icon category")
        case "Symbols": String(localized: "Symbols", comment: "Icon category")
        case "Arrows & shapes": String(localized: "Arrows & shapes", comment: "Icon category")
        case "Brands": String(localized: "Brands", comment: "Icon category")
        default: name
        }
    }
}
