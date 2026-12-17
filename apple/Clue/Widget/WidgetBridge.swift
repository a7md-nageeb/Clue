// Feeds the home-screen widget and handles its links.
import ClueKit
import Foundation
import WidgetKit

/// Writes `widget_data/snapshot.json` in the App Group, the file the widget
/// reads. ClueWidget/WidgetData.swift decodes it; keep the two in step.
enum WidgetBridge {
    static let kind = "ClueWidget"
    private static let privacyKey = "widget_notes_private"
    static let pendingShareKey = "clue.pendingShare"

    static var defaults: UserDefaults { UserDefaults(suiteName: AppConfig.appGroup) ?? .standard }

    private static var directory: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppConfig.appGroup)?
            .appending(path: "widget_data", directoryHint: .isDirectory)
    }

    private static var snapshotURL: URL? { directory?.appending(path: "snapshot.json") }

    /// Shows `notes` in the widget, or hides everything when `notes` is nil
    /// (signed out, or app lock on).
    static func publish(_ notes: [Item]?) {
        if let notes {
            write(notes)
            defaults.set(false, forKey: privacyKey)
        } else {
            defaults.set(true, forKey: privacyKey)
            if let snapshotURL { try? FileManager.default.removeItem(at: snapshotURL) }
        }
        WidgetCenter.shared.reloadAllTimelines()
    }

    private static func write(_ notes: [Item]) {
        guard let directory, let snapshotURL else { return }
        var counts: [String: Int] = [:]
        for note in notes { counts[iconName(note), default: 0] += 1 }
        let categories = counts.sorted { $0.value > $1.value }.map { ["icon": $0.key, "count": $0.value] as [String: Any] }
        let items = notes.map { note -> [String: Any] in
            let title = note.title.trimmingCharacters(in: .whitespacesAndNewlines)
            return [
                "id": note.id,
                "title": note.title,
                "content": note.content,
                "icon": iconName(note),
                "color": note.color.stored ?? NSNull(),
                "isPinned": note.isPinned,
                "hasTitle": !title.isEmpty,
                "displayTitle": title.isEmpty ? note.content.trimmingCharacters(in: .whitespacesAndNewlines) : title,
            ]
        }
        let payload: [String: Any] = [
            "totalCount": notes.count, "categories": categories, "items": items,
            // Old icon names the widget may have saved (a filter, picked chips) and their new ones.
            "renames": IconRenames.map,
        ]
        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let data = try JSONSerialization.data(withJSONObject: payload)
            try data.write(to: snapshotURL, options: .atomic)
        } catch {}
    }

    private static func iconName(_ note: Item) -> String {
        let icon = note.icon?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return icon.isEmpty ? "note" : IconRenames.current(icon)
    }

    /// Text the share extension left behind, removed once read.
    static func takePendingShare() -> String? {
        guard let text = defaults.string(forKey: pendingShareKey), !text.isEmpty else { return nil }
        defaults.removeObject(forKey: pendingShareKey)
        return text
    }
}

extension AppModel {
    /// Keeps the widget in step with the notes, the account and app lock.
    func watchWidget() async {
        // No widget on the Mac; its menu bar list comes from its own watcher.
        #if os(macOS)
        return
        #endif
        while !Task.isCancelled {
            AutoFillBridge.publish(userId: userId, guestMode: guestMode, locked: biometricsEnabled)
            let visible = biometricsEnabled == false && (userId != nil || guestMode)
            let owner = userId
            guard visible else {
                WidgetBridge.publish(nil)
                await waitForWidgetInputsToChange()
                continue
            }
            let notes = Task {
                // A burst of changes (auto-save while typing) reloads the
                // widget once, with the latest notes.
                var publish: Task<Void, Never>?
                defer { publish?.cancel() }
                do {
                    for try await page in store.observe({ db in try Item.notePage(userId: owner, limit: 500).fetchAll(db) }) {
                        publish?.cancel()
                        publish = Task {
                            try? await Task.sleep(for: .milliseconds(500))
                            // Still showing this account's notes: not locked or switched meanwhile.
                            guard !Task.isCancelled, !biometricsEnabled, userId == owner, owner != nil || guestMode
                            else { return }
                            WidgetBridge.publish(page)
                        }
                    }
                } catch {}
            }
            await waitForWidgetInputsToChange()
            notes.cancel()
        }
    }

    private func waitForWidgetInputsToChange() async {
        await withCheckedContinuation { continuation in
            withObservationTracking {
                _ = (biometricsEnabled, userId, guestMode)
            } onChange: {
                continuation.resume()
            }
        }
    }

    /// `forgotten-things://copy?id=…`, `://create`, `://share`.
    func handle(url: URL) {
        switch url.host {
        case "copy":
            guard !biometricsEnabled,
                  let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                    .queryItems?.first(where: { $0.name == "id" })?.value
            else { return }
            Task { await copyFromWidget(id: id) }
        case "create":
            if phase == .ready, userId != nil || guestMode { path = [.create] }
        case "share":
            openPendingShare()
        default:
            break
        }
    }

    private func copyFromWidget(id: String) async {
        guard let note = try? await store.item(id: id), note.userId == userId, note.deletedAt == nil else { return }
        let title = note.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let text = note.content.isEmpty ? (title.isEmpty ? note.content : title) : note.content
        guard !text.isEmpty else { return }
        Clipboard.copy(text)
        Haptics.copy()
        Sounds.play(.copy)
        toasts.show(String(localized: "Copied to clipboard!"))
    }

    /// Opens the new-note screen with shared text, like `_showSharedLinkSheet`.
    func openPendingShare() {
        guard phase == .ready, userId != nil || guestMode, let link = WidgetBridge.takePendingShare() else { return }
        var title = String(localized: "Shared Link")
        if let url = URL(string: link.trimmingCharacters(in: .whitespacesAndNewlines)),
           url.scheme != nil, let host = url.host(), !host.isEmpty {
            title = host
        }
        Haptics.confirm()
        path = [.share(content: link, title: title)]
    }
}
