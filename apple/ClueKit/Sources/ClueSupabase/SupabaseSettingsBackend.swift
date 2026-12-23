import ClueKit
import Foundation
import Supabase

/// The account's synced settings (`user_settings`): for now the home chip
/// order. Writes go through `save_home_chip_order`, which keeps the newest.
public struct SupabaseSettingsBackend: Sendable {
    public let client: SupabaseClient

    public init(client: SupabaseClient) {
        self.client = client
    }

    public struct RemoteChipOrder: Decodable, Sendable {
        public var order: [String]
        public var updatedAt: Int64

        enum CodingKeys: String, CodingKey {
            case order = "home_chip_order"
            case updatedAt = "home_chip_order_updated_at"
        }
    }

    private struct SaveParams: Encodable {
        let p_order: [String]
        let p_updated_at: Int64
    }

    /// Nil when the account has never saved an order.
    public func fetchChipOrder(userId: String) async throws -> RemoteChipOrder? {
        let rows: [RemoteChipOrder] = try await client
            .from("user_settings")
            .select("home_chip_order, home_chip_order_updated_at")
            .eq("user_id", value: userId)
            .limit(1)
            .execute()
            .value
        return rows.first
    }

    /// Saves `order` unless the server has a newer one; returns what it holds.
    public func saveChipOrder(_ order: [String], updatedAt: Int64) async throws -> RemoteChipOrder {
        try await client
            .rpc("save_home_chip_order", params: SaveParams(p_order: order, p_updated_at: updatedAt))
            .execute()
            .value
    }
}
