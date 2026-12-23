// Backup & Restore, opened from Settings: export the notes to a
// `clue-notes` file, or add the notes from one.
import ClueKit
import SwiftUI
import UniformTypeIdentifiers

struct BackupScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @State private var busy = false
    @State private var status: Status?
    @State private var importing = false
    @State private var pendingRestore: [Item]?
    @State private var counts: (notes: Int, archived: Int)?

    private struct Status: Equatable {
        var text: String
        var failed: Bool
    }

    private var dark: Bool { scheme == .dark }
    private var text: Color { dark ? .white : Palette.charcoal900 }
    private var secondary: Color { dark ? .white(0.58) : Palette.charcoal500 }
    private var destination: String {
        model.userId == nil ? String(localized: "Guest on this device") : model.accountEmail ?? String(localized: "Your account")
    }

    var body: some View {
        GlassPage(title: "Backup & Restore", headerTop: 8, headerBottom: 12, contentTop: 84) {
            VStack(alignment: .leading, spacing: 16) {
                summary
                if let status { banner(status) }
                actionCard(
                    icon: "arrow-down", tint: Palette.ocean300,
                    title: "Export backup",
                    detail: "Save every active and archived note to a file you can keep in Files, iCloud Drive or anywhere else."
                ) {
                    PrimaryButton(radius: 14, action: { Task { await export() } }) {
                        buttonLabel("Export notes", icon: "arrow-down", color: Palette.ocean50)
                    }
                    .frame(height: 48)
                }
                actionCard(
                    icon: "history", tint: Palette.teal,
                    title: "Restore backup",
                    detail: "Add the notes from a Clue backup file. Restored notes are added as new copies, so nothing here is replaced."
                ) {
                    SecondaryButton(radius: 14, action: { importing = true }) {
                        buttonLabel("Choose backup file", icon: "history", color: text)
                    }
                    .frame(height: 48)
                }
                privacyNote
            }
            .disabled(busy)
            .animation(.easeOut(duration: 0.2), value: status)
        }
        .task { await loadCounts() }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .data]) { result in
            Task { await read(result) }
        }
        .alert("Restore backup", isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } })) {
            Button("Cancel", role: .cancel) { pendingRestore = nil }
            Button("Restore") {
                let notes = pendingRestore ?? []
                pendingRestore = nil
                Task { await restore(notes) }
            }
        } message: {
            Text("Add \(pendingRestore?.count ?? 0) notes to \(destination) as new copies? Archived notes keep their archive status. Restoring the same backup again creates additional copies.")
        }
    }

    // MARK: Pieces

    private var summary: some View {
        HStack(spacing: 14) {
            ClueIcon.line("history").icon(26, Palette.primaryOcean)
                .frame(width: 52, height: 52)
                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Palette.ocean300.opacity(dark ? 0.16 : 0.12)))
            VStack(alignment: .leading, spacing: 2) {
                Text(countsLabel).font(.nunito(18, 700)).foregroundStyle(text)
                Text(destination).font(.nunito(14, 500)).foregroundStyle(secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if busy { ProgressView().tint(Palette.ocean300) }
        }
        .padding(14)
        .background(GlassCard(radius: 20))
    }

    private var countsLabel: String {
        guard let counts else { return String(localized: "Your notes") }
        // One plural-ready key: English one reads "1 note".
        let notes = String(localized: "\(counts.notes) notes")
        return counts.archived > 0 ? String(localized: "\(notes) · \(counts.archived) archived") : notes
    }

    private func actionCard<Button: View>(
        icon: String, tint: Color, title: LocalizedStringKey, detail: LocalizedStringKey, @ViewBuilder button: () -> Button
    ) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                ClueIcon.line(icon).icon(22, tint)
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(tint.opacity(dark ? 0.16 : 0.12)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.nunito(17, 700)).foregroundStyle(text)
                    Text(detail).font(.nunito(14)).foregroundStyle(secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            button()
        }
        .padding(14)
        .background(GlassCard(radius: 20))
    }

    private func buttonLabel(_ title: LocalizedStringKey, icon: String, color: Color) -> some View {
        HStack(spacing: 8) {
            ClueIcon.line(icon).icon(20, color)
            Text(title).font(.nunito(16, 700)).foregroundStyle(color)
        }
    }

    private func banner(_ status: Status) -> some View {
        let color = status.failed ? Palette.coral : Palette.green
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: status.failed ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
                .font(.system(size: 18))
                .foregroundStyle(color)
            Text(status.text).font(.nunito(14, 600)).foregroundStyle(text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(color.opacity(dark ? 0.14 : 0.1)))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(color.opacity(0.25), lineWidth: 1))
        .transition(.opacity.combined(with: .move(edge: .top)))
    }

    private var privacyNote: some View {
        HStack(alignment: .top, spacing: 10) {
            ClueIcon.line("lock-locked").icon(18, secondary)
            Text("Backup files hold your note text as plain, readable text. Keep them somewhere private.")
                .font(.nunito(13))
                .foregroundStyle(secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4)
    }

    // MARK: Actions

    private func loadCounts() async {
        let userId = model.userId
        let notes = try? await model.store.writer.read { db in try Item.backup(userId: userId).fetchAll(db) }
        if let notes { counts = (notes.count, notes.filter { $0.archivedAt != nil }.count) }
    }

    private func export() async {
        guard !busy else { return }
        busy = true
        status = nil
        defer { busy = false }
        let userId = model.userId
        do {
            let notes = try await model.store.writer.read { db in try Item.backup(userId: userId).fetchAll(db) }
            let data = try NoteBackup.encode(notes)
            let url = FileManager.default.temporaryDirectory
                .appending(path: "clue-backup-\(Int64(Date().timeIntervalSince1970 * 1_000_000)).json")
            try data.write(to: url, options: .atomic)
            presentShareSheet(url)
            status = Status(text: String(localized: "Backup ready. Save the file somewhere you can find it later."), failed: false)
        } catch {
            status = Status(text: String(localized: "Couldn’t export your notes. Check available storage and try again."), failed: true)
        }
    }

    private func read(_ result: Result<URL, any Error>) async {
        guard case let .success(url) = result else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            pendingRestore = try NoteBackup.decode(data, userId: model.userId)
            status = nil
        } catch is NoteBackup.Failure {
            status = Status(text: String(localized: "This file isn’t a supported Clue backup."), failed: true)
        } catch {
            status = Status(text: String(localized: "Couldn’t read the backup. Check the file and try again."), failed: true)
        }
    }

    private func restore(_ notes: [Item]) async {
        busy = true
        defer { busy = false }
        do {
            try await model.restoreBackup(notes)
            status = Status(text: String(localized: "\(notes.count) notes restored."), failed: false)
            await loadCounts()
        } catch {
            status = Status(text: String(localized: "Couldn’t restore the backup. Check the file and available storage, then try again."), failed: true)
        }
    }
}
