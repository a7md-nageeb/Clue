// The menu bar list of notes, from macos/Runner/MenuBarController.swift.
// The Flutter app sent the notes over a method channel; here the app model
// pushes them in directly.
import AppKit
import ClueKit

struct MenuBarNote {
    let id: String
    let title: String
    let content: String
    let icon: String?
}

final class MenuBarController: NSObject, NSMenuDelegate {
    static let shared = MenuBarController()

    private var statusItem: NSStatusItem?
    private var notes: [MenuBarNote] = []
    private var protected = false
    private var iconCache: [String: NSImage] = [:]

    var onRefreshRequested: (() -> Void)?
    var onOpenRequested: (() -> Void)?

    private override init() {
        super.init()
    }

    func setup() {
        if statusItem == nil { createStatusItem() }
        rebuildMenu()
    }

    /// Recreates the status item after activation policy changes.
    /// NSStatusItem must be created at the correct window layer for the current policy.
    func recreateStatusItem() {
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
            self.statusItem = nil
        }
        createStatusItem()
        rebuildMenu()
    }

    private func createStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem = item
        guard let button = item.button else { return }
        if let icon = NSImage(named: "MenuBarIcon") {
            icon.isTemplate = true
            icon.size = NSSize(width: 14, height: 16)
            icon.accessibilityDescription = "Clue"
            button.image = icon
            button.imageScaling = .scaleProportionallyDown
        } else {
            button.title = "Clue"
        }
    }

    /// `protected` is true while app lock is on: the menu then hides notes.
    func update(_ notes: [MenuBarNote], protected: Bool) {
        self.protected = protected
        self.notes = protected ? [] : notes
        rebuildMenu()
    }

    private func rebuildMenu() {
        let menu = NSMenu()
        menu.autoenablesItems = true
        menu.delegate = self

        if protected || notes.isEmpty {
            let empty = NSMenuItem(title: protected ? "Open Clue to view notes" : "No items", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        } else {
            for note in notes {
                let row = MenuBarItemRowView(icon: icon(for: note.icon),
                                             title: displayTitle(for: note.title, content: note.content),
                                             content: note.content)
                let menuItem = NSMenuItem()
                menuItem.view = row
                menuItem.target = self
                menuItem.action = #selector(copyItem(_:))
                menuItem.representedObject = note.content
                row.onActivate = { [weak menuItem] in
                    guard let menuItem, let target = menuItem.target, let action = menuItem.action else { return }
                    NSApp.sendAction(action, to: target, from: menuItem)
                }
                menu.addItem(menuItem)
            }
        }

        menu.addItem(.separator())
        let refresh = NSMenuItem(title: "Refresh", action: #selector(refreshMenu), keyEquivalent: "")
        refresh.target = self
        refresh.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: "Refresh")
        menu.addItem(refresh)

        menu.addItem(.separator())
        let open = NSMenuItem(title: "Open Clue", action: #selector(openMainWindow), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        let quit = NSMenuItem(title: "Quit Clue", action: #selector(quitApp), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)

        statusItem?.menu?.cancelTracking()
        statusItem?.menu = menu
    }

    func menuWillOpen(_ menu: NSMenu) {
        let width = max(menu.size.width, 220)
        for case let row as MenuBarItemRowView in menu.items.compactMap(\.view) {
            row.updateWidth(width)
        }
    }

    @objc private func copyItem(_ sender: NSMenuItem) {
        guard !protected, sender.menu === statusItem?.menu,
              let content = sender.representedObject as? String else { return }
        Clipboard.copy(content)
    }

    @objc private func refreshMenu() {
        DispatchQueue.main.async { [weak self] in self?.onRefreshRequested?() }
    }

    @objc private func openMainWindow() {
        DispatchQueue.main.async { AppAppearanceController.showMainWindow() }
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }

    private func displayTitle(for title: String, content: String) -> String {
        let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty { return title }
        let content = content.trimmingCharacters(in: .whitespacesAndNewlines)
        return content.count > 40 ? String(content.prefix(40)) + "..." : content
    }

    /// The note's icon as a 16 pt template image, so it follows the menu's
    /// text colour, as the Flutter app's rasterized icons did.
    private func icon(for name: String?) -> NSImage? {
        let asset = ClueIcon.itemAssetName(name)
        if let cached = iconCache[asset] { return cached }
        guard let image = NSImage(named: asset)?.copy() as? NSImage else { return nil }
        image.isTemplate = true
        image.size = NSSize(width: 16, height: 16)
        iconCache[asset] = image
        return image
    }
}

extension AppModel {
    /// Keeps the menu bar list in step with the notes, the account and app
    /// lock, like menubar_sync_listener.dart.
    func watchMenuBar() async {
        MenuBarController.shared.onRefreshRequested = { [engine] in Task { await engine.sync() } }
        while !Task.isCancelled {
            let protected = biometricsEnabled
            let owner = userId
            guard !protected, owner != nil || guestMode else {
                MenuBarController.shared.update([], protected: protected)
                await waitForMenuBarInputsToChange()
                continue
            }
            let notes = Task {
                do {
                    for try await page in store.observe({ db in try Item.menuBar(userId: owner).fetchAll(db) }) {
                        let rows = page.map { MenuBarNote(id: $0.id, title: $0.title, content: $0.content, icon: $0.icon) }
                        MenuBarController.shared.update(rows, protected: false)
                    }
                } catch {}
            }
            await waitForMenuBarInputsToChange()
            notes.cancel()
        }
    }

    private func waitForMenuBarInputsToChange() async {
        await withCheckedContinuation { continuation in
            withObservationTracking {
                _ = (biometricsEnabled, userId, guestMode)
            } onChange: {
                continuation.resume()
            }
        }
    }
}
