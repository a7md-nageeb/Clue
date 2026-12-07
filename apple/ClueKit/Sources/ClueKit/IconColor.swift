import Foundation

/// A note's icon color, like folder colors on the Mac. See
/// docs/native-migration/icon-colors.md. The name is stored, not the color
/// code; grey is the default and is stored as nil. IconColor.kt on Android
/// follows the same rules.
public enum IconColor: String, Sendable, Hashable, CaseIterable, Identifiable {
    case grey, blue, red, yellow, green, purple

    /// Unknown values (from a newer app version) and nil read as grey.
    public init(stored: String?) {
        self = stored.flatMap(IconColor.init(rawValue:)).flatMap { $0 == .grey ? nil : $0 } ?? .grey
    }

    /// The value saved in `icon_color`: nil for grey.
    public var stored: String? { self == .grey ? nil : rawValue }

    /// The name shown under the color dot and read by VoiceOver.
    public var name: String { self == .grey ? "Default" : rawValue.prefix(1).uppercased() + rawValue.dropFirst() }

    public var id: String { rawValue }

    /// The colors offered to pick. Grey (Default) isn't one: it's what a
    /// note is when no color is picked, so it's never shown as a choice.
    public static let choices: [IconColor] = allCases.filter { $0 != .grey }

    /// SQL matching notes of this color; grey includes unknown values,
    /// which read as grey.
    var sqlFilter: String {
        self == .grey
            ? "(icon_color IS NULL OR icon_color NOT IN ('blue', 'red', 'yellow', 'green', 'purple'))"
            : "icon_color = '\(rawValue)'"
    }
}
