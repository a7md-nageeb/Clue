// Quick paste: ⌃⌥C anywhere opens a small Clue picker; choosing a clue types
// it into the app you were in. The Mac's stand-in for iOS AutoFill, which
// can't insert text on macOS (see docs/autofill-plan.md).
import AppKit
import ApplicationServices
import Carbon.HIToolbox
import ClueKit
import LocalAuthentication
import SwiftUI

@MainActor @Observable
final class QuickPasteModel {
    enum State { case loading, signedOut, locked, ready([Item]) }

    var state: State = .loading
    var query = ""
    var selection = 0

    var results: [Item] {
        guard case .ready(let items) = state else { return [] }
        return FuzzySearch.filter(items, query: query)
    }

    func moveSelection(_ step: Int) {
        let count = results.count
        guard count > 0 else { return }
        selection = min(max(selection + step, 0), count - 1)
    }

    /// What gets typed: the note's text, or its title when it has no text.
    static func text(for item: Item) -> String {
        if !item.content.isEmpty { return item.content }
        return item.title.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

final class QuickPasteController: NSObject, NSWindowDelegate {
    static let shared = QuickPasteController()

    /// Fetches the clues to offer, or nil when nobody is signed in. Set by AppModel.
    var loadNotes: (() async -> [Item]?)?
    /// Whether app lock is on. Set by AppModel.
    var isLocked: () -> Bool = { false }

    private var panel: NSPanel?
    private let model = QuickPasteModel()
    /// The app that was in front when the picker opened; the clue goes there.
    private var target: NSRunningApplication?

    func setup() {
        GlobalHotKey.quickPaste.register { [weak self] in self?.toggle() }
    }

    func toggle() {
        if panel?.isVisible == true { close() } else { show() }
    }

    func show() {
        let front = NSWorkspace.shared.frontmostApplication
        target = front?.bundleIdentifier == Bundle.main.bundleIdentifier ? nil : front
        model.query = ""
        model.selection = 0
        model.state = .loading
        let panel = self.panel ?? makePanel()
        self.panel = panel
        position(panel)
        panel.makeKeyAndOrderFront(nil)
        Task { await load() }
    }

    func close() {
        panel?.orderOut(nil)
    }

    private func load() async {
        if isLocked() {
            guard await unlock() else {
                model.state = .locked
                return
            }
        }
        guard let notes = await loadNotes?() else {
            model.state = .signedOut
            return
        }
        model.state = .ready(notes.filter { !QuickPasteModel.text(for: $0).isEmpty })
    }

    func retryUnlock() {
        model.state = .loading
        Task { await load() }
    }

    private func unlock() async -> Bool {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else { return true }
        return (try? await context.evaluatePolicy(.deviceOwnerAuthentication,
                                                  localizedReason: String(localized: "unlock your clues", table: "ClueMac"))) ?? false
    }

    // MARK: Pasting

    func pick(_ item: Item) {
        let text = QuickPasteModel.text(for: item)
        close()
        paste(text)
    }

    /// Puts `text` on the clipboard and presses ⌘V in the target app, then
    /// puts back what was on the clipboard. Without Accessibility access the
    /// clue is only copied, and macOS is asked to show the permission prompt.
    private func paste(_ text: String) {
        let pasteboard = NSPasteboard.general
        let saved = Self.snapshot(pasteboard)
        Clipboard.copy(text)
        let ourChange = pasteboard.changeCount

        let trusted = AXIsProcessTrustedWithOptions(
            ["AXTrustedCheckOptionPrompt": true] as CFDictionary  // kAXTrustedCheckOptionPrompt
        )
        guard trusted, let target else { return }
        target.activate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            Self.pressCommandV()
            // Give the app time to read the clipboard before restoring it,
            // and leave it alone if something else has copied since.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                guard pasteboard.changeCount == ourChange else { return }
                Self.restore(saved, to: pasteboard)
            }
        }
    }

    private static func pressCommandV() {
        let source = CGEventSource(stateID: .combinedSessionState)
        let vKey = CGKeyCode(kVK_ANSI_V)
        let down = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: true)
        let up = CGEvent(keyboardEventSource: source, virtualKey: vKey, keyDown: false)
        down?.flags = .maskCommand
        up?.flags = .maskCommand
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    private static func snapshot(_ pasteboard: NSPasteboard) -> [[NSPasteboard.PasteboardType: Data]] {
        (pasteboard.pasteboardItems ?? []).map { item in
            Dictionary(uniqueKeysWithValues: item.types.compactMap { type in item.data(forType: type).map { (type, $0) } })
        }
    }

    private static func restore(_ items: [[NSPasteboard.PasteboardType: Data]], to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        guard !items.isEmpty else { return }
        pasteboard.writeObjects(items.map { entries in
            let item = NSPasteboardItem()
            for (type, data) in entries { item.setData(data, forType: type) }
            return item
        })
    }

    // MARK: Panel

    private func makePanel() -> NSPanel {
        // Non-activating: typing goes to the picker while the other app stays
        // in front, so ⌘V lands where the user was.
        let panel = QuickPastePanel(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 380),
            styleMask: [.nonactivatingPanel, .titled, .fullSizeContentView],
            backing: .buffered, defer: true
        )
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.contentView = NSHostingView(rootView: QuickPasteView(
            model: model,
            onPick: { [weak self] in self?.pick($0) },
            onCancel: { [weak self] in self?.close() },
            onUnlock: { [weak self] in self?.retryUnlock() }
        ))
        return panel
    }

    /// Centered on the screen with the mouse, a little above the middle.
    private func position(_ panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return panel.center() }
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: visible.midX - size.width / 2,
                                     y: visible.midY - size.height / 2 + visible.height / 8))
    }

    /// Clicking elsewhere closes the picker.
    func windowDidResignKey(_ notification: Notification) { close() }
}

/// A panel that can take typing without a title bar of its own.
private final class QuickPastePanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

extension AppModel {
    /// Gives quick paste the notes, the account and app lock.
    func setupQuickPaste() {
        let controller = QuickPasteController.shared
        controller.isLocked = { [weak self] in self?.biometricsEnabled ?? true }
        controller.loadNotes = { [weak self] in
            guard let self, userId != nil || guestMode else { return nil }
            let owner = userId
            return try? await store.writer.read { db in try Item.notePage(userId: owner, limit: 500).fetchAll(db) }
        }
        controller.setup()
    }
}
