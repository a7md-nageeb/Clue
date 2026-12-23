namespace Clue.Core;

public sealed record CategoryCount(
    string Category,
    int Count,
    IconColor Color = IconColor.Grey,
    IReadOnlyDictionary<IconColor, int>? ColorCounts = null)
{
    public int CountFor(IconColor? color) =>
        color is null ? Count : ColorCounts?.GetValueOrDefault(color.Value) ?? 0;
}

public enum NoteSort
{
    Newest,
    Oldest,
    LastEdited,
    Alphabetical,
}

public static class NoteSorts
{
    public static string Key(this NoteSort sort) => sort switch
    {
        NoteSort.Oldest => "oldest",
        NoteSort.LastEdited => "lastEdited",
        NoteSort.Alphabetical => "alphabetical",
        _ => "newest",
    };

    public static string Title(this NoteSort sort) => sort switch
    {
        NoteSort.Oldest => "Oldest first",
        NoteSort.LastEdited => "Last edited",
        NoteSort.Alphabetical => "A–Z",
        _ => "Newest first",
    };

    internal static string OrderSql(this NoteSort sort) => sort switch
    {
        NoteSort.Oldest => "created_at ASC",
        NoteSort.LastEdited => "updated_at DESC, created_at DESC",
        NoteSort.Alphabetical =>
            "CASE WHEN trim(search_title) <> '' THEN search_title ELSE search_content END COLLATE NOCASE ASC, created_at DESC",
        _ => "created_at DESC",
    };

    public static NoteSort FromKey(string? key) => key switch
    {
        "oldest" => NoteSort.Oldest,
        "lastEdited" => NoteSort.LastEdited,
        "alphabetical" => NoteSort.Alphabetical,
        _ => NoteSort.Newest,
    };
}

/// <summary>Reading and writing `items` rows, and the lists the app shows.</summary>
public static class ItemQueries
{
    private const string Columns =
        "id, user_id, title, content, search_title, search_content, icon, is_pinned, " +
        "show_in_menu_bar, show_archived_in_menu_bar, created_at, updated_at, deleted_at, archived_at, " +
        "server_revision, sync_status, icon_color, file";

    private const string Placeholders = "?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?";

    public static Item ToItem(this Row row)
    {
        var raw = row.String("sync_status");
        return new Item
        {
            Id = row.String("id"),
            UserId = row.StringOrNull("user_id"),
            Title = row.String("title"),
            Content = row.String("content"),
            Icon = row.StringOrNull("icon"),
            IconColor = row.StringOrNull("icon_color"),
            IsPinned = row.Bool("is_pinned"),
            ShowInMenuBar = row.Bool("show_in_menu_bar"),
            ShowArchivedInMenuBar = row.Bool("show_archived_in_menu_bar"),
            CreatedAt = row.Long("created_at"),
            UpdatedAt = row.Long("updated_at"),
            DeletedAt = row.LongOrNull("deleted_at"),
            ArchivedAt = row.LongOrNull("archived_at"),
            ServerRevision = row.LongOrNull("server_revision"),
            SyncStatus = ItemSyncStatuses.FromRaw(raw) ?? throw new InvalidOperationException($"Unknown sync_status {raw}"),
            File = row.StringOrNull("file") is { } text ? ClueFile.FromText(text) : null,
        };
    }

    private static object?[] Values(Item item) =>
    [
        item.Id, item.UserId, item.Title, item.Content, item.Title.ToLowerInvariant(), item.Content.ToLowerInvariant(),
        item.Icon, item.IsPinned, item.ShowInMenuBar, item.ShowArchivedInMenuBar, item.CreatedAt, item.UpdatedAt,
        item.DeletedAt, item.ArchivedAt, item.ServerRevision, item.SyncStatus.Raw(), item.IconColor,
        item.File?.ToJson().ToJsonString(),
    ];

    public static void Upsert(this Db db, Item item)
    {
        var updates = string.Join(", ", Columns.Split(", ").Skip(1).Select(c => $"{c} = excluded.{c}"));
        db.Execute($"INSERT INTO items ({Columns}) VALUES ({Placeholders}) ON CONFLICT (id) DO UPDATE SET {updates}", Values(item));
    }

    public static void Insert(this Db db, Item item) =>
        db.Execute($"INSERT INTO items ({Columns}) VALUES ({Placeholders})", Values(item));

    public static void InsertOrIgnore(this Db db, Item item) =>
        db.Execute($"INSERT OR IGNORE INTO items ({Columns}) VALUES ({Placeholders})", Values(item));

    public static Item? Item(this Db db, string id) =>
        db.QueryOne("SELECT * FROM items WHERE id = ?", r => r.ToItem(), id);

    public static List<Item> AllItems(this Db db) =>
        db.Query("SELECT * FROM items", r => r.ToItem());

    public static void DeleteItem(this Db db, string id) =>
        db.Execute("DELETE FROM items WHERE id = ?", id);

    public static List<Item> NotePage(
        this Db db,
        string? userId,
        int limit,
        string search = "",
        string? category = null,
        IconColor? color = null,
        NoteSort sort = NoteSort.Newest)
    {
        var term = search.Trim().ToLowerInvariant();
        var categoryNames = category is null ? [] : IconRenames.Names(category);
        var filters = new List<string> { "user_id IS ?", "deleted_at IS NULL AND archived_at IS NULL" };
        if (term.Length > 0) filters.Add("(instr(search_title, ?) > 0 OR instr(search_content, ?) > 0)");
        if (category is not null) filters.Add($"coalesce(icon, 'note') IN ({string.Join(", ", categoryNames.Select(_ => "?"))})");
        if (color is not null) filters.Add(color.Value.SqlFilter());
        var args = new List<object?> { userId };
        if (term.Length > 0) { args.Add(term); args.Add(term); }
        args.AddRange(categoryNames);
        args.Add(limit);
        return db.Query(
            $"SELECT * FROM items WHERE {string.Join(" AND ", filters)} ORDER BY is_pinned DESC, {sort.OrderSql()}, id ASC LIMIT ?",
            r => r.ToItem(),
            [.. args]);
    }

    public static List<Item> Archived(this Db db, string? userId) => db.Query(
        "SELECT * FROM items WHERE user_id IS ? AND deleted_at IS NULL AND archived_at IS NOT NULL ORDER BY archived_at DESC",
        r => r.ToItem(), userId);

    public static List<Item> MenuBar(this Db db, string? userId) => db.Query(
        "SELECT * FROM items WHERE user_id IS ? AND deleted_at IS NULL AND " +
        "((archived_at IS NULL AND show_in_menu_bar = 1) OR (archived_at IS NOT NULL AND show_archived_in_menu_bar = 1)) " +
        "ORDER BY is_pinned DESC, created_at DESC",
        r => r.ToItem(), userId);

    public static List<Item> GuestNotes(this Db db) => db.Query(
        "SELECT * FROM items WHERE user_id IS NULL AND deleted_at IS NULL AND sync_status != 'pending_delete' ORDER BY created_at DESC",
        r => r.ToItem());

    public static List<Item> Backup(this Db db, string? userId) => db.Query(
        "SELECT * FROM items WHERE user_id IS ? AND deleted_at IS NULL AND sync_status != 'pending_delete'",
        r => r.ToItem(), userId);

    public static List<Item> Pending(this Db db, string userId) =>
        db.Query("SELECT * FROM items WHERE user_id = ? AND sync_status != 'synced'", r => r.ToItem(), userId);

    public static int PendingCount(this Db db, string userId) =>
        db.QueryOneValue("SELECT count(*) AS n FROM items WHERE user_id = ? AND sync_status != 'synced'", r => (int)r.Long("n"), userId) ?? 0;

    private const string Uploadable =
        "user_id = ? AND sync_status != 'synced' AND " +
        "(file IS NULL OR deleted_at IS NOT NULL OR sync_status = 'pending_delete' " +
        "OR json_extract(file, '$.id') IN (SELECT file_id FROM file_uploads WHERE state = 'uploaded'))";

    public static List<Item> UploadableItems(this Db db, string userId) =>
        db.Query($"SELECT * FROM items WHERE {Uploadable}", r => r.ToItem(), userId);

    public static int UploadableCount(this Db db, string userId) =>
        db.QueryOneValue($"SELECT count(*) AS n FROM items WHERE {Uploadable}", r => (int)r.Long("n"), userId) ?? 0;

    public static int FileCount(this Db db, string? userId) =>
        db.QueryOneValue(
            "SELECT count(*) AS n FROM items WHERE user_id IS ? AND file IS NOT NULL AND deleted_at IS NULL",
            r => (int)r.Long("n"), userId) ?? 0;

    internal static void SetFileState(this Db db, string id, string state) => db.Execute(
        "INSERT INTO file_uploads (file_id, state) VALUES (?, ?) ON CONFLICT (file_id) DO UPDATE SET state = excluded.state",
        id, state);

    public static Dictionary<string, List<string>> ClueNamesByCategory(this Db db, string? userId)
    {
        var names = new Dictionary<string, List<string>>();
        foreach (var (category, title, content) in db.Query(
            "SELECT coalesce(icon, 'note') AS category, title, content FROM items " +
            "WHERE deleted_at IS NULL AND archived_at IS NULL AND user_id IS ? ORDER BY updated_at DESC",
            r => (r.String("category"), r.StringOrNull("title") ?? "", r.StringOrNull("content") ?? ""),
            userId))
        {
            var name = title.Trim();
            if (name.Length == 0) name = content.Trim() is { Length: > 40 } t ? t[..40] : content.Trim();
            if (name.Length == 0) continue;
            var key = IconRenames.Current(category);
            if (!names.TryGetValue(key, out var list)) names[key] = list = [];
            list.Add(name);
        }
        return names;
    }

    public static List<CategoryCount> CategoryCounts(this Db db, string? userId)
    {
        var groups = db.Query(
            "SELECT coalesce(icon, 'note') AS category, icon_color, count(*) AS n, max(updated_at) AS latest FROM items " +
            "WHERE deleted_at IS NULL AND archived_at IS NULL AND user_id IS ? " +
            "GROUP BY category, icon_color ORDER BY category",
            r => (Category: r.String("category"), Color: IconColors.FromStored(r.StringOrNull("icon_color")),
                N: (int)r.Long("n"), Latest: r.Long("latest")),
            userId);
        return groups.GroupBy(g => IconRenames.Current(g.Category)).Select(g =>
        {
            var rows = g.ToList();
            var byColor = rows.GroupBy(r => r.Color).ToDictionary(x => x.Key, x => x.Sum(r => r.N));
            return new CategoryCount(g.Key, rows.Sum(r => r.N), rows.MaxBy(r => r.Latest)!.Color, byColor);
        }).OrderBy(c => c.Category).ToList();
    }

    public static long Cursor(this Db db, string userId) =>
        db.QueryOneValue("SELECT cursor FROM item_sync_checkpoints WHERE user_id = ?", r => r.Long("cursor"), userId) ?? 0L;

    public static void SetCursor(this Db db, long cursor, string userId) => db.Execute(
        "INSERT INTO item_sync_checkpoints (user_id, cursor) VALUES (?, ?) ON CONFLICT (user_id) DO UPDATE SET cursor = excluded.cursor",
        userId, cursor);
}
