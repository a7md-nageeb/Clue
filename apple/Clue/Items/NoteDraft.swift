// Auto-save for the note screen: what's typed is written to the device a
// moment after typing stops, and at once on leaving, going to the
// background or opening the more menu. Uploads wait for a pause too.
import ClueKit
import Foundation

@Observable
final class NoteDraft {
    /// What the screen would save: the title as shown (empty when hidden),
    /// trimmed, the text trimmed, and the icon.
    struct Values: Equatable {
        var title: String
        var content: String
        var icon: String?
        var color: IconColor
    }

    static let typingPause: Duration = .milliseconds(800)

    /// The note as last written to the device; nil until a new note has text.
    private(set) var saved: Item?
    /// The note was made during this visit, so clearing its text removes it.
    private(set) var createdHere = false
    let id: String
    private var debounce: Task<Void, Never>?
    private var writing: Task<Void, Never>?
    private var reportedFailure = false

    init(item: Item?) {
        saved = item
        id = item?.id ?? UUID().uuidString.lowercased()
    }

    /// Typing: saves once it pauses.
    func changed(_ values: Values, model: AppModel) {
        debounce?.cancel()
        debounce = Task { [weak self] in
            try? await Task.sleep(for: Self.typingPause)
            guard !Task.isCancelled else { return }
            await self?.flush(values, model: model, upload: SyncEngine.typingDelay)
        }
    }

    /// Saves now. Writes run one after another, so a new note is inserted once.
    func flush(_ values: Values, model: AppModel, upload: Duration = SyncEngine.editDelay) async {
        debounce?.cancel()
        let previous = writing
        let task = Task { [weak self] in
            await previous?.value
            await self?.write(values, model: model, upload: upload)
        }
        writing = task
        await task.value
    }

    /// Leaving the screen: saves, and removes a note made this visit whose
    /// text was cleared. An older note keeps its last text.
    func leave(_ values: Values, model: AppModel) {
        Task {
            await flush(values, model: model)
            if values.content.isEmpty, createdHere, let saved {
                createdHere = false
                self.saved = nil
                await model.discardNewNote(saved)
            }
        }
    }

    /// Keeps the saved copy in step with a color or pin saved elsewhere.
    func noteSaved(color: IconColor? = nil, pinned: Bool? = nil) {
        if let color { saved?.color = color }
        if let pinned { saved?.isPinned = pinned }
    }

    private func write(_ values: Values, model: AppModel, upload: Duration) async {
        // Empty text is never saved.
        guard !values.content.isEmpty else { return }
        let isNew = saved == nil
        var note: Item
        if let saved {
            guard saved.title != values.title || saved.content != values.content || saved.icon != values.icon else { return }
            note = saved
        } else {
            let now = Date()
            note = Item(id: id, userId: model.userId, title: "", content: "", createdAt: now, updatedAt: now,
                        syncStatus: model.userId == nil ? .synced : .pendingInsert)
            note.color = values.color
        }
        note.title = values.title
        note.content = values.content
        note.icon = values.icon
        if await model.autosaveNote(note, isNew: isNew, upload: upload) {
            // A color picked while this was saving is kept.
            if let current = saved { note.color = current.color; note.isPinned = current.isPinned }
            saved = note
            if isNew { createdHere = true }
        } else if !reportedFailure {
            reportedFailure = true
            model.toasts.show(
                String(localized: "Couldn’t save on this device. Your draft is still here. Check available storage and try again."),
                isSuccess: false)
        }
    }
}
