import Foundation

/// The server side of sync. `SupabaseSyncBackend` is the real one.
///
/// Network failures should surface as `URLError`, which stops a push and
/// keeps every remaining note queued.
public protocol SyncBackend: Sendable {
    func syncItem(_ params: SyncItemParams) async throws -> UploadResponse
    func fetchChanges(userId: String, after cursor: Int64, limit: Int) async throws -> [ItemChange]
}

public enum SyncState: Sendable, Equatable {
    case idle, syncing, synced, pending, offline, error
}

public enum SyncEvent: Sendable, Equatable {
    case stateChanged(userId: String, SyncState)
    /// A pass finished with nothing left to upload.
    case synced(userId: String, at: Date)
}

/// Runs sync passes for the signed-in account: push pending notes, then
/// pull changes. See docs/native-migration/sync-protocol.md.
///
/// The app calls `sync()` on launch, on returning to the foreground and when
/// the network comes back, and `scheduleSync()` after local edits.
public actor SyncEngine {
    public static let pageSize = 200
    public static let editDelay: Duration = .milliseconds(350)
    /// For saves made while typing, so a note uploads about once per
    /// editing session rather than after every pause.
    public static let typingDelay: Duration = .seconds(5)
    public static let pullInterval: Duration = .seconds(300)
    static let retryDelays: [Int] = [2, 4, 8, 16, 32, 60]

    private let store: ItemStore
    private let backend: any SyncBackend
    private let currentUserId: @Sendable () async -> String?
    private let isOnline: @Sendable () async -> Bool
    private let onEvent: @Sendable (SyncEvent) -> Void

    private var isSyncing = false
    private var syncQueued = false
    private var paused = false
    private var generation = 0
    private var failures = 0
    private var retryTask: Task<Void, Never>?
    private var editTask: Task<Void, Never>?
    private var pullTask: Task<Void, Never>?

    public init(
        store: ItemStore,
        backend: any SyncBackend,
        currentUserId: @escaping @Sendable () async -> String?,
        isOnline: @escaping @Sendable () async -> Bool = { true },
        onEvent: @escaping @Sendable (SyncEvent) -> Void = { _ in }
    ) {
        self.store = store
        self.backend = backend
        self.currentUserId = currentUserId
        self.isOnline = isOnline
        self.onEvent = onEvent
    }

    // MARK: Triggers

    /// Starts the periodic pull and runs a first pass.
    public func start() {
        pullTask?.cancel()
        pullTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: Self.pullInterval)
                guard !Task.isCancelled else { return }
                await self?.sync()
            }
        }
        Task { await sync() }
    }

    public func stop() {
        generation += 1
        pullTask?.cancel()
        editTask?.cancel()
        retryTask?.cancel()
        pullTask = nil
        editTask = nil
        retryTask = nil
    }

    /// Syncs `delay` after the last of a burst of edits. Each call restarts
    /// the wait.
    public func scheduleSync(after delay: Duration = SyncEngine.editDelay) {
        editTask?.cancel()
        editTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await self?.sync()
        }
    }

    /// Call when the signed-in account changes. Any pass in flight stops
    /// writing, and a new pass starts for the new account.
    public func accountChanged() {
        generation += 1
        resetRetry()
        editTask?.cancel()
        syncQueued = false
        Task { await sync() }
    }

    /// Holds sync during sign-out so nothing is written for an account that
    /// is being removed. Pair with `resume()`.
    public func pause() {
        paused = true
        generation += 1
        resetRetry()
        editTask?.cancel()
    }

    public func resume() {
        paused = false
        Task { await sync() }
    }

    // MARK: A pass

    public func sync() async {
        editTask?.cancel()
        editTask = nil
        guard !paused else { return }
        if isSyncing {
            // An edit during a pass (often the launch pass) runs right after it.
            syncQueued = true
            return
        }
        guard let userId = await currentUserId() else { return }
        retryTask?.cancel()
        retryTask = nil
        let pass = generation

        isSyncing = true
        defer { isSyncing = false }
        onEvent(.stateChanged(userId: userId, .syncing))

        do {
            guard await isOnline() else {
                onEvent(.stateChanged(userId: userId, .offline))
                scheduleRetry()
                return await finish(pass: pass, userId: userId)
            }
            guard await canWrite(userId, pass) else { return await finish(pass: pass, userId: userId) }

            try await push(userId: userId, pass: pass)
            guard await canWrite(userId, pass) else { return await finish(pass: pass, userId: userId) }

            let requeued = try await downloadItemChanges(
                store: store,
                userId: userId,
                fetchPage: { [backend] after in
                    try await backend.fetchChanges(userId: userId, after: after, limit: Self.pageSize)
                },
                isCurrentAccount: { [weak self] in await self?.canWrite(userId, pass) ?? false }
            )
            if requeued { syncQueued = true }

            let pending = try await store.pendingCount(userId: userId)
            guard await canWrite(userId, pass) else { return await finish(pass: pass, userId: userId) }
            if pending > 0 {
                onEvent(.stateChanged(userId: userId, .pending))
                scheduleRetry()
            } else {
                onEvent(.synced(userId: userId, at: Date()))
                onEvent(.stateChanged(userId: userId, .synced))
                resetRetry()
            }
        } catch {
            if await canWrite(userId, pass) {
                onEvent(.stateChanged(userId: userId, .error))
                scheduleRetry()
            }
        }
        await finish(pass: pass, userId: userId)
    }

    private func finish(pass: Int, userId: String) async {
        if !(await canWrite(userId, pass)) {
            onEvent(.stateChanged(userId: userId, .idle))
        }
        if syncQueued {
            syncQueued = false
            isSyncing = false
            await sync()
        }
    }

    private func push(userId: String, pass: Int) async throws {
        for item in try await store.pendingItems(userId: userId) {
            guard await canWrite(userId, pass) else { return }
            do {
                let response = try await backend.syncItem(SyncItemParams(item))
                guard await canWrite(userId, pass) else { return }
                if try await applyUploadResponse(store: store, userId: userId, sent: item, response: response) {
                    syncQueued = true
                }
            } catch let error as URLError {
                // Keep everything queued while the network is failing.
                // `sync_item` is idempotent, so a write that did commit is
                // safe to send again.
                throw error
            } catch is CancellationError {
                throw CancellationError()
            } catch {
                // This note stays pending; try the rest.
                continue
            }
        }
    }

    private func canWrite(_ userId: String, _ pass: Int) async -> Bool {
        guard pass == generation, !paused else { return false }
        return await currentUserId() == userId
    }

    // MARK: Retry

    private func scheduleRetry() {
        guard retryTask == nil else { return }
        let seconds = Self.retryDelays[min(failures, Self.retryDelays.count - 1)]
        failures += 1
        retryTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled else { return }
            await self?.retryFired()
        }
    }

    private func retryFired() async {
        retryTask = nil
        await sync()
    }

    private func resetRetry() {
        retryTask?.cancel()
        retryTask = nil
        failures = 0
    }
}
