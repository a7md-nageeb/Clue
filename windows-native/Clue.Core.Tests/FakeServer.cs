using System.Text.Json.Nodes;
using Clue.Core;

namespace Clue.Core.Tests;

internal sealed class FakeServer : ISyncBackend
{
    public sealed record Row(Item Item, long Revision, long Cursor);

    private readonly Dictionary<string, Row> rows = [];
    private long nextCursor;
    public bool FailNetwork { get; set; }
    public int Calls { get; private set; }
    public int Fetches { get; private set; }

    public Row? GetRow(string id)
    {
        lock (rows) return rows.GetValueOrDefault(id);
    }

    public Task<UploadResponse> SyncItemAsync(SyncItemParams parameters, CancellationToken cancellationToken = default)
    {
        lock (rows)
        {
            Calls++;
            if (FailNetwork) throw new IOException("offline");
            var proposed = parameters.Item;
            if (proposed.IsDeletion)
            {
                var at = proposed.DeletedAt ?? proposed.UpdatedAt;
                proposed = new Item
                {
                    Id = proposed.Id, UserId = proposed.UserId, Title = "", Content = "",
                    ShowInMenuBar = false, CreatedAt = at, UpdatedAt = at, DeletedAt = at,
                    SyncStatus = ItemSyncStatus.Synced,
                };
            }
            if (parameters.ExpectedRevision is null && !rows.ContainsKey(proposed.Id))
                return Task.FromResult(Save(proposed, 1));
            if (!rows.TryGetValue(proposed.Id, out var saved) || saved.Item.UserId != proposed.UserId)
                return Task.FromResult(new UploadResponse("missing", null));
            if (SameContent(saved.Item, proposed))
                return Task.FromResult(new UploadResponse("saved", Remote(saved), OthersCursor(saved.Item)));
            if (saved.Revision != parameters.ExpectedRevision)
                return Task.FromResult(new UploadResponse("conflict", Remote(saved)));
            return Task.FromResult(Save(proposed, saved.Revision + 1));
        }
    }

    public Task<IReadOnlyList<ItemChange>> FetchChangesAsync(string userId, long after, int limit, CancellationToken cancellationToken = default)
    {
        lock (rows)
        {
            Fetches++;
            if (FailNetwork) throw new IOException("offline");
            IReadOnlyList<ItemChange> page = rows.Values
                .Where(r => r.Item.UserId == userId && r.Cursor > after)
                .OrderBy(r => r.Cursor).Take(limit)
                .Select(r => new ItemChange(r.Cursor, Remote(r).AsItem))
                .ToList();
            return Task.FromResult(page);
        }
    }

    private UploadResponse Save(Item item, long revision)
    {
        nextCursor++;
        var row = new Row(item, revision, nextCursor);
        rows[item.Id] = row;
        return new UploadResponse("saved", Remote(row), OthersCursor(item));
    }

    private long OthersCursor(Item item) =>
        rows.Values.Where(r => r.Item.UserId == item.UserId && r.Item.Id != item.Id).Select(r => r.Cursor).DefaultIfEmpty(0).Max();

    private static bool SameContent(Item a, Item b) =>
        a with { ServerRevision = null, SyncStatus = ItemSyncStatus.Synced } ==
        b with { ServerRevision = null, SyncStatus = ItemSyncStatus.Synced };

    private static RemoteItem Remote(Row row)
    {
        var i = row.Item;
        var json = new JsonObject
        {
            ["id"] = i.Id, ["user_id"] = i.UserId, ["title"] = i.Title, ["content"] = i.Content,
            ["icon"] = i.Icon, ["is_pinned"] = i.IsPinned, ["show_in_menu_bar"] = i.ShowInMenuBar,
            ["show_archived_in_menu_bar"] = i.ShowArchivedInMenuBar,
            ["created_at"] = Timestamp.Format(i.CreatedAt), ["updated_at"] = Timestamp.Format(i.UpdatedAt),
            ["deleted_at"] = i.DeletedAt is { } d ? Timestamp.Format(d) : null,
            ["archived_at"] = i.ArchivedAt is { } a ? Timestamp.Format(a) : null,
            ["file"] = i.File?.ToJson(),
            ["revision"] = row.Revision, ["sync_cursor"] = row.Cursor,
        };
        return RemoteItem.FromJson(json);
    }
}
