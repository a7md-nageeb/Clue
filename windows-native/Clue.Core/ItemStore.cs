namespace Clue.Core;

/// <summary>
/// Reads and writes notes. Each method runs in one transaction.
/// </summary>
public sealed class ItemStore
{
    public ClueDatabase Database { get; }

    public ItemStore(ClueDatabase database) => Database = database;

    public Task SaveAsync(Item item) => Database.WriteAsync(db => db.Upsert(item));

    public Task<Item?> ItemAsync(string id) => Database.ReadAsync(db => db.Item(id));

    public Task EditAsync(string id, string? userId, Func<Item, Item> change, long? now = null) =>
        Database.WriteAsync(db =>
        {
            var item = db.Item(id);
            if (item is null || item.UserId != userId || item.DeletedAt != null) return;
            var changed = change(item);
            var status = userId is null
                ? ItemSyncStatus.Synced
                : changed.SyncStatus != ItemSyncStatus.PendingInsert
                    ? ItemSyncStatus.PendingUpdate
                    : changed.SyncStatus;
            db.Upsert(changed with { UpdatedAt = now ?? Now(), SyncStatus = status });
        });

    public Task SetArchivedAsync(string id, string? userId, bool archived, long? now = null) =>
        EditAsync(id, userId, item => item with
        {
            ArchivedAt = archived ? now ?? Now() : null,
            ShowArchivedInMenuBar = archived ? false : item.ShowArchivedInMenuBar,
        }, now);

    public Task SetIconColorAsync(string id, string? userId, IconColor color, long? now = null) =>
        EditAsync(id, userId, item => item.WithColor(color), now);

    public Task SoftDeleteAsync(string id, long? now = null)
    {
        var at = now ?? Now();
        return Database.WriteAsync(db => db.Execute(
            "UPDATE items SET deleted_at = ?, updated_at = ?, sync_status = 'pending_delete' WHERE id = ?",
            at, at, id));
    }

    public Task DeleteGuestItemAsync(string id) => Database.WriteAsync(db =>
        db.Execute("DELETE FROM items WHERE id = ? AND user_id IS NULL", id));

    public Task RestoreDeletedAsync(Item original, string? userId, long? now = null) =>
        Database.WriteAsync(db =>
        {
            if (original.UserId != userId) return;
            var current = db.Item(original.Id);
            if (current is not null && (current.UserId != userId || current.DeletedAt is null)) return;
            db.Upsert(original with
            {
                DeletedAt = null,
                ServerRevision = current?.ServerRevision ?? original.ServerRevision,
                UpdatedAt = now ?? Now(),
                SyncStatus = userId is null ? ItemSyncStatus.Synced : ItemSyncStatus.PendingUpdate,
            });
        });

    public Task<int> ImportGuestItemsAsync(IReadOnlySet<string> ids, string userId, long? now = null) =>
        Database.WriteAsync(db =>
        {
            var at = now ?? Now();
            var moved = 0;
            foreach (var id in ids)
            {
                db.Execute(
                    "UPDATE items SET user_id = ?, updated_at = ?, sync_status = 'pending_insert' " +
                    "WHERE id = ? AND user_id IS NULL AND deleted_at IS NULL AND sync_status != 'pending_delete'",
                    userId, at, id);
                moved += db.Changes();
            }
            return moved;
        });

    public Task InsertBackupAsync(IReadOnlyList<Item> notes) =>
        Database.WriteAsync(db => { foreach (var note in notes) db.Insert(note); });

    public Task<List<Item>> PendingItemsAsync(string userId) => Database.ReadAsync(db => db.Pending(userId));
    public Task<int> PendingCountAsync(string userId) => Database.ReadAsync(db => db.PendingCount(userId));
    public Task<List<Item>> UploadableItemsAsync(string userId) => Database.ReadAsync(db => db.UploadableItems(userId));
    public Task<int> UploadableCountAsync(string userId) => Database.ReadAsync(db => db.UploadableCount(userId));

    public Task<HashSet<string>> FileIdsAsync() => Database.ReadAsync(db =>
        db.Query("SELECT json_extract(file, '$.id') AS id FROM items WHERE file IS NOT NULL", r => r.StringOrNull("id"))
            .Where(id => id is not null).Select(id => id!).ToHashSet());

    public Task<int> FileCountAsync(string? userId) => Database.ReadAsync(db => db.FileCount(userId));

    internal Task<List<FileJob>> FileJobsAsync(string userId) => Database.ReadAsync(db =>
    {
        var states = db.Query("SELECT file_id, state FROM file_uploads", r => (r.String("file_id"), r.String("state")))
            .ToDictionary(x => x.Item1, x => x.Item2);
        return db.Query(
                "SELECT * FROM items WHERE user_id = ? AND file IS NOT NULL AND deleted_at IS NULL ORDER BY updated_at DESC",
                r => r.ToItem(), userId)
            .Select(i => i.File).Where(f => f is not null).Select(f => f!)
            .DistinctBy(f => f.Id)
            .Select(f => new FileJob(f, states.GetValueOrDefault(f.Id) == "uploaded", states.GetValueOrDefault(f.Id) == "missing"))
            .ToList();
    });

    internal Task SetFileStateAsync(string id, string state) => Database.WriteAsync(db => db.SetFileState(id, state));

    internal Task ReplaceFileAsync(string id, ClueFile file, string userId) => Database.WriteAsync(db =>
    {
        db.Execute(
            "UPDATE items SET file = ? WHERE user_id = ? AND sync_status != 'synced' AND deleted_at IS NULL " +
            "AND json_extract(file, '$.id') = ?",
            file.ToJson().ToJsonString(), userId, id);
        db.Execute("DELETE FROM file_uploads WHERE file_id = ?", id);
    });

    public Task<bool> RemoveLocalAccountDataAsync(string userId, int approvedPending) => Database.WriteAsync(db =>
    {
        if (db.PendingCount(userId) > approvedPending) return false;
        db.Execute("DELETE FROM items WHERE user_id = ?", userId);
        db.Execute("DELETE FROM item_sync_checkpoints WHERE user_id = ?", userId);
        return true;
    });

    public Task<long> SyncCursorAsync(string userId) => Database.ReadAsync(db => db.Cursor(userId));

    public Task<bool> RequeueColorsOnceAsync(string userId) => Database.WriteAsync(db =>
    {
        var key = $"icon_colors_uploaded.{userId}";
        if (db.QueryOne("SELECT value FROM app_meta WHERE key = ?", r => r.String("value"), key) is not null)
            return false;
        db.Execute("INSERT INTO app_meta (key, value) VALUES (?, '1')", key);
        db.Execute(
            "UPDATE items SET sync_status = 'pending_update' " +
            "WHERE user_id = ? AND sync_status = 'synced' AND deleted_at IS NULL AND icon_color IS NOT NULL",
            userId);
        return db.Changes() > 0;
    });

    public Task SetCursorAsync(long cursor, string userId) => Database.WriteAsync(db => db.SetCursor(cursor, userId));

    public Task ApplySyncPageAsync(
        string userId,
        long cursor,
        IReadOnlyList<Item> remoteItems,
        IReadOnlySet<string>? keepingLocalColor = null,
        IReadOnlySet<string>? keepingLocalFile = null) => Database.WriteAsync(db =>
    {
        if (cursor <= db.Cursor(userId)) return;
        keepingLocalColor ??= new HashSet<string>();
        keepingLocalFile ??= new HashSet<string>();
        foreach (var remote in remoteItems)
        {
            if (remote.File is { } file) db.SetFileState(file.Id, "uploaded");
            var local = db.Item(remote.Id);
            if (local is not null)
            {
                var isNewer = local.ServerRevision is { } rev ? (remote.ServerRevision ?? 0) > rev : true;
                var gainsFile = local.ServerRevision == remote.ServerRevision && local.File is null && remote.File is not null;
                if (local.UserId == userId && local.SyncStatus == ItemSyncStatus.Synced && (isNewer || gainsFile))
                {
                    db.Upsert(remote with
                    {
                        IconColor = keepingLocalColor.Contains(remote.Id) ? local.IconColor : remote.IconColor,
                        File = keepingLocalFile.Contains(remote.Id) ? local.File : remote.File,
                    });
                }
            }
            else if (remote.DeletedAt is null)
            {
                db.Upsert(remote);
            }
        }
        db.SetCursor(cursor, userId);
    });

    public Task<bool> ApplySyncResultAsync(string id, Item? expected, Item? replacement, Item? conflictCopy) =>
        Database.WriteAsync(db =>
        {
            if (db.Item(id) != expected) return false;
            if (replacement?.File is { } file) db.SetFileState(file.Id, "uploaded");
            if (replacement is not null) db.Upsert(replacement); else db.DeleteItem(id);
            if (conflictCopy is not null) db.Insert(conflictCopy);
            return true;
        });

    public Task<bool> AcknowledgeUploadAsync(Item sent, Item remote, long? remoteCursor = null, long? othersCursor = null) =>
        Database.WriteAsync(db =>
        {
            var current = db.Item(sent.Id);
            if (current is null) return false;
            if (current.UserId != sent.UserId || current.ServerRevision != sent.ServerRevision) return false;
            if (remote.File is { } file) db.SetFileState(file.Id, "uploaded");
            if (current == sent) db.Upsert(remote);
            else db.Upsert(current with { ServerRevision = remote.ServerRevision });
            var userId = sent.UserId;
            if (userId is null || remoteCursor is null || othersCursor is null) return false;
            var checkpoint = db.Cursor(userId);
            if (checkpoint < othersCursor) return false;
            if (remoteCursor > checkpoint) db.SetCursor(remoteCursor.Value, userId);
            return true;
        });

    private static long Now() => DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
}
