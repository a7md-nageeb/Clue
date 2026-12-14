// The menu bar list of notes. The app model pushes the notes in directly.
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
    /// Opens the app on a new, empty clue.
    var onNewClueRequested: (() -> Void)?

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
            icon.accessibilityDescription = String(localized: "Clue", table: "ClueMac")
            button.image = icon
            button.imageScaling = .scaleProportionallyDown
        } else {
            button.title = String(localized: "Clue", table: "ClueMac")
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
            let empty = NSMenuItem(title: protected ? String(localized: "Open Clue to view notes", table: "ClueMac") : String(localized: "No items", table: "ClueMac"), action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        } else {
            searchItem.menu?.removeItem(searchItem)
            menu.addItem(searchItem)
            refreshNotes(in: menu)
        }

        menu.addItem(.separator())
        let refresh = NSMenuItem(title: String(localized: "Refresh", table: "ClueMac"), action: #selector(refreshMenu), keyEquivalent: "")
        refresh.target = self
        refresh.image = NSImage(systemSymbolName: "arrow.clockwise", accessibilityDescription: String(localized: "Refresh", table: "ClueMac"))
        menu.addItem(refresh)

        menu.addItem(.separator())
        // Drawn by us, like Quit, so ⌘N lines up with ⌘Q and the chevrons.
        let newClue = NSMenuItem(title: String(localized: "New Clue", table: "ClueMac"), action: #selector(startNewClue), keyEquivalent: "")
        newClue.target = self
        let newClueRow = MenuBarLabelRowView(icon: nil, title: String(localized: "New Clue", table: "ClueMac"), detail: "⌘N", hasChevron: false)
        newClueRow.onClick = { [weak self] in self?.startNewClue() }
        newClue.view = newClueRow
        menu.addItem(newClue)
        // The real ⌘N, hidden so it takes no width.
        let newClueKey = NSMenuItem(title: String(localized: "New Clue", table: "ClueMac"), action: #selector(startNewClue), keyEquivalent: "n")
        newClueKey.target = self
        newClueKey.isHidden = true
        newClueKey.allowsKeyEquivalentWhenHidden = true
        menu.addItem(newClueKey)
        let open = NSMenuItem(title: String(localized: "Open Clue", table: "ClueMac"), action: #selector(openMainWindow), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        // Drawn by us so ⌘Q lines up with the group rows' chevrons; AppKit
        // would put it in a column of its own, far from them.
        let quit = NSMenuItem(title: String(localized: "Quit Clue", table: "ClueMac"), action: #selector(quitApp), keyEquivalent: "")
        quit.target = self
        let quitRow = MenuBarLabelRowView(icon: nil, title: String(localized: "Quit Clue", table: "ClueMac"), detail: "⌘Q", hasChevron: false)
        quitRow.onClick = { NSApp.terminate(nil) }
        quit.view = quitRow
        menu.addItem(quit)
        // The real ⌘Q, hidden so it takes no width.
        let quitKey = NSMenuItem(title: String(localized: "Quit Clue", table: "ClueMac"), action: #selector(quitApp), keyEquivalent: "q")
        quitKey.target = self
        quitKey.isHidden = true
        quitKey.allowsKeyEquivalentWhenHidden = true
        menu.addItem(quitKey)
        updateRowWidths(in: menu)

        statusItem?.menu?.cancelTracking()
        statusItem?.menu = menu
    }

    // MARK: Search field

    private func makeSearchItem() -> NSMenuItem {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 240, height: 30))
        searchField.placeholderString = String(localized: "Search clues", table: "ClueMac")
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
        // The clue rows start right under the search field.
        var index = menu.index(of: searchItem) + 1

        func add(_ item: NSMenuItem) {
            item.tag = Self.noteTag
            menu.insertItem(item, at: index)
            index += 1
        }

        var shown = notes
        let term = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if !term.isEmpty { shown = FuzzySearch.filter(shown, query: term) }

        if shown.isEmpty {
            let empty = NSMenuItem(title: String(localized: "No matching clues", table: "ClueMac"), action: nil, keyEquivalent: "")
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
            add(.sectionHeader(title: String(localized: "Top", table: "ClueMac", comment: "Menu bar section: pinned clues")))
            for note in pinned { add(row(for: note)) }
        }

        // Recent: the last few copied from here or edited, not already in Top.
        let recent = shown.filter { !$0.isPinned }
            .sorted { lastUsed($0) > lastUsed($1) }
            .prefix(Self.recentCount)
        if !recent.isEmpty {
            add(.sectionHeader(title: String(localized: "Recent", table: "ClueMac")))
            for note in recent { add(row(for: note)) }
        }

        // Every clue, one row per icon group that opens its clues to the side.
        var order: [String] = []
        var groups: [String: [Item]] = [:]
        for note in shown {
            if groups[note.category] == nil { order.append(note.category) }
            groups[note.category, default: []].append(note)
        }
        add(.sectionHeader(title: String(localized: "All clues", table: "ClueMac")))
        // Each group is drawn by us: its icon, the names of the clues in it
        // (the icon's own name, like "Retro TV", means little to the user),
        // then its count 6 pt from the chevron. Hovering opens its clues to
        // the side, as usual.
        for category in order {
            let notes = groups[category] ?? []
            // A group of one is just that clue's row, ready to copy.
            if notes.count == 1 {
                add(row(for: notes[0]))
                continue
            }
            let names = notes.map { displayTitle(for: $0.title, content: $0.content) }.joined(separator: ", ")
            let group = NSMenuItem(title: names, action: nil, keyEquivalent: "")
            group.view = MenuBarLabelRowView(
                icon: icon(for: category), title: names, titleColor: .secondaryLabelColor,
                detail: "\(notes.count)", hasChevron: true
            )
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
    /// When a clue was last copied from the menu or edited, whichever is later.
    private func lastUsed(_ note: Item) -> Date {
        max(lastCopied[note.id] ?? .distantPast, note.updatedAt)
    }

    private func updateRowWidths(in menu: NSMenu) {
        let width = max(menu.size.width, 240)
        for view in menu.items.compactMap(\.view) {
            (view as? MenuBarItemRowView)?.updateWidth(width)
            (view as? MenuBarLabelRowView)?.updateWidth(width)
        }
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
        // A clicked row already played it when it copied.
        if (sender.view as? MenuBarItemRowView)?.isConfirming != true { Sounds.play(.copy) }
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

    @objc private func startNewClue() {
        DispatchQueue.main.async { [weak self] in
            AppAppearanceController.showMainWindow()
            self?.onNewClueRequested?()
        }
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
    /// lock.
    func watchMenuBar() async {
        MenuBarController.shared.onRefreshRequested = { [engine] in Task { await engine.sync() } }
        // On top of whatever page is open, so an unsaved edit isn't lost.
        MenuBarController.shared.onNewClueRequested = { [weak self] in
            guard let self, path.last != .create else { return }
            path.append(.create)
        }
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
