// The menu bar list of notes, from macos/Runner/MenuBarController.swift.
// The Flutter app sent the notes over a method channel; here the app model
// pushes them in directly.
import AppKit
import ClueKit

/// The menu bar list of clues, kept short: a search field, then Top (pinned
/// clues), Recent (the last few copied or edited) and one row per icon group
/// that opens its clues to the side. A search lists every match flat.
/// Clicking a clue copies it.
final class MenuBarController: NSObject, NSMenuDelegate, NSSearchFieldDelegate {
    static let shared = MenuBarController()

    private var statusItem: NSStatusItem?
    private var notes: [Item] = []
    private var protected = false
    private var iconCache: [String: NSImage] = [:]

    /// What's typed in the search field, cleared each time the menu closes.
    private var query = ""
    /// Quit Clue. Its ⌘Q is drawn in the title, lined up with the group
    /// counts, because a real key equivalent adds a column to every row and
    /// pushes the counts away from the submenu arrows.
    private var quitItem: NSMenuItem?
    /// Where the group counts (and ⌘Q) right-align, from the title's start.
    private var countColumn: CGFloat = 175
    private let searchField = NSSearchField()
    private lazy var searchItem: NSMenuItem = makeSearchItem()
    /// How many clues Recent shows.
    private static let recentCount = 5
    /// When each clue was last copied from the menu, by id, for Recent.
    private static let copiedKey = "clue.menuBar.lastCopied"
    private var lastCopied: [String: Date] = (UserDefaults.standard.dictionary(forKey: copiedKey) as? [String: Date]) ?? [:]
    /// Note rows and section headers carry this tag, so filtering can swap them in place
    /// while the menu stays open and the search field keeps focus.
    private static let noteTag = 7_001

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
    func update(_ notes: [Item], protected: Bool) {
        self.protected = protected
        self.notes = protected ? [] : notes
        if let menu = statusItem?.menu, menu.items.contains(searchItem) == !self.notes.isEmpty {
            // The menu may be open: only swap the clue rows, so it doesn't close.
            refreshNotes(in: menu)
        } else {
            rebuildMenu()
        }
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
            searchItem.menu?.removeItem(searchItem)
            menu.addItem(searchItem)
            menu.addItem(.separator())
            refreshNotes(in: menu)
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
        let quit = NSMenuItem(title: "Quit Clue", action: #selector(quitApp), keyEquivalent: "")
        quit.target = self
        menu.addItem(quit)
        quitItem = quit
        updateQuitTitle()
        // The real ⌘Q, hidden so it takes no width.
        let quitKey = NSMenuItem(title: "Quit Clue", action: #selector(quitApp), keyEquivalent: "q")
        quitKey.target = self
        quitKey.isHidden = true
        quitKey.allowsKeyEquivalentWhenHidden = true
        menu.addItem(quitKey)

        statusItem?.menu?.cancelTracking()
        statusItem?.menu = menu
    }

    // MARK: Search field

    private func makeSearchItem() -> NSMenuItem {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 240, height: 30))
        searchField.placeholderString = "Search clues"
        searchField.sendsSearchStringImmediately = true
        searchField.sendsWholeSearchString = false
        searchField.focusRingType = .none
        searchField.delegate = self
        searchField.target = self
        searchField.action = #selector(searchChanged)
        searchField.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(searchField)
        NSLayoutConstraint.activate([
            searchField.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 10),
            searchField.trailingAnchor.constraint(equalTo: container.trailingAnchor, constant: -10),
            searchField.centerYAnchor.constraint(equalTo: container.centerYAnchor),
        ])
        container.autoresizingMask = .width
        let item = NSMenuItem()
        item.view = container
        return item
    }

    @objc private func searchChanged() {
        query = searchField.stringValue
        if let menu = statusItem?.menu { refreshNotes(in: menu) }
    }

    func controlTextDidChange(_ notification: Notification) { searchChanged() }

    // MARK: Colors

    /// The app's icon color, following the menu's light or dark appearance.
    private static func dynamicColor(_ color: IconColor) -> NSColor {
        NSColor(name: nil) { appearance in
            NSColor(Palette.iconColor(color, dark: appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua))
        }
    }

    // MARK: Clue rows

    /// Replaces the clue rows for the current search. With no
    /// search, clues sit under their icon's name, groups in list order
    /// (pinned and newest first); a search lists the best matches first.
    private func refreshNotes(in menu: NSMenu) {
        guard menu.items.contains(searchItem) else { return }
        for item in menu.items where item.tag == Self.noteTag { menu.removeItem(item) }
        let firstSeparator = menu.items.firstIndex { $0.isSeparatorItem } ?? menu.numberOfItems
        var index = firstSeparator + 1

        func add(_ item: NSMenuItem) {
            item.tag = Self.noteTag
            menu.insertItem(item, at: index)
            index += 1
        }

        var shown = notes
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !term.isEmpty { shown = FuzzySearch.filter(shown, query: term) }

        if shown.isEmpty {
            let empty = NSMenuItem(title: "No matching clues", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            add(empty)
            return
        }
        if !term.isEmpty {
            for note in shown { add(row(for: note)) }
            updateRowWidths(in: menu)
            return
        }

        // Top: the pinned clues, as in the app.
        let pinned = shown.filter(\.isPinned)
        if !pinned.isEmpty {
            add(.sectionHeader(title: "Top"))
            for note in pinned { add(row(for: note)) }
        }

        // Recent: the last few copied from here or edited, not already in Top.
        let recent = shown.filter { !$0.isPinned }
            .sorted { lastUsed($0) > lastUsed($1) }
            .prefix(Self.recentCount)
        if !recent.isEmpty {
            add(.sectionHeader(title: "Recent"))
            for note in recent { add(row(for: note)) }
        }

        // Every clue, one row per icon group that opens its clues to the side.
        var order: [String] = []
        var groups: [String: [Item]] = [:]
        for note in shown {
            if groups[note.category] == nil { order.append(note.category) }
            groups[note.category, default: []].append(note)
        }
        add(.sectionHeader(title: "All clues"))
        // Every group's count lines up on the right, just past the longest name.
        let names = order.map { IconSearch.name(ofId: $0) }
        countColumn = (names.map { ($0 as NSString).size(withAttributes: [.font: Self.groupFont]).width }.max() ?? 0)
            + Self.groupIconWidth + 40
        updateQuitTitle()
        for (category, name) in zip(order, names) {
            let notes = groups[category] ?? []
            let group = NSMenuItem(title: name, action: nil, keyEquivalent: "")
            group.attributedTitle = groupTitle(name, icon: category, count: notes.count, countColumn: countColumn)
            let submenu = NSMenu()
            for note in notes {
                let item = row(for: note)
                (item.view as? MenuBarItemRowView)?.updateWidth(Self.submenuWidth)
                submenu.addItem(item)
            }
            group.submenu = submenu
            add(group)
        }
        updateRowWidths(in: menu)
    }

    private static let submenuWidth: CGFloat = 260
    private static let groupFont = NSFont.menuFont(ofSize: 0)
    /// The icon and the gap after it.
    private static let groupIconWidth: CGFloat = 16 + 8

    /// A group row: its icon in the text color, the name lighter so the icon
    /// leads, and the count as a plain light grey number on the right.
    private func groupTitle(_ name: String, icon category: String, count: Int, countColumn: CGFloat) -> NSAttributedString {
        let title = NSMutableAttributedString()
        if let icon = icon(for: category) {
            // The gap after the icon is part of the image: kern on an
            // attachment is ignored.
            let attachment = NSTextAttachment()
            attachment.image = Self.tinted(icon, .labelColor, trailing: Self.groupIconWidth - 16)
            attachment.bounds = CGRect(x: 0, y: -3, width: Self.groupIconWidth, height: 16)
            title.append(NSAttributedString(attachment: attachment))
        }
        title.append(NSAttributedString(string: name, attributes: [
            .font: Self.groupFont, .foregroundColor: NSColor.secondaryLabelColor,
        ]))
        title.append(NSAttributedString(string: "\t\(count)", attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: Self.groupFont.pointSize - 1, weight: .regular),
            .foregroundColor: NSColor.tertiaryLabelColor,
        ]))
        let paragraph = NSMutableParagraphStyle()
        paragraph.tabStops = [NSTextTab(textAlignment: .right, location: countColumn)]
        title.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: title.length))
        return title
    }

    /// `image` drawn in `color`, following light and dark mode as it draws.
    /// `trailing` adds clear space after the image.
    private static func tinted(_ image: NSImage, _ color: NSColor, trailing: CGFloat = 0) -> NSImage {
        let size = NSSize(width: 16 + trailing, height: 16)
        return NSImage(size: size, flipped: false) { _ in
            let rect = NSRect(x: 0, y: 0, width: 16, height: 16)
            image.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
    }

    private func updateQuitTitle() {
        guard let quitItem else { return }
        let title = NSMutableAttributedString(string: "Quit Clue", attributes: [.font: Self.groupFont])
        title.append(NSAttributedString(string: "\t⌘Q", attributes: [
            .font: Self.groupFont, .foregroundColor: NSColor.tertiaryLabelColor,
        ]))
        let paragraph = NSMutableParagraphStyle()
        paragraph.tabStops = [NSTextTab(textAlignment: .right, location: countColumn)]
        title.addAttribute(.paragraphStyle, value: paragraph, range: NSRange(location: 0, length: title.length))
        quitItem.attributedTitle = title
    }

    /// When a clue was last copied from the menu or edited, whichever is later.
    private func lastUsed(_ note: Item) -> Date {
        max(lastCopied[note.id] ?? .distantPast, note.updatedAt)
    }

    private func updateRowWidths(in menu: NSMenu) {
        let width = max(menu.size.width, 240)
        for case let row as MenuBarItemRowView in menu.items.compactMap(\.view) { row.updateWidth(width) }
    }

    private func row(for note: Item) -> NSMenuItem {
        let row = MenuBarItemRowView(
            icon: icon(for: note.icon),
            tint: Self.dynamicColor(note.color),
            title: displayTitle(for: note.title, content: note.content),
            content: note.content
        )
        let menuItem = NSMenuItem()
        menuItem.view = row
        menuItem.target = self
        menuItem.action = #selector(copyItem(_:))
        menuItem.representedObject = note
        row.onActivate = { [weak menuItem] in
            guard let menuItem, let target = menuItem.target, let action = menuItem.action else { return }
            NSApp.sendAction(action, to: target, from: menuItem)
        }
        return menuItem
    }

    func menuWillOpen(_ menu: NSMenu) {
        let width = max(menu.size.width, 240)
        for case let row as MenuBarItemRowView in menu.items.compactMap(\.view) {
            row.updateWidth(width)
        }
        // Typing goes straight to the search field.
        DispatchQueue.main.async { [searchField] in searchField.window?.makeFirstResponder(searchField) }
    }

    func menuDidClose(_ menu: NSMenu) {
        guard !query.isEmpty else { return }
        query = ""
        searchField.stringValue = ""
        refreshNotes(in: menu)
    }

    @objc private func copyItem(_ sender: NSMenuItem) {
        // Rows sit in the menu itself or in a group's submenu.
        guard !protected, let note = sender.representedObject as? Item, let menu = statusItem?.menu,
              sender.menu === menu || sender.menu?.supermenu === menu else { return }
        Clipboard.copy(note.content)
        // Recent puts it first next time.
        lastCopied[note.id] = Date()
        if lastCopied.count > 50 {
            lastCopied = Dictionary(uniqueKeysWithValues: lastCopied.sorted { $0.value > $1.value }.prefix(50).map { ($0.key, $0.value) })
        }
        UserDefaults.standard.set(lastCopied, forKey: Self.copiedKey)
        refreshNotes(in: menu)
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

    /// The note's icon as a 16 pt template image; the row tints it with the clue's color.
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
                        MenuBarController.shared.update(page, protected: false)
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
