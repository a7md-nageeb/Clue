namespace Clue.Core;

public sealed record ItemChange(
    long Cursor,
    Item Item,
    bool KeepsLocalColor = false,
    bool KeepsLocalFile = false);

public static class SyncRules
{
    public static Item MakeConflictCopy(Item of, long? now = null, string? id = null)
    {
        var label = of.DeletedAt is null ? "Conflict copy" : "Delete conflict";
        var title = of.Title.Trim();
        return of with
        {
            Id = id ?? Item.NewId(),
            Title = title.Length == 0 ? label : $"{label} — {title}",
            CreatedAt = now ?? DateTimeOffset.UtcNow.ToUnixTimeMilliseconds(),
            ShowInMenuBar = false,
            ShowArchivedInMenuBar = false,
            DeletedAt = null,
            ArchivedAt = null,
            ServerRevision = null,
            SyncStatus = ItemSyncStatus.PendingInsert,
        };
    }

    public static async Task<bool> DownloadItemChangesAsync(
        ItemStore store,
        string userId,
        Func<long, Task<IReadOnlyList<ItemChange>>> fetchPage,
        Func<Task<bool>> isCurrentAccount,
        int pageSize = 1)
    {
        var cursor = await store.SyncCursorAsync(userId).ConfigureAwait(false);
        var requeued = false;
        while (await isCurrentAccount().ConfigureAwait(false))
        {
            var page = await fetchPage(cursor).ConfigureAwait(false);
            if (page.Count == 0 || !await isCurrentAccount().ConfigureAwait(false)) return requeued;

            var next = cursor;
            foreach (var change in page)
            {
                if (change.Cursor <= next || change.Item.UserId != userId || change.Item.ServerRevision is null)
                    throw new SyncFormatException("Unexpected sync page");
                next = change.Cursor;
            }
            await store.ApplySyncPageAsync(
                userId, next, page.Select(c => c.Item).ToList(),
                page.Where(c => c.KeepsLocalColor).Select(c => c.Item.Id).ToHashSet(),
                page.Where(c => c.KeepsLocalFile).Select(c => c.Item.Id).ToHashSet()).ConfigureAwait(false);
            cursor = next;
            if (page.Any(c => !c.KeepsLocalColor) && await store.RequeueColorsOnceAsync(userId).ConfigureAwait(false))
                requeued = true;
            if (page.Count < pageSize) return requeued;
        }
        return requeued;
    }

    public static async Task<UploadResult> ApplyUploadResponseAsync(
        ItemStore store,
        string userId,
        Item sent,
        UploadResponse response,
        long? now = null)
    {
        var remote = response.Item?.Item(sent);
        if (remote is not null && (remote.Id != sent.Id || remote.UserId != userId))
            throw new SyncFormatException("Sync returned an unexpected note");
        if (response.Outcome == "saved" && remote is not null)
        {
            var upToDate = await store.AcknowledgeUploadAsync(sent, remote, response.Item?.SyncCursor, response.OthersCursor)
                .ConfigureAwait(false);
            var requeued = response.Item?.HasIconColor == true && await store.RequeueColorsOnceAsync(userId).ConfigureAwait(false);
            return new UploadResult(requeued, upToDate);
        }
        if (response.Outcome == "file_missing")
        {
            if (sent.File is { } file) await store.SetFileStateAsync(file.Id, "missing").ConfigureAwait(false);
            return new UploadResult();
        }
        if ((response.Outcome == "conflict" && remote is not null) || response.Outcome == "missing")
        {
            var needsCopy = !(sent.IsDeletion && (remote is null || remote.DeletedAt != null));
            var applied = await store.ApplySyncResultAsync(
                sent.Id, sent, remote, needsCopy ? MakeConflictCopy(sent, now) : null).ConfigureAwait(false);
            return new UploadResult(needsCopy && applied);
        }
        throw new SyncFormatException("Unexpected item sync response");
    }
}

public sealed record UploadResult(bool NeedsAnotherPass = false, bool IsUpToDate = false);
