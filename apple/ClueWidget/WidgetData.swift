import Foundation
import UIKit

enum WidgetPalette {
  static let ocean300 = UIColor(red: 102 / 255, green: 157 / 255, blue: 242 / 255, alpha: 1)
  static let ocean100 = UIColor(red: 196 / 255, green: 219 / 255, blue: 255 / 255, alpha: 1)
  static let ocean900 = UIColor(red: 15 / 255, green: 35 / 255, blue: 67 / 255, alpha: 1)
  static let charcoal50 = UIColor(red: 245 / 255, green: 245 / 255, blue: 247 / 255, alpha: 1)
  static let charcoal600 = UIColor(red: 64 / 255, green: 64 / 255, blue: 65 / 255, alpha: 1)
  static let charcoal500 = UIColor(red: 92 / 255, green: 92 / 255, blue: 94 / 255, alpha: 1)
  static let charcoal900 = UIColor(red: 20 / 255, green: 20 / 255, blue: 20 / 255, alpha: 1)
}

struct WidgetCategory: Codable, Hashable {
  let icon: String
  let count: Int
}

struct WidgetItem: Codable, Hashable, Identifiable {
  let id: String
  let title: String
  let content: String
  let icon: String
  /// The icon color's stored name; nil is the default grey.
  var color: String?
  let isPinned: Bool
  let hasTitle: Bool
  let displayTitle: String
}

struct WidgetSnapshot: Codable {
  let totalCount: Int
  let categories: [WidgetCategory]
  let items: [WidgetItem]
  /// Icon names an earlier icon pack used, and the icon each became.
  var renames: [String: String]?

  /// The current name for an icon the widget saved earlier.
  func current(_ icon: String) -> String { renames?[icon] ?? icon }
}

enum WidgetDataStore {
  static let appGroupId = "group.com.forgottenthings.forgottenThings"
  static let filterKey = "widget_filter_icon"
  static let pendingCopyKey = "widget_pending_copy"
  private static let privacyKey = "widget_notes_private"

  /// The app sets this to false only while notes may be shown: someone is
  /// signed in or in guest mode, and app lock is off.
  static var notesArePrivate: Bool {
    defaults.synchronize()
    return defaults.object(forKey: privacyKey) as? Bool ?? true
  }

  static func setPrivacy(_ enabled: Bool) {
    defaults.set(enabled, forKey: privacyKey)
    defaults.synchronize()
    if enabled, let snapshot = dataDirectory?.appendingPathComponent("snapshot.json") {
      try? FileManager.default.removeItem(at: snapshot)
    }
  }

  static func clearLegacyPendingCopy() {
    defaults.removeObject(forKey: pendingCopyKey)
    defaults.synchronize()
  }

  static var dataDirectory: URL? {
    FileManager.default
      .containerURL(forSecurityApplicationGroupIdentifier: appGroupId)?
      .appendingPathComponent("widget_data", isDirectory: true)
  }

  static var defaults: UserDefaults {
    UserDefaults(suiteName: appGroupId) ?? .standard
  }

  static var selectedFilter: String? {
    get {
      defaults.string(forKey: filterKey)?.nilIfEmpty
    }
    set {
      if let newValue, !newValue.isEmpty {
        defaults.set(newValue, forKey: filterKey)
      } else {
        defaults.removeObject(forKey: filterKey)
      }
    }
  }

  /// The saved filter, or nil when its category no longer has any items.
  static func activeFilter(in snapshot: WidgetSnapshot) -> String? {
    guard let filter = selectedFilter.map(snapshot.current),
          snapshot.categories.contains(where: { $0.icon == filter })
    else { return nil }
    return filter
  }

  /// Items matching the active filter, pinned first.
  static func matchingItems(from snapshot: WidgetSnapshot) -> [WidgetItem] {
    let filter = activeFilter(in: snapshot)
    let items = filter.map { icon in snapshot.items.filter { $0.icon == icon } } ?? snapshot.items
    return items.filter(\.isPinned) + items.filter { !$0.isPinned }
  }

  /// Chip order: the categories picked in Edit Widget that still exist, otherwise most-used first.
  static func chipCategories(from snapshot: WidgetSnapshot, preferred: [String]) -> [WidgetCategory] {
    var seen = Set<String>()
    let picked = preferred.map(snapshot.current).compactMap { icon -> WidgetCategory? in
      guard seen.insert(icon).inserted else { return nil }
      return snapshot.categories.first(where: { $0.icon == icon })
    }
    return picked.isEmpty ? snapshot.categories : picked
  }

  /// "person-square" -> "Person square", "sticky-note" -> "Sticky note".
  static func displayName(for icon: String) -> String {
    var words: [String] = []
    var current = ""
    for character in icon {
      if character == "-" || character == "_" || character.isUppercase {
        if !current.isEmpty { words.append(current) }
        current = character.isUppercase ? String(character) : ""
      } else {
        current.append(character)
      }
    }
    if !current.isEmpty { words.append(current) }
    let sentence = words.map { $0.lowercased() }.joined(separator: " ")
    return sentence.prefix(1).uppercased() + sentence.dropFirst()
  }

  static func copyText(for itemId: String) -> String {
    guard let item = loadSnapshot().items.first(where: { $0.id == itemId }) else { return "" }
    let text = item.content.isEmpty ? item.displayTitle : item.content
    return text
  }

  static func loadSnapshot() -> WidgetSnapshot {
    guard !notesArePrivate,
          let file = dataDirectory?.appendingPathComponent("snapshot.json"),
          let data = try? Data(contentsOf: file),
          let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data)
    else {
      return WidgetSnapshot(totalCount: 0, categories: [], items: [])
    }
    return snapshot
  }

  // Images come from the app's icon catalog, built into this extension.

  static func logoImage() -> UIImage? {
    UIImage(named: "clue_logo")
  }

  static func copyImage() -> UIImage? {
    UIImage(named: "line/copy")
  }

  private static let aliases: [String: [String]] = [
    "hotel": ["hotel", "bed"],
    "parking": ["parking", "car"],
    "wifi": ["wifi", "radio-waves"],
    "lock": ["lock", "lock-locked"],
    "seat": ["seat", "ticket"],
    "code": ["code", "qr-code"],
    "note": ["note", "sticky-note"],
  ]

  /// A note icon with the app's aliases and its fallback to "note".
  static func iconImage(named icon: String) -> UIImage? {
    for name in (aliases[icon] ?? [icon]) + ["note"] {
      if let image = UIImage(named: "item/\(name)") { return image }
    }
    return nil
  }

  static func iconData(named icon: String) -> Data? {
    iconImage(named: icon)?.pngData()
  }
}

private extension String {
  var nilIfEmpty: String? { isEmpty ? nil : self }
}
