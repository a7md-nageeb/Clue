import Foundation

/// Three empty example notes that earlier versions gave every new user. No
/// longer added; kept so untouched ones are still recognised. Same as StarterNotes.kt.
public enum StarterNotes {
    public struct Note: Sendable, Equatable {
        public var title: String
        public var content: String
        public var icon: String
        public var color: IconColor
    }

    /// In the order they show at the top of the list, newest first.
    public static let notes: [Note] = [
        Note(title: "WiFi Password", content: "", icon: "wifi", color: .blue),
        Note(title: "Membership Number", content: "", icon: "wallet", color: .green),
        Note(title: "Parking Spot", content: "", icon: "car", color: .yellow),
    ]

    /// Still exactly as it was added. Untouched examples aren't offered when
    /// guest notes move into an account.
    public static func isUntouched(_ item: Item) -> Bool {
        notes.contains { $0.title == item.title && $0.content == item.content && $0.icon == item.icon }
    }
}
