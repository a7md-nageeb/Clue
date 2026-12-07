import ClueKit
import Foundation
import Supabase

/// Talks to the Clue Supabase project: `sync_item` for writes, the `items`
/// table for the change feed.
public struct SupabaseSyncBackend: SyncBackend {
    public let client: SupabaseClient

    public init(client: SupabaseClient) {
        self.client = client
    }

    public func syncItem(_ params: SyncItemParams) async throws -> UploadResponse {
        try await client.rpc("sync_item", params: params).execute().value
    }

    public func fetchChanges(userId: String, after cursor: Int64, limit: Int) async throws -> [ItemChange] {
        let rows: [RemoteItem] = try await client
            .from("items")
            .select()
            .eq("user_id", value: userId)
            .gt("sync_cursor", value: Int(cursor))
            .order("sync_cursor", ascending: true)
            .limit(limit)
            .execute()
            .value
        return try rows.map { row in
            guard let cursor = row.syncCursor else { throw SyncError.format("Row without sync_cursor") }
            return ItemChange(cursor: cursor, item: row.item, keepsLocalColor: !row.hasIconColor)
        }
    }
}
