using System.Text.Json.Nodes;

namespace Clue.Supabase;

public sealed class SupabaseSettingsBackend
{
    private readonly SupabaseClient client;
    public SupabaseSettingsBackend(SupabaseClient client) => this.client = client;

    public sealed record RemoteChipOrder(IReadOnlyList<string> Order, long UpdatedAt);

    public async Task<RemoteChipOrder?> FetchChipOrderAsync(string userId, CancellationToken cancellationToken = default)
    {
        var path = $"/rest/v1/user_settings?user_id=eq.{Uri.EscapeDataString(userId)}&select=home_chip_order,home_chip_order_updated_at&limit=1";
        var json = await client.GetAsync(path, cancellationToken).ConfigureAwait(false) as JsonArray;
        if (json is null || json.Count == 0) return null;
        return Read(json[0]!.AsObject());
    }

    public async Task<RemoteChipOrder> SaveChipOrderAsync(IReadOnlyList<string> order, long updatedAt, CancellationToken cancellationToken = default)
    {
        var json = await client.RpcAsync("save_home_chip_order", new JsonObject
        {
            ["p_order"] = new JsonArray(order.Select(id => (JsonNode)id).ToArray()),
            ["p_updated_at"] = updatedAt,
        }, cancellationToken).ConfigureAwait(false);
        var o = json as JsonObject ?? (json as JsonArray)?[0] as JsonObject
            ?? throw new InvalidOperationException("Unexpected save_home_chip_order response");
        return Read(o);
    }

    private static RemoteChipOrder Read(JsonObject o)
    {
        var order = (o["home_chip_order"] as JsonArray)?.Select(n => n!.GetValue<string>()).ToList() ?? [];
        var updated = o["home_chip_order_updated_at"]?.GetValue<long>() ?? 0;
        return new RemoteChipOrder(order, updated);
    }
}
