using System.Text.Json.Nodes;

namespace Clue.Core;

public sealed record RemoteItem(
    string Id,
    string UserId,
    string Title,
    string Content,
    string? Icon,
    string? IconColor,
    bool IsPinned,
    bool ShowInMenuBar,
    bool ShowArchivedInMenuBar,
    long CreatedAt,
    long UpdatedAt,
    long? DeletedAt,
    long? ArchivedAt,
    long Revision,
    long? SyncCursor,
    bool HasIconColor = true,
    ClueFile? File = null,
    bool HasFile = true)
{
    public Item Item(Item? local)
    {
        if (local is null) return AsItem;
        return AsItem with
        {
            IconColor = HasIconColor ? IconColor : local.IconColor,
            File = HasFile || DeletedAt != null ? File : local.File,
        };
    }

    public Item AsItem => new()
    {
        Id = Id,
        UserId = UserId,
        Title = Title,
        Content = Content,
        Icon = Icon,
        IconColor = IconColor,
        IsPinned = IsPinned,
        ShowInMenuBar = ShowInMenuBar,
        ShowArchivedInMenuBar = ShowArchivedInMenuBar,
        CreatedAt = CreatedAt,
        UpdatedAt = UpdatedAt,
        DeletedAt = DeletedAt,
        ArchivedAt = ArchivedAt,
        ServerRevision = Revision,
        SyncStatus = ItemSyncStatus.Synced,
        File = File,
    };

    public static RemoteItem FromJson(JsonNode json)
    {
        var o = JsonUtil.Object(json);
        return new RemoteItem(
            o.String("id"),
            o.String("user_id"),
            o.String("title"),
            o.String("content"),
            o.OptionalString("icon"),
            o.OptionalString("icon_color"),
            o.Bool("is_pinned"),
            o.Bool("show_in_menu_bar"),
            o.Bool("show_archived_in_menu_bar"),
            Timestamp.Parse(o.String("created_at")),
            Timestamp.Parse(o.String("updated_at")),
            o.OptionalString("deleted_at") is { } deleted ? Timestamp.Parse(deleted) : null,
            o.OptionalString("archived_at") is { } archived ? Timestamp.Parse(archived) : null,
            o.Long("revision"),
            o.OptionalLong("sync_cursor"),
            HasIconColor: o.ContainsKey("icon_color"),
            File: o.TryGetPropertyValue("file", out var fileNode) && fileNode is not null ? ClueFile.FromJson(fileNode) : null,
            HasFile: o.ContainsKey("file"));
    }
}

public sealed record UploadResponse(string Outcome, RemoteItem? Item, long? OthersCursor = null)
{
    public static UploadResponse FromJson(JsonNode json)
    {
        var o = JsonUtil.Object(json);
        RemoteItem? item = null;
        if (o.TryGetPropertyValue("item", out var node) && node is not null)
            item = RemoteItem.FromJson(node);
        return new UploadResponse(o.String("outcome"), item, o.OptionalLong("others_cursor"));
    }
}

public sealed class SyncItemParams
{
    public Item Item { get; }
    public long? ExpectedRevision => Item.ServerRevision;

    public SyncItemParams(Item item) => Item = item;

    public JsonObject ToJson() => new()
    {
        ["p_item"] = Payload(Item),
        ["p_expected_revision"] = ExpectedRevision,
    };

    private static JsonObject Payload(Item item)
    {
        var payload = new JsonObject
        {
            ["id"] = item.Id,
            ["user_id"] = item.UserId,
        };
        if (item.IsDeletion)
        {
            payload["deleted_at"] = Timestamp.Format(item.DeletedAt ?? item.UpdatedAt);
            return payload;
        }
        payload["title"] = item.Title;
        payload["content"] = item.Content;
        payload["icon"] = item.Icon;
        payload["icon_color"] = item.Color.Stored();
        payload["is_pinned"] = item.IsPinned;
        payload["show_in_menu_bar"] = item.ShowInMenuBar;
        payload["show_archived_in_menu_bar"] = item.ShowArchivedInMenuBar;
        payload["created_at"] = Timestamp.Format(item.CreatedAt);
        payload["updated_at"] = Timestamp.Format(item.UpdatedAt);
        if (item.File is { } file) payload["file"] = file.ToJson();
        payload["deleted_at"] = null;
        payload["archived_at"] = item.ArchivedAt is { } archived ? Timestamp.Format(archived) : null;
        return payload;
    }
}
