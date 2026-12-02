import Foundation

/// Settings the Flutter app saved through `shared_preferences`, which puts
/// them in `UserDefaults.standard` with a `flutter.` prefix.
public struct LegacyPreferences: Sendable, Equatable {
    public enum ThemeMode: Int, Sendable { case system = 0, light = 1, dark = 2 }

    public var themeMode: ThemeMode?
    public var biometricsEnabled: Bool?
    public var noteTextSizeIndex: Int?
    public var toastFromBottom: Bool?
    public var guestMode: Bool?
    public var startAtLogin: Bool?
    public var menuBarOnly: Bool?
    public var lastSyncedAt: [String: Date] = [:]
    /// The supabase_flutter session JSON, including the refresh token.
    public var supabaseSession: String?

    public var isEmpty: Bool { self == LegacyPreferences() }

    /// The refresh token from the stored session, if there is one.
    public var refreshToken: String? {
        guard let data = supabaseSession?.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return nil }
        return json["refresh_token"] as? String
    }

    static let prefix = "flutter."

    /// - Parameter supabaseURL: The project URL; the session key is
    ///   `sb-<project ref>-auth-token`.
    public static func read(from defaults: UserDefaults, supabaseURL: URL) -> LegacyPreferences {
        func value(_ key: String) -> Any? { defaults.object(forKey: prefix + key) }
        func bool(_ key: String) -> Bool? { (value(key) as? NSNumber)?.boolValue }
        func int(_ key: String) -> Int? { (value(key) as? NSNumber)?.intValue }

        var prefs = LegacyPreferences()
        prefs.themeMode = int("theme_mode").flatMap(ThemeMode.init(rawValue:))
        prefs.biometricsEnabled = bool("biometrics_enabled")
        prefs.noteTextSizeIndex = int("note_text_size_index")
        prefs.toastFromBottom = bool("toast_from_bottom")
        prefs.guestMode = bool("guest_mode_enabled")
        prefs.startAtLogin = bool("startAtStartupPrefsKey")
        prefs.menuBarOnly = bool("menuBarOnlyPrefsKey")
        prefs.supabaseSession = value(sessionKey(supabaseURL)) as? String

        let syncedPrefix = prefix + "last_synced_at."
        for (key, raw) in defaults.dictionaryRepresentation() where key.hasPrefix(syncedPrefix) {
            if let millis = (raw as? NSNumber)?.int64Value {
                prefs.lastSyncedAt[String(key.dropFirst(syncedPrefix.count))] = Timestamp.date(millis: millis)
            }
        }
        return prefs
    }

    /// Removes every `flutter.` key, including the plain-text session. Call
    /// once the settings and session have been moved over.
    public static func removeAll(from defaults: UserDefaults) {
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(prefix) {
            defaults.removeObject(forKey: key)
        }
    }

    static func sessionKey(_ supabaseURL: URL) -> String {
        let ref = supabaseURL.host()?.split(separator: ".").first.map(String.init) ?? ""
        return "sb-\(ref)-auth-token"
    }
}
