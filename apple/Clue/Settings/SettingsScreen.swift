// settings_screen.dart and its widgets: account card, backup, cloud sync,
// app lock, theme, toast position, text size and sign out.
import ClueKit
import LocalAuthentication
import SwiftUI
import UniformTypeIdentifiers

struct SettingsScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    @State private var pending: Int?
    @State private var guestNotes: [Item] = []
    @State private var showingGuestImport = false
    @State private var signOutPending: Int?
    @State private var removeLocalData = false
    #if os(macOS)
    @State private var startAtStartup = LaunchAtLogin.isEnabled
    @State private var menuBarOnly = AppAppearanceController.isMenuBarOnlyEnabled()
    #endif

    private var dark: Bool { scheme == .dark }
    private var text: Color { dark ? .white : Palette.charcoal900 }
    private var muted: Color { dark ? .white(0.5) : Palette.charcoal400 }
    private var secondary: Color { dark ? .white(0.58) : Palette.charcoal500 }
    private static let signOutCoral = Color(argb: 0xFF992929)

    var body: some View {
        @Bindable var model = model
        GlassPage(title: "Settings", headerTop: 8, headerBottom: 12, contentTop: 84) {
            VStack(alignment: .leading, spacing: 0) {
                accountCard
                if model.userId != nil, !guestNotes.isEmpty {
                    Button("Import guest notes") { showingGuestImport = true }
                        .font(.nunito(14, 600))
                        .foregroundStyle(Palette.primaryOcean)
                        .padding(.vertical, 10)
                        .padding(.horizontal, 12)
                }

                section("Export and Recover") { BackupActions() }.padding(.top, 20)

                if let userId = model.userId {
                    section("Cloud sync") {
                        SettingsCard(height: 72) {
                            settingsRow(icon: "cloud", title: "Sync data", subtitle: syncSubtitle(userId)) {
                                SecondaryButton(action: { Task { await model.engine.sync() } }) {
                                    ClueIcon.item("arrows-rotate-clockwise-horizontal").icon(24, text)
                                }
                                .frame(width: 48, height: 48)
                            }
                        }
                    }
                    .padding(.top, 20)
                }

                #if os(macOS)
                macSection.padding(.top, 20)
                #endif

                section("Security") {
                    SettingsCard {
                        settingsRow(icon: "id-touch", title: "Biometric app lock",
                                    subtitle: "Locks Clue and hides notes from widgets and the menu bar") {
                            SettingsToggle(isOn: model.biometricsEnabled) { setBiometrics($0) }
                        }
                    }
                }
                .padding(.top, 20)

                section("Appearance") {
                    VStack(spacing: 12) {
                        ThemeModeControl(mode: $model.themeMode)
                        SettingsCard(height: 72) {
                            settingsRow(icon: "alignLayout-bottom", title: "Toast at bottom",
                                        subtitle: "Show above the search bar") {
                                SettingsToggle(isOn: model.toastFromBottom) { value in
                                    model.toastFromBottom = value
                                    model.toasts.show(value ? "Toasts at the bottom" : "Toasts at the top")
                                }
                            }
                        }
                    }
                }
                .padding(.top, 20)

                section("Text Size") {
                    SettingsCard(height: 76) {
                        NoteTextSizeControl(index: $model.noteTextSizeIndex, dark: dark, showBackground: false)
                    }
                }
                .padding(.top, 20)

                if let userId = model.userId {
                    SecondaryButton(action: { Task { await confirmSignOut(userId) } }) {
                        HStack(spacing: 12) {
                            ClueIcon.line("arrow-fromBracket-right").icon(24, dark ? Palette.coral : Self.signOutCoral)
                            Text("Sign Out").font(.nunito(16, 700)).foregroundStyle(dark ? Palette.coral : Self.signOutCoral)
                        }
                    }
                    .frame(height: 56)
                    .padding(.top, 20)
                }

                if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
                    Text("Ahmed Nageeb · v\(version)")
                        .font(.nunito(11, 600))
                        .foregroundStyle(dark ? .white(0.38) : Palette.ocean900.opacity(0.45))
                        .frame(maxWidth: .infinity)
                        .padding(.top, 24)
                }
            }
        }
        .task(id: model.userId) { await observePending() }
        .task(id: model.userId) { await observeGuestNotes() }
        .sheet(isPresented: $showingGuestImport) {
            GuestImportSheet(destination: model.accountEmail ?? "account \(model.userId ?? "")", notes: guestNotes) { ids in
                Task { await model.importGuestNotes(ids) }
            }
        }
        .sheet(isPresented: Binding(get: { signOutPending != nil }, set: { if !$0 { signOutPending = nil } })) {
            signOutSheet
        }
    }

    // MARK: Pieces

    #if os(macOS)
    /// The macOS section from settings_screen.dart.
    private var macSection: some View {
        section("macOS") {
            VStack(spacing: 12) {
                SettingsCard(height: 72) {
                    settingsRow(icon: "power", title: "Start at startup", subtitle: "Launch when you log in") {
                        SettingsToggle(isOn: startAtStartup) { value in
                            if LaunchAtLogin.set(value) {
                                startAtStartup = value
                            } else {
                                startAtStartup = LaunchAtLogin.isEnabled
                                model.toasts.show("Failed to update startup setting.", isSuccess: false)
                            }
                        }
                    }
                }
                SettingsCard(height: 72) {
                    settingsRow(icon: "menu", title: "Menu bar only", subtitle: "Hide Clue from the dock") {
                        SettingsToggle(isOn: menuBarOnly) { value in
                            menuBarOnly = value
                            AppAppearanceController.setMenuBarOnly(value) { success in
                                if !success {
                                    menuBarOnly = AppAppearanceController.isMenuBarOnlyEnabled()
                                    model.toasts.show("Failed to update menu bar setting.", isSuccess: false)
                                } else if value {
                                    model.toasts.show("Clue is now in the menu bar. Open it from the Clue icon.")
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    #endif

    private func section<Body: View>(_ title: String, @ViewBuilder _ body: () -> Body) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.nunito(16, 700)).foregroundStyle(muted)
            body()
        }
    }

    private func settingsRow<Trailing: View>(
        icon: String, title: String, subtitle: String, @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ClueIcon.item(icon).icon(24, muted)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.nunito(16, 600)).foregroundStyle(text)
                Text(subtitle).font(.nunito(16)).foregroundStyle(secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
    }

    @ViewBuilder
    private var accountCard: some View {
        if model.userId == nil {
            SettingsCard {
                HStack(spacing: 12) {
                    ClueIcon.item("person-plus").icon(24, text)
                        .frame(width: 48, height: 48)
                        .background(Circle().fill(dark ? Color.white(0.06) : Palette.charcoal50)
                            .overlay(Circle().strokeBorder(dark ? Color.white(0.1) : Palette.charcoal100, lineWidth: 1)))
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Guest").font(.nunito(16, 600)).foregroundStyle(text)
                        Text("Link account to sync").font(.nunito(16)).foregroundStyle(secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    PrimaryButton(action: { model.goToSignIn() }) {
                        Text("Sign in").font(.nunito(16, 700)).foregroundStyle(Palette.charcoal50)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                    }
                    .fixedSize()
                }
            }
        } else {
            SettingsCard {
                HStack(spacing: 12) {
                    ClueIcon.item("person-checkmark").icon(24, Palette.green)
                        .frame(width: 48, height: 48)
                        .background(Circle().fill(dark ? Palette.green.opacity(0.12) : Color(argb: 0xFFEEFFF3))
                            .overlay(Circle().strokeBorder(dark ? Palette.green.opacity(0.3) : Color(argb: 0xFFA2FFBF), lineWidth: 1)))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(model.accountEmail ?? "No email").font(.nunito(16, 600)).foregroundStyle(text).lineLimit(1)
                        Text(model.accountProviderLabel).font(.nunito(16)).foregroundStyle(secondary).lineLimit(2)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func syncSubtitle(_ userId: String) -> String {
        let pendingLabel: String? = switch pending {
        case 1: "1 note to sync"
        case let count? where count > 1: "\(count) notes to sync"
        default: nil
        }
        switch model.syncState {
        case .syncing: return "Syncing..."
        case .offline: return pendingLabel.map { "Offline · \($0)" } ?? "Offline"
        case .error: return pendingLabel.map { "Sync failed · \($0)" } ?? "Sync failed"
        case .pending: return pendingLabel ?? "Sync pending"
        case .idle, .synced:
            if let pendingLabel { return pendingLabel }
            if pending == nil { return "Checking sync status..." }
            if let last = model.lastSyncedAt(userId) {
                let formatter = DateFormatter()
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.dateFormat = "h:mm a"
                return "Last synced \(formatter.string(from: last).lowercased())"
            }
            return "Waiting for first sync"
        }
    }

    private func setBiometrics(_ on: Bool) {
        guard on else {
            model.biometricsEnabled = false
            return
        }
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            model.toasts.show("Biometrics setup failed or not supported.", isSuccess: false)
            return
        }
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Lock Clue with Face ID") { success, _ in
            Task { @MainActor in
                if success {
                    model.biometricsEnabled = true
                } else {
                    model.toasts.show("Biometrics setup failed or not supported.", isSuccess: false)
                }
            }
        }
    }

    // MARK: Sign out

    private func confirmSignOut(_ userId: String) async {
        removeLocalData = false
        signOutPending = (try? await model.store.pendingCount(userId: userId)) ?? 0
    }

    private var signOutSheet: some View {
        let count = signOutPending ?? 0
        return VStack(alignment: .leading, spacing: 16) {
            Text("Sign out").font(.nunito(20, 700)).foregroundStyle(dark ? .white : Palette.ocean900)
            Button {
                removeLocalData.toggle()
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: removeLocalData ? "checkmark.square.fill" : "square")
                        .font(.system(size: 20))
                        .foregroundStyle(removeLocalData ? Palette.primaryOcean : muted)
                    Text("Remove this account’s notes from this device")
                        .font(.nunito(16, 500))
                        .foregroundStyle(text)
                        .multilineTextAlignment(.leading)
                }
            }
            .buttonStyle(PressStyle())
            if removeLocalData {
                Text(count == 0 ? "You can download your synced notes again after signing in."
                     : count == 1 ? "One note has unsynced changes. Removing local data permanently discards those changes."
                     : "\(count) notes have unsynced changes. Removing local data permanently discards those changes.")
                    .font(.nunito(14))
                    .foregroundStyle(count == 0 ? secondary : Palette.coral600)
            }
            HStack(spacing: 12) {
                SecondaryButton(action: { signOutPending = nil }) {
                    Text("Cancel").font(.nunito(16, 700)).foregroundStyle(dark ? .white : Palette.ocean900)
                }
                .frame(height: 48)
                PrimaryButton(color: removeLocalData ? Palette.coral : Palette.ocean300, action: {
                    let remove = removeLocalData
                    signOutPending = nil
                    Task { await model.signOut(removeLocalData: remove, approvedPending: count) }
                }) {
                    Text(removeLocalData ? "Sign out and remove" : "Sign out")
                        .font(.nunito(16, 700)).foregroundStyle(Palette.charcoal50)
                }
                .frame(height: 48)
            }
            .padding(.top, 8)
        }
        .padding(20)
        .presentationDetents([.height(removeLocalData ? 300 : 230)])
        .presentationCornerRadius(28)
        .animation(.easeOut(duration: 0.2), value: removeLocalData)
    }

    // MARK: Data

    private func observePending() async {
        guard let userId = model.userId else { pending = 0; return }
        do {
            for try await count in model.store.observe({ db in
                try Item.pendingCount(db, userId: userId)
            }) {
                pending = count
            }
        } catch {}
    }

    private func observeGuestNotes() async {
        guard model.userId != nil else { guestNotes = []; return }
        do {
            for try await notes in model.store.observe({ db in try Item.guestNotes().fetchAll(db) }) {
                guestNotes = notes
            }
        } catch {}
    }
}

// MARK: Shared pieces

struct SettingsCard<Content: View>: View {
    var height: CGFloat?
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        content
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: height)
            .background(GlassCard(radius: 16))
    }
}

/// The ocean pill switch from settings_screen.dart.
struct SettingsToggle: View {
    var isOn: Bool
    var onChange: (Bool) -> Void

    var body: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            if isOn {
                PrimaryButtonSurface(cornerRadius: 200).transition(.opacity)
            } else {
                Capsule().fill(Palette.charcoal200.opacity(0.8))
                    .overlay(Capsule().stroke(Palette.charcoal200.opacity(0.96), lineWidth: 2).blur(radius: 1).clipShape(Capsule()))
                    .hairlineShadow()
                    .transition(.opacity)
            }
            Circle()
                .fill(Palette.charcoal50)
                .frame(width: 20, height: 20)
                .shadow(color: Color(argb: 0x1A141414), radius: 1, x: -0.5, y: -0.5)
                .shadow(color: Color(argb: 0x26141414), radius: 1, x: 1, y: 1)
                .padding(4)
        }
        .frame(width: 48, height: 28)
        .clipShape(Capsule())
        .contentShape(Capsule())
        .onTapGesture {
            withAnimation(.timingCurve(0.33, 1, 0.68, 1, duration: 0.2)) { onChange(!isOn) }
        }
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

/// theme_mode_control.dart, as a compact segmented control: an inset track
/// with a sliding ocean pill, radii nested 10 → 7 around the 3 pt inset.
struct ThemeModeControl: View {
    @Binding var mode: Int
    @Environment(\.colorScheme) private var scheme
    @Namespace private var selection

    private static let options = [(0, "System", "display"), (1, "Light", "sun"), (2, "Dark", "moon")]

    var body: some View {
        let dark = scheme == .dark
        let text = dark ? Color.white : Palette.charcoal900
        let muted = dark ? Color.white(0.5) : Palette.charcoal400
        SettingsCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    ClueIcon.line("palette").icon(24, muted)
                    Text("Theme").font(.nunito(16, 600)).foregroundStyle(text)
                }
                HStack(spacing: 0) {
                    ForEach(Self.options, id: \.0) { option in
                        let selected = mode == option.0
                        HStack(spacing: 6) {
                            ClueIcon.line(option.2).icon(18, selected ? .white : muted)
                            Text(option.1).font(.nunito(14, 700)).foregroundStyle(selected ? .white : text).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background {
                            if selected {
                                PrimaryButtonSurface(cornerRadius: 7)
                                    .matchedGeometryEffect(id: "selection", in: selection)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation(.spring(duration: 0.3, bounce: 0.12)) { mode = option.0 }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                    }
                }
                .padding(3)
                .background {
                    let track = RoundedRectangle(cornerRadius: 10, style: .continuous)
                    track.fill(dark ? Color.white(0.06) : Palette.charcoal50)
                        .overlay(track.strokeBorder(dark ? Color.white(0.08) : Color.black.opacity(0.05), lineWidth: 1))
                }
            }
        }
    }
}

// MARK: Backup (note_backup_actions.dart)

struct BackupActions: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @State private var busy = false
    @State private var message: String?
    @State private var importing = false
    @State private var pendingRestore: [Item]?

    var body: some View {
        let dark = scheme == .dark
        let secondary = dark ? Color.white(0.58) : Palette.charcoal500
        VStack(alignment: .leading, spacing: 12) {
            action(dark: dark, icon: "arrow-down", title: "Export backup", subtitle: "Save a copy of your notes") {
                Task { await export() }
            }
            action(dark: dark, icon: "history", title: "Restore backup", subtitle: "Recover notes from a backup file") {
                importing = true
            }
            Text("Backups include active and archived notes for the current account or guest. The file contains readable note text. Save it somewhere private.")
                .font(.nunito(14))
                .foregroundStyle(secondary)
            if busy {
                ProgressView().progressViewStyle(.linear).tint(Palette.ocean300)
                    .accessibilityLabel("Processing backup")
            }
            if let message {
                Text(message).font(.nunito(14)).foregroundStyle(secondary)
            }
        }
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
            let destination = model.userId == nil ? "Guest on this device" : model.accountEmail ?? "your signed-in account"
            Text("Add \(pendingRestore?.count ?? 0) notes to \(destination) as new copies? Archived notes keep their archive status. Restoring the same backup again creates additional copies.")
        }
    }

    private func action(dark: Bool, icon: String, title: String, subtitle: String, perform: @escaping () -> Void) -> some View {
        let iconColor = dark ? Color.white(0.5) : Palette.charcoal400
        return SettingsCard {
            Button(action: perform) {
                HStack(alignment: .top, spacing: 12) {
                    ClueIcon.item(icon).icon(24, iconColor)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title).font(.nunito(16, 600)).foregroundStyle(dark ? .white : Palette.charcoal900)
                        Text(subtitle).font(.nunito(16)).foregroundStyle(dark ? .white(0.58) : Palette.charcoal500)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    ClueIcon.line("arrow-right-alt2").icon(24, iconColor)
                }
                .frame(minHeight: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            .disabled(busy)
            .opacity(busy ? 0.5 : 1)
        }
    }

    private func export() async {
        guard !busy else { return }
        busy = true
        message = nil
        defer { busy = false }
        let userId = model.userId
        do {
            let notes = try await model.store.writer.read { db in try Item.backup(userId: userId).fetchAll(db) }
            let data = try NoteBackup.encode(notes)
            let url = FileManager.default.temporaryDirectory
                .appending(path: "clue-backup-\(Int64(Date().timeIntervalSince1970 * 1_000_000)).json")
            try data.write(to: url, options: .atomic)
            presentShareSheet(url)
            message = "Backup prepared. Save the file somewhere you can recover it."
        } catch {
            message = "Couldn’t export your notes. Check available storage and try again."
        }
    }

    private func read(_ result: Result<URL, any Error>) async {
        guard case let .success(url) = result else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let data = try Data(contentsOf: url)
            pendingRestore = try NoteBackup.decode(data, userId: model.userId)
            message = nil
        } catch is NoteBackup.Failure {
            message = "This file isn’t a supported Clue backup."
        } catch {
            message = "Couldn’t restore the backup. Check the file and available storage, then try again."
        }
    }

    private func restore(_ notes: [Item]) async {
        busy = true
        defer { busy = false }
        do {
            try await model.restoreBackup(notes)
            message = "\(notes.count) notes restored on this device."
        } catch {
            message = "Couldn’t restore the backup. Check the file and available storage, then try again."
        }
    }
}

// MARK: Guest import (guest_note_import_dialog.dart)

struct GuestImportSheet: View {
    var destination: String
    var notes: [Item]
    var onImport: (Set<String>) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var selected = Set<String>()

    var body: some View {
        let allSelected = selected.count == notes.count
        NavigationStack {
            List {
                Section {
                    ForEach(notes) { note in
                        let label = (note.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? note.content : note.title)
                            .trimmingCharacters(in: .whitespacesAndNewlines)
                        Button {
                            if selected.contains(note.id) { selected.remove(note.id) } else { selected.insert(note.id) }
                        } label: {
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(label.isEmpty ? "Untitled note" : label).font(.nunito(16)).lineLimit(2)
                                    if note.archivedAt != nil {
                                        Text("Archived").font(.nunito(14)).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Image(systemName: selected.contains(note.id) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selected.contains(note.id) ? Palette.primaryOcean : .secondary)
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                } header: {
                    Text("Selected notes will move from this device to \(destination).")
                        .textCase(nil)
                }
            }
            .navigationTitle("Import guest notes")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .primaryAction) {
                    Button(allSelected ? "Clear selection" : "Select all") {
                        selected = allSelected ? [] : Set(notes.map(\.id))
                    }
                }
                #if os(iOS)
                let movePlacement = ToolbarItemPlacement.bottomBar
                #else
                let movePlacement = ToolbarItemPlacement.confirmationAction
                #endif
                ToolbarItem(placement: movePlacement) {
                    Button(selected.count == 1 ? "Move 1 note" : "Move \(selected.count) notes") {
                        onImport(selected)
                        dismiss()
                    }
                    .disabled(selected.isEmpty)
                }
            }
        }
    }
}
