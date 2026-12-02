import ClueKit
import ClueSupabase
import Foundation
import Network
import Observation
import OSLog
import Supabase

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
    var noteTextSizeIndex: Int {
        didSet { UserDefaults.standard.set(noteTextSizeIndex, forKey: AppSettings.noteTextSizeKey) }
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
    }

    /// The database lives in the App Group container so the widget and share
    /// extension can read it.
    static var databaseURL: URL {
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppConfig.appGroup)
            ?? URL.applicationSupportDirectory
        return base.appending(path: "Clue/notes.sqlite")
    }

    // MARK: Launch

    func launch() async {
        guard phase == .loading else { return }
        await importFromFlutterApp()
        userId = auth.currentUserId
        phase = .ready

        Task { await watchSyncEvents() }
        Task { await watchAuth() }
        network.onReconnect = { [engine] in Task { await engine.sync() } }
        network.start()
        await engine.start()
    }

    /// First launch after updating from the Flutter app: copy its notes,
    /// settings and session. Safe to call on every launch.
    private func importFromFlutterApp() async {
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
        Task { await engine.sync() }
    }

    // MARK: Notes

    func addNote(title: String, content: String) async {
        let now = Date()
        let note = Item(
            userId: userId,
            title: title,
            content: content,
            createdAt: now,
            updatedAt: now,
            syncStatus: userId == nil ? .synced : .pendingInsert
        )
        await write { try await self.store.save(note) }
    }

    /// Deletes and offers Undo, like the Flutter home screen.
    func delete(_ note: Item) async {
        if note.userId == nil {
            await write { try await self.store.deleteGuestItem(id: note.id) }
        } else {
            await write { try await self.store.softDelete(id: note.id) }
        }
        let owner = userId
        toasts.show("Item deleted", actionLabel: "Undo", duration: .seconds(4)) { [weak self] in
            guard let self else { return }
            Task { await self.write { try await self.store.restoreDeleted(note, userId: owner) } }
        }
    }

    /// Archives an active note or restores an archived one, with Undo.
    func toggleArchived(_ note: Item) async {
        let archive = note.archivedAt == nil
        let owner = userId
        await write { try await self.store.setArchived(id: note.id, userId: owner, archived: archive) }
        toasts.show(archive ? "Archived" : "Moved back to notes", actionLabel: "Undo", duration: .seconds(4)) { [weak self] in
            guard let self else { return }
            Task {
                await self.write {
                    try await self.store.edit(id: note.id, userId: owner) { item in
                        item.archivedAt = note.archivedAt
                        item.showArchivedInMenuBar = note.showArchivedInMenuBar
                    }
                }
            }
        }
    }

    private func write(_ change: @escaping () async throws -> Void) async {
        do {
            try await change()
            if userId != nil { await engine.scheduleSync() }
        } catch {
            log.error("Could not save: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: Account

    func signInWithApple(idToken: String, rawNonce: String) async throws {
        try await auth.signInWithApple(idToken: idToken, rawNonce: rawNonce)
        userId = auth.currentUserId
        guestMode = false
        await engine.accountChanged()
    }

    /// Signs out and keeps this account's notes on the device. The full
    /// keep-or-remove choice comes with the settings screen.
    func signOut() async {
        await engine.pause()
        do {
            try await auth.signOut()
        } catch {
            log.error("Sign-out failed: \(error.localizedDescription, privacy: .public)")
        }
        userId = auth.currentUserId
        syncState = .idle
        await engine.resume()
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
