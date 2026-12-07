import ClueKit
import ClueSupabase
import Foundation
import Network
import Observation
import OSLog
import Supabase
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

private let log = Logger(subsystem: "com.forgottenthings.forgottenThings", category: "app")

/// App-wide state: the notes database, the account and the sync engine.
@Observable
final class AppModel {
    enum Phase: Equatable { case loading, ready, failed(String) }

    private(set) var phase: Phase = .loading
    private(set) var userId: String?
    private(set) var syncState: SyncState = .idle
    var guestMode: Bool {
        didSet { UserDefaults.standard.set(guestMode, forKey: AppSettings.guestModeKey) }
    }

    let toasts = ToastCenter()
    /// Screens pushed over home, like the Flutter navigator stack.
    var path: [Route] = []
    /// The note waiting on the delete confirmation sheet.
    var deleteRequest: Item?
    /// The open more menu, if any.
    var menuRequest: MoreMenuRequest?
    var noteTextSizeIndex: Int {
        didSet { UserDefaults.standard.set(noteTextSizeIndex, forKey: AppSettings.noteTextSizeKey) }
    }
    var toastFromBottom: Bool {
        didSet { UserDefaults.standard.set(toastFromBottom, forKey: AppSettings.toastFromBottomKey) }
    }
    var biometricsEnabled: Bool {
        didSet { UserDefaults.standard.set(biometricsEnabled, forKey: AppSettings.biometricsKey) }
    }
    /// 0 system, 1 light, 2 dark, as the Flutter app stores it.
    var themeMode: Int {
        didSet { UserDefaults.standard.set(themeMode, forKey: AppSettings.themeModeKey) }
    }

    let store: ItemStore
    let auth: ClueAuth
    let engine: SyncEngine
    private let client: SupabaseClient
    private let network = NetworkMonitor()
    private let events: AsyncStream<SyncEvent>

    init() {
        let client = SupabaseClient.clue(url: AppConfig.supabaseURL, publishableKey: AppConfig.supabaseKey)
        let auth = ClueAuth(client: client)
        let store: ItemStore
        do {
            store = ItemStore(try ClueDatabase.open(at: Self.databaseURL))
        } catch {
            log.error("Could not open the notes database: \(error.localizedDescription, privacy: .public)")
            store = ItemStore(try! ClueDatabase.inMemory())
            phase = .failed("Clue couldn't open its notes database.")
        }
        let (events, continuation) = AsyncStream.makeStream(of: SyncEvent.self)
        let network = network
        self.client = client
        self.auth = auth
        self.store = store
        self.events = events
        self.engine = SyncEngine(
            store: store,
            backend: SupabaseSyncBackend(client: client),
            currentUserId: { auth.currentUserId },
            isOnline: { network.isOnline },
            onEvent: { continuation.yield($0) }
        )
        let defaults = UserDefaults.standard
        self.guestMode = defaults.bool(forKey: AppSettings.guestModeKey)
        self.noteTextSizeIndex = defaults.object(forKey: AppSettings.noteTextSizeKey) as? Int ?? NoteTextSizes.defaultIndex
        self.themeMode = defaults.integer(forKey: AppSettings.themeModeKey)
        self.toastFromBottom = defaults.object(forKey: AppSettings.toastFromBottomKey) as? Bool ?? true
        self.biometricsEnabled = defaults.bool(forKey: AppSettings.biometricsKey)
    }

    /// The database lives in the App Group container so the widget and share
    /// extension can read it.
    static var databaseURL: URL {
        if let folder = testFolder { return folder.appending(path: "notes.sqlite") }
        #if os(iOS)
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppConfig.appGroup)
            ?? URL.applicationSupportDirectory
        #else
        // The Mac app has no extensions, so it keeps its own folder.
        let base = URL.applicationSupportDirectory.appending(path: "com.forgottenthings.flutterMacos")
        #endif
        return base.appending(path: "Clue/notes.sqlite")
    }

    /// Debug builds launched with `-testDataFolder <path>` keep their
    /// database there and import `<path>/db.sqlite`, so a test run never
    /// touches the real Flutter data, preferences or session.
    static var testFolder: URL? {
        #if DEBUG
        UserDefaults.standard.string(forKey: "testDataFolder").map { URL(filePath: $0, directoryHint: .isDirectory) }
        #else
        nil
        #endif
    }

    // MARK: Launch

    func launch() async {
        guard phase == .loading else { return }
        await importFromFlutterApp()
        userId = auth.currentUserId
        phase = .ready

        Task { await watchSyncEvents() }
        Task { await watchWidget() }
        #if os(macOS)
        Task { await watchMenuBar() }
        #endif
        Task { await watchAuth() }
        network.onReconnect = { [engine] in Task { await engine.sync() } }
        network.start()
        await engine.start()
    }

    /// First launch after updating from the Flutter app: copy its notes,
    /// settings and session. Safe to call on every launch.
    private func importFromFlutterApp() async {
        if let folder = Self.testFolder {
            // Test run: import a copy, and leave the Flutter app's
            // preferences and session alone.
            _ = try? await LegacyDatabaseImport.run(from: folder.appending(path: "db.sqlite"), into: store)
            return
        }
        if let legacy = LegacyDatabaseImport.defaultLocation {
            do {
                if let result = try await LegacyDatabaseImport.run(from: legacy, into: store) {
                    log.info("Imported \(result.notes) notes from the Flutter app")
                }
            } catch {
                // The old file is left in place, so the next launch retries.
                log.error("Flutter import failed: \(error.localizedDescription, privacy: .public)")
            }
        }

        let defaults = UserDefaults.standard
        let prefs = LegacyPreferences.read(from: defaults, supabaseURL: AppConfig.supabaseURL)
        guard !prefs.isEmpty else { return }
        AppSettings.adopt(prefs)
        if let guest = prefs.guestMode { guestMode = guest }
        if let size = prefs.noteTextSizeIndex { noteTextSizeIndex = size }
        if let mode = prefs.themeMode { themeMode = mode.rawValue }
        if let bottom = prefs.toastFromBottom { toastFromBottom = bottom }
        if let on = prefs.biometricsEnabled { biometricsEnabled = on }

        if let token = prefs.refreshToken, auth.currentUserId == nil {
            do {
                try await auth.restoreLegacySession(refreshToken: token)
            } catch {
                // Keep the old keys so a later launch, perhaps online, can retry.
                log.error("Could not restore the Flutter session: \(error.localizedDescription, privacy: .public)")
                return
            }
        }
        LegacyPreferences.removeAll(from: defaults)
    }

    private func watchAuth() async {
        for await (_, session) in client.auth.authStateChanges {
            let id = session?.user.id.uuidString.lowercased()
            guard id != userId else { continue }
            userId = id
            if id != nil { guestMode = false }
            await engine.accountChanged()
        }
    }

    private func watchSyncEvents() async {
        for await event in events {
            switch event {
            case let .stateChanged(eventUser, state) where eventUser == userId:
                syncState = state
            case let .synced(eventUser, at):
                UserDefaults.standard.set(at, forKey: AppSettings.lastSyncedKey(eventUser))
            default:
                break
            }
        }
    }

    func didBecomeActive() {
        guard phase == .ready else { return }
        openPendingShare()
        Task { await engine.sync() }
    }

    // MARK: Notes

    /// Saves a new note. Returns false, with an error toast, if it failed.
    func createNote(title: String, content: String, icon: String?, color: IconColor = .grey) async -> Bool {
        let now = Date()
        let note = Item(
            userId: userId, title: title, content: content, icon: icon, iconColor: color.stored,
            createdAt: now, updatedAt: now,
            syncStatus: userId == nil ? .synced : .pendingInsert
        )
        return await save { try await self.store.save(note) }
    }

    func updateNote(_ original: Item, title: String, content: String, icon: String?, color: IconColor) async -> Bool {
        if original.title == title, original.content == content, original.icon == icon, original.color == color {
            return true
        }
        let owner = userId
        return await save {
            try await self.store.edit(id: original.id, userId: owner) { item in
                item.title = title
                item.content = content
                item.icon = icon
                item.color = color
            }
        }
    }

    /// Recolors a note's icon straight from the long-press menu.
    func setIconColor(_ note: Item, _ color: IconColor) async -> Bool {
        guard note.color != color else { return true }
        let owner = userId
        let saved = await save { try await self.store.setIconColor(id: note.id, userId: owner, color: color) }
        if !saved { toasts.show("Couldn’t save the color on this device. Try again.", isSuccess: false) }
        return saved
    }

    func setPinned(_ note: Item, _ pinned: Bool) async -> Bool {
        let owner = userId
        let saved = await save {
            try await self.store.edit(id: note.id, userId: owner) { $0.isPinned = pinned }
        }
        if saved {
            toasts.show(pinned ? "Moved to top!" : "Removed from top.")
        } else {
            toasts.show("Couldn’t save the pin on this device. Try again.", isSuccess: false)
        }
        return saved
    }

    /// Shows the delete confirmation sheet.
    func requestDelete(_ note: Item) {
        menuRequest = nil
        deleteRequest = note
    }

    /// Deletes, returns to home and offers Undo, like `confirmAndDeleteItem`.
    func delete(_ note: Item) async {
        let saved = await save {
            if note.userId == nil {
                try await self.store.deleteGuestItem(id: note.id)
            } else {
                try await self.store.softDelete(id: note.id)
            }
        }
        guard saved else {
            toasts.show("Couldn’t delete the note on this device. Try again.", isSuccess: false)
            return
        }
        path.removeAll()
        let owner = userId
        toasts.show("Item deleted", actionLabel: "Undo", duration: .seconds(4)) { [weak self] in
            guard let self else { return }
            Task { _ = await self.save { try await self.store.restoreDeleted(note, userId: owner) } }
        }
    }

    /// Archives an active note or restores an archived one, returns to home
    /// and offers Undo, like `toggleItemArchived`.
    func toggleArchived(_ note: Item) async {
        let archive = note.archivedAt == nil
        let owner = userId
        let saved = await save { try await self.store.setArchived(id: note.id, userId: owner, archived: archive) }
        guard saved else {
            toasts.show(archive ? "Couldn’t archive the note on this device. Try again."
                                : "Couldn’t restore the note from the archive. Try again.", isSuccess: false)
            return
        }
        path.removeAll()
        toasts.show(archive ? "Archived" : "Moved back to notes", actionLabel: "Undo", duration: .seconds(4)) { [weak self] in
            guard let self else { return }
            Task { _ = await self.save { try await self.store.setArchived(id: note.id, userId: owner, archived: !archive) } }
        }
    }

    /// Runs a local write and schedules an upload. Returns whether it saved.
    @discardableResult
    private func save(_ change: @escaping () async throws -> Void) async -> Bool {
        do {
            try await change()
            if userId != nil { await engine.scheduleSync() }
            return true
        } catch {
            log.error("Could not save: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    // MARK: Account

    #if canImport(UIKit)
    func signInWithGoogle(presenting controller: UIViewController) async throws {
        try await auth.signInWithGoogle(presenting: controller)
        await didSignIn()
    }
    #endif

    #if os(macOS)
    /// Google or Apple in the browser, returning to 127.0.0.1.
    func signInInBrowser(_ provider: ClueAuth.BrowserProvider) async throws {
        try await auth.signInInBrowser(provider) { url in NSWorkspace.shared.open(url) }
        NSApp.activate()
        await didSignIn()
    }
    #endif

    func signIn(email: String, password: String) async throws {
        try await auth.signIn(email: email, password: password)
        await didSignIn()
    }

    func signUp(email: String, password: String) async throws {
        try await auth.signUp(email: email, password: password)
        if auth.currentUserId != nil { await didSignIn() }
    }

    private func didSignIn() async {
        guard userId != auth.currentUserId else { return }
        userId = auth.currentUserId
        guestMode = false
        await engine.accountChanged()
    }

    func signInWithApple(idToken: String, rawNonce: String) async throws {
        try await auth.signInWithApple(idToken: idToken, rawNonce: rawNonce)
        userId = auth.currentUserId
        guestMode = false
        await engine.accountChanged()
    }

    var accountEmail: String? { userId == nil ? nil : client.auth.currentUser?.email }

    var accountProviderLabel: String {
        let user = client.auth.currentUser
        let provider = user?.appMetadata["provider"]?.stringValue ?? user?.identities?.first?.provider
        return switch provider {
        case "google": "Signed in by google"
        case "apple": "Signed in by apple"
        case "email": "Signed in by email"
        default: "Signed in"
        }
    }

    func lastSyncedAt(_ userId: String) -> Date? {
        UserDefaults.standard.object(forKey: AppSettings.lastSyncedKey(userId)) as? Date
    }

    /// Leaves guest mode so the sign-in screen shows.
    func goToSignIn() {
        path.removeAll()
        guestMode = false
    }

    /// Moves the chosen guest notes into the signed-in account.
    func importGuestNotes(_ ids: Set<String>) async {
        guard let userId else { return }
        do {
            let count = try await store.importGuestItems(ids, into: userId)
            await engine.scheduleSync()
            let message = switch count {
            case 0: "The selected notes are no longer available."
            case 1: "1 note moved to your account."
            default: "\(count) notes moved to your account."
            }
            toasts.show(message, isSuccess: count > 0)
        } catch {
            toasts.show("Couldn’t move the selected notes.", isSuccess: false)
        }
    }

    /// Signs out on this device. With `removeLocalData`, also deletes this
    /// account's notes, unless more became unsynced than the user approved.
    func signOut(removeLocalData: Bool, approvedPending: Int) async {
        guard let account = userId else { return }
        toasts.dismiss()
        await engine.pause()
        defer { Task { await engine.resume() } }
        do {
            if removeLocalData {
                guard try await store.removeLocalAccountData(userId: account, approvedPending: approvedPending) else {
                    toasts.show("Unsynced changes increased. Review them before removing local notes.", isSuccess: false)
                    return
                }
            }
            try await auth.signOut()
            #if canImport(UIKit)
            ClueAuth.signOutOfGoogle()
            #endif
            userId = auth.currentUserId
            syncState = .idle
            path.removeAll()
            toasts.show(removeLocalData ? "Signed out and removed local notes." : "Signed out. Local notes kept.")
        } catch {
            log.error("Sign-out failed: \(error.localizedDescription, privacy: .public)")
            toasts.show(auth.currentUserId == account
                        ? "Couldn’t finish signing out. Try again."
                        : "Signed out. Some local data couldn’t be cleared.", isSuccess: false)
        }
    }

    /// Writes restored backup notes and schedules their upload.
    func restoreBackup(_ notes: [Item]) async throws {
        try await store.insertBackup(notes)
        if userId != nil { await engine.scheduleSync() }
    }
}

/// Screens pushed over home.
enum Route: Hashable {
    case create
    case detail(Item)
    case archive
    case settings
    case backup
    case developerTools
    case share(content: String, title: String)

    static func == (a: Route, b: Route) -> Bool {
        switch (a, b) {
        case (.create, .create), (.archive, .archive), (.settings, .settings), (.backup, .backup),
             (.developerTools, .developerTools): true
        case let (.share(x, _), .share(y, _)): x == y
        case let (.detail(x), .detail(y)): x.id == y.id
        default: false
        }
    }

    func hash(into hasher: inout Hasher) {
        switch self {
        case .create: hasher.combine(0)
        case .archive: hasher.combine(1)
        case .settings: hasher.combine(2)
        case .backup: hasher.combine(3)
        case .developerTools: hasher.combine(4)
        case let .share(content, _): hasher.combine(content)
        case let .detail(item): hasher.combine(item.id)
        }
    }
}

/// Settings the app keeps in UserDefaults.
enum AppSettings {
    static let guestModeKey = "clue.guestMode"
    static let themeModeKey = "clue.themeMode"
    static let biometricsKey = "clue.biometricsEnabled"
    static let noteTextSizeKey = "clue.noteTextSizeIndex"
    static let toastFromBottomKey = "clue.toastFromBottom"
    static func lastSyncedKey(_ userId: String) -> String { "clue.lastSyncedAt.\(userId)" }

    /// Carries over what the Flutter app stored.
    static func adopt(_ prefs: LegacyPreferences) {
        let defaults = UserDefaults.standard
        if let mode = prefs.themeMode { defaults.set(mode.rawValue, forKey: themeModeKey) }
        if let on = prefs.biometricsEnabled { defaults.set(on, forKey: biometricsKey) }
        if let size = prefs.noteTextSizeIndex { defaults.set(size, forKey: noteTextSizeKey) }
        if let bottom = prefs.toastFromBottom { defaults.set(bottom, forKey: toastFromBottomKey) }
        for (user, date) in prefs.lastSyncedAt { defaults.set(date, forKey: lastSyncedKey(user)) }
    }
}

/// Tracks whether the device has a network path. Read from any thread.
nonisolated final class NetworkMonitor: @unchecked Sendable {
    private let monitor = NWPathMonitor()
    private let lock = NSLock()
    private var online = true
    private var reconnect: (@Sendable () -> Void)?

    var isOnline: Bool { lock.withLock { online } }

    var onReconnect: (@Sendable () -> Void)? {
        get { lock.withLock { reconnect } }
        set { lock.withLock { reconnect = newValue } }
    }

    func start() {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let now = path.status == .satisfied
            let (wasOnline, handler) = self.lock.withLock {
                defer { self.online = now }
                return (self.online, self.reconnect)
            }
            if now, !wasOnline { handler?() }
        }
        monitor.start(queue: DispatchQueue(label: "clue.network"))
    }
}
