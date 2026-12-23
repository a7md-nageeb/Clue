using System.Text.Json.Nodes;
using Clue.Core;

namespace Clue.Supabase;

public sealed class SupabaseSyncBackend : ISyncBackend
{
    private readonly SupabaseClient client;
    public SupabaseSyncBackend(SupabaseClient client) => this.client = client;

    public async Task<UploadResponse> SyncItemAsync(SyncItemParams parameters, CancellationToken cancellationToken = default)
    {
        var json = await client.RpcAsync("sync_item", parameters.ToJson(), cancellationToken).ConfigureAwait(false)
            ?? throw new SyncFormatException("Empty sync_item response");
        return UploadResponse.FromJson(json);
    }

    public async Task<IReadOnlyList<ItemChange>> FetchChangesAsync(string userId, long after, int limit, CancellationToken cancellationToken = default)
    {
        var path = $"/rest/v1/items?user_id=eq.{Uri.EscapeDataString(userId)}&sync_cursor=gt.{after}&order=sync_cursor.asc&limit={limit}";
        var json = await client.GetAsync(path, cancellationToken).ConfigureAwait(false) as JsonArray
            ?? throw new SyncFormatException("Expected an items array");
        return json.Select(node =>
        {
            var row = RemoteItem.FromJson(node!);
            return new ItemChange(
                row.SyncCursor ?? throw new SyncFormatException("Row without sync_cursor"),
                row.AsItem,
                KeepsLocalColor: !row.HasIconColor,
                KeepsLocalFile: !row.HasFile);
        }).ToList();
    }
}
