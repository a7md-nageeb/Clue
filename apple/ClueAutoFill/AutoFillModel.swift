import ClueKit
import Foundation
import LocalAuthentication
import Observation

/// Reads the clues the app allows AutoFill to offer. Never writes: the
/// database is opened read-only and no sync runs here.
@MainActor @Observable
final class AutoFillModel {
    enum State {
        case loading
        /// Nobody is signed in and guest mode is off.
        case signedOut
        /// App lock is on and Face ID / passcode didn't pass.
        case locked
        case failed
        case ready([Item])
    }

    private static let appGroup = "group.com.forgottenthings.forgottenThings"
    // Keys written by the app's AutoFillBridge.
    private static let ownerKey = "autofill.owner"
    private static let lockedKey = "autofill.locked"
    private static let guestOwner = "guest"

    var state: State = .loading
    var query = ""

    /// The clues matching `query`, best first.
    var results: [Item] {
        guard case .ready(let items) = state else { return [] }
        return FuzzySearch.filter(items, query: query)
    }

    func load() async {
        let defaults = UserDefaults(suiteName: Self.appGroup)
        guard let owner = defaults?.string(forKey: Self.ownerKey) else {
            state = .signedOut
            return
        }
        if defaults?.bool(forKey: Self.lockedKey) == true {
            state = .loading
            guard await unlock() else {
                state = .locked
                return
            }
        }
        let userId = owner == Self.guestOwner ? nil : owner
        do {
            let db = try ClueDatabase.openReadOnly(at: Self.databaseURL)
            let items = try await db.read { db in
                try Item.notePage(userId: userId, limit: 500).fetchAll(db)
            }
            state = .ready(items.filter { !Self.text(for: $0).isEmpty })
        } catch {
            state = .failed
        }
    }

    /// Same as the app's `AppModel.databaseURL` on iOS.
    private static var databaseURL: URL {
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
            ?? URL.applicationSupportDirectory
        return base.appending(path: "Clue/notes.sqlite")
    }

    /// What gets typed: the note's text, or its title when it has no text.
    /// Same rule as copying from the widget.
    static func text(for item: Item) -> String {
        if !item.content.isEmpty { return item.content }
        return item.title.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func unlock() async -> Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            // No passcode set: nothing to check against, like the app.
            return true
        }
        return (try? await context.evaluatePolicy(
            .deviceOwnerAuthentication,
            localizedReason: String(localized: "Unlock your clues to fill them in.")
        )) ?? false
    }

    func retryUnlock() {
        Task { await load() }
    }
}
