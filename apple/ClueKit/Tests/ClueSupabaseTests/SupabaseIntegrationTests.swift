// Runs the Swift sync code against a real Supabase with this repo's
// migrations. Meant for a local stack:
//
//   supabase start                     # from the repository root
//   supabase status -o env             # API_URL and the publishable/anon key
//   CLUE_SUPABASE_URL=http://127.0.0.1:54321 CLUE_SUPABASE_KEY=<key> \
//     swift test --filter SupabaseIntegration
//
// Each test signs up a throwaway email user, so don't point it at production.
import ClueKit
import ClueSupabase
import Foundation
import Supabase
import Testing

enum LocalSupabase {
    static let env = ProcessInfo.processInfo.environment
    static let url = env["CLUE_SUPABASE_URL"].flatMap(URL.init(string:))
    static let key = env["CLUE_SUPABASE_KEY"]
    static var configured: Bool { url != nil && key != nil }

    /// A client that keeps its session in memory, not the Keychain.
    static func client() -> SupabaseClient {
        SupabaseClient(
            supabaseURL: url!,
            supabaseKey: key!,
            options: SupabaseClientOptions(auth: .init(storage: MemoryStorage()))
        )
    }

    /// A signed-in client for a new throwaway account.
    static func newAccount() async throws -> (SupabaseClient, ClueAuth) {
        let client = client()
        let email = "clue-test-\(UUID().uuidString.lowercased())@example.com"
        try await client.auth.signUp(email: email, password: UUID().uuidString)
        let auth = ClueAuth(client: client)
        #expect(auth.currentUserId != nil, "Sign-up should return a session; are email confirmations off?")
        return (client, auth)
    }
}

final class MemoryStorage: AuthLocalStorage, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Data] = [:]
    func store(key: String, value: Data) throws { lock.withLock { values[key] = value } }
    func retrieve(key: String) throws -> Data? { lock.withLock { values[key] } }
    func remove(key: String) throws { _ = lock.withLock { values.removeValue(forKey: key) } }
}

/// One simulated device: its own database and sync engine, signed in to
/// the shared account.
struct Device {
    let store = ItemStore(try! ClueDatabase.inMemory())
    let engine: SyncEngine

    init(client: SupabaseClient, auth: ClueAuth) {
        engine = SyncEngine(
            store: store,
            backend: SupabaseSyncBackend(client: client),
            currentUserId: { auth.currentUserId }
        )
    }

    func visibleNotes(_ userId: String) async throws -> [Item] {
        try await store.writer.read { db in try Item.notePage(userId: userId, limit: 100).fetchAll(db) }
    }
}

@Suite("Supabase integration", .enabled(if: LocalSupabase.configured, "Set CLUE_SUPABASE_URL and CLUE_SUPABASE_KEY"), .serialized)
struct SupabaseIntegrationTests {
    @Test func noteSyncsBetweenDevices() async throws {
        let (client, auth) = try await LocalSupabase.newAccount()
        let userId = try #require(auth.currentUserId)
        let phone = Device(client: client, auth: auth)
        let mac = Device(client: client, auth: auth)

        let now = Date()
        try await phone.store.save(Item(
            userId: userId, title: "Milk", content: "2L ü", icon: "cart",
            createdAt: now, updatedAt: now, syncStatus: .pendingInsert
        ))
        await phone.engine.sync()
        #expect(try await phone.store.pendingCount(userId: userId) == 0)

        await mac.engine.sync()
        let notes = try await mac.visibleNotes(userId)
        #expect(notes.map(\.title) == ["Milk"])
        #expect(notes.first?.content == "2L ü")
        #expect(notes.first?.icon == "cart")
        #expect(notes.first?.serverRevision == 1)
        #expect(try await mac.store.syncCursor(userId: userId) > 0)
    }

    @Test func simultaneousEditsKeepBothVersions() async throws {
        let (client, auth) = try await LocalSupabase.newAccount()
        let userId = try #require(auth.currentUserId)
        let phone = Device(client: client, auth: auth)
        let mac = Device(client: client, auth: auth)

        let now = Date()
        let note = Item(userId: userId, title: "Plan", content: "v1",
                        createdAt: now, updatedAt: now, syncStatus: .pendingInsert)
        try await phone.store.save(note)
        await phone.engine.sync()
        await mac.engine.sync()

        for (device, text) in [(phone, "from phone"), (mac, "from mac")] {
            var edit = try #require(try await device.store.item(id: note.id))
            edit.content = text
            edit.updatedAt = Date()
            edit.syncStatus = .pendingUpdate
            try await device.store.save(edit)
        }
        await mac.engine.sync()
        await phone.engine.sync()   // loses the race: keeps a conflict copy
        await mac.engine.sync()

        for device in [phone, mac] {
            let notes = try await device.visibleNotes(userId)
            #expect(Set(notes.map(\.content)) == ["from mac", "from phone"])
            #expect(notes.contains { $0.title == "Conflict copy — Plan" })
            #expect(try await device.store.pendingCount(userId: userId) == 0)
        }
    }

    @Test func deleteLeavesATombstone() async throws {
        let (client, auth) = try await LocalSupabase.newAccount()
        let userId = try #require(auth.currentUserId)
        let phone = Device(client: client, auth: auth)
        let mac = Device(client: client, auth: auth)

        let now = Date()
        let note = Item(userId: userId, title: "Secret", content: "private",
                        createdAt: now, updatedAt: now, syncStatus: .pendingInsert)
        try await phone.store.save(note)
        await phone.engine.sync()
        await mac.engine.sync()

        try await phone.store.softDelete(id: note.id)
        await phone.engine.sync()
        #expect(try await phone.store.pendingCount(userId: userId) == 0)
        await mac.engine.sync()
        #expect(try await mac.visibleNotes(userId).isEmpty)

        // The server keeps only metadata for deleted notes.
        let rows: [RemoteItem] = try await client.from("items").select().eq("id", value: note.id).execute().value
        let row = try #require(rows.first)
        #expect(row.deletedAt != nil)
        #expect(row.title.isEmpty && row.content.isEmpty)
    }

    @Test func accountsCannotSeeEachOther() async throws {
        let (clientA, authA) = try await LocalSupabase.newAccount()
        let (clientB, authB) = try await LocalSupabase.newAccount()
        let userA = try #require(authA.currentUserId)
        let userB = try #require(authB.currentUserId)

        let a = Device(client: clientA, auth: authA)
        let now = Date()
        try await a.store.save(Item(userId: userA, title: "Mine", content: "",
                                    createdAt: now, updatedAt: now, syncStatus: .pendingInsert))
        await a.engine.sync()

        // B can't read A's rows even when asking for them by owner.
        let leaked = try await SupabaseSyncBackend(client: clientB).fetchChanges(userId: userA, after: 0, limit: 10)
        #expect(leaked.isEmpty)

        // And can't write a note owned by A.
        var forged = Item(userId: userA, title: "Forged", content: "",
                          createdAt: now, updatedAt: now, syncStatus: .pendingInsert)
        forged.id = UUID().uuidString.lowercased()
        await #expect(throws: (any Error).self) {
            _ = try await SupabaseSyncBackend(client: clientB).syncItem(SyncItemParams(forged))
        }
        #expect(userA != userB)
    }

    @Test func legacySessionCarriesOver() async throws {
        let (client, auth) = try await LocalSupabase.newAccount()
        let refreshToken = try #require(client.auth.currentSession?.refreshToken)
        let userId = auth.currentUserId

        // A fresh install with nothing but the Flutter app's refresh token.
        let fresh = ClueAuth(client: LocalSupabase.client())
        #expect(fresh.currentUserId == nil)
        try await fresh.restoreLegacySession(refreshToken: refreshToken)
        #expect(fresh.currentUserId == userId)
    }
}
