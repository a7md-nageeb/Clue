using System.Text.Json.Nodes;
using Clue.Core;

namespace Clue.Core.Tests;

internal static class Fixtures
{
    public static string Directory
    {
        get
        {
            var env = Environment.GetEnvironmentVariable("CLUE_FIXTURES");
            if (!string.IsNullOrEmpty(env)) return env;
            var dir = new DirectoryInfo(AppContext.BaseDirectory);
            while (dir is not null)
            {
                var candidate = Path.Combine(dir.FullName, "docs", "native-migration", "fixtures");
                if (System.IO.Directory.Exists(candidate)) return candidate;
                dir = dir.Parent;
            }
            throw new DirectoryNotFoundException("docs/native-migration/fixtures");
        }
    }

    public static JsonObject Load(string name) => JsonUtil.ParseObject(File.ReadAllText(Path.Combine(Directory, name)));

    public static readonly JsonObject Download = Load("download.json");
    public static readonly JsonObject Upload = Load("upload.json");
    public static readonly JsonObject Payload = Load("payload.json");

    private static readonly JsonObject Defaults = Download["defaults"]!.AsObject();
    public static readonly JsonObject LocalDefaults = Defaults["local"]!.AsObject();
    public static readonly JsonObject RemoteDefaults = Defaults["remote"]!.AsObject();

    public static List<JsonObject> Cases(JsonObject file) =>
        file["cases"]!.AsArray().Select(n => n!.AsObject()).ToList();

    public static JsonObject Merge(JsonObject defaults, JsonObject row)
    {
        var merged = new JsonObject();
        foreach (var (key, value) in defaults) merged[key] = value?.DeepClone();
        foreach (var (key, value) in row) merged[key] = value?.DeepClone();
        return merged;
    }

    public static Item LocalItem(JsonObject row)
    {
        var j = Merge(LocalDefaults, row);
        return new Item
        {
            Id = j.String("id"),
            UserId = j.OptionalString("user_id"),
            Title = j.String("title"),
            Content = j.String("content"),
            Icon = j.OptionalString("icon"),
            IsPinned = j.Bool("is_pinned"),
            ShowInMenuBar = j.Bool("show_in_menu_bar"),
            ShowArchivedInMenuBar = j.Bool("show_archived_in_menu_bar"),
            CreatedAt = Timestamp.Parse(j.String("created_at")),
            UpdatedAt = Timestamp.Parse(j.String("updated_at")),
            DeletedAt = j.OptionalString("deleted_at") is { } d ? Timestamp.Parse(d) : null,
            ArchivedAt = j.OptionalString("archived_at") is { } a ? Timestamp.Parse(a) : null,
            ServerRevision = j.OptionalLong("server_revision"),
            SyncStatus = ItemSyncStatuses.FromRaw(j.String("sync_status"))!.Value,
        };
    }

    public static JsonObject RemoteRow(JsonObject row) => Merge(RemoteDefaults, row);

    public static ItemStore Store() => new(ClueDatabase.InMemory());
}

internal static class FixtureAssert
{
    public static List<JsonObject> Rows(this JsonObject o, string key) =>
        o[key]!.AsArray().Select(n => n!.AsObject()).ToList();

    public static string Name(this JsonObject o) => o["name"]!.GetValue<string>();
    public static long Cursor(this JsonObject o) => o["cursor"]!.GetValue<long>();

    public static async Task AssertLocalRows(ItemStore store, List<JsonObject> expected, HashSet<string> knownIds, string caseName)
    {
        var rows = await store.Database.ReadAsync(db => db.AllItems());
        var stale = await store.Database.ReadAsync(db =>
            db.QueryOneValue("SELECT count(*) AS n FROM items WHERE search_title != lower(title) OR search_content != lower(content)", r => r.Long("n")) ?? 0);
        Assert.Equal(0, stale);

        var known = rows.Where(r => knownIds.Contains(r.Id)).Select(r => RowView.From(r)).OrderBy(r => r.Id).ToList();
        var fresh = rows.Where(r => !knownIds.Contains(r.Id)).Select(r => RowView.From(r, isNew: true)).OrderBy(r => r.Title).ToList();
        bool IsNew(JsonObject row)
        {
            var flag = row["_new"];
            if (flag is null) return false;
            if (flag is JsonValue v && v.TryGetValue<bool>(out var b)) return b;
            return flag.ToString() == "true";
        }
        var expectedKnown = expected.Where(r => !IsNew(r)).Select(r => RowView.From(Fixtures.LocalItem(r))).OrderBy(r => r.Id).ToList();
        var expectedFresh = expected.Where(IsNew)
            .Select(r => RowView.From(Fixtures.LocalItem(Fixtures.Merge(r, new JsonObject { ["id"] = "_" })), isNew: true))
            .OrderBy(r => r.Title).ToList();
        Assert.Equal(expectedKnown, known);
        Assert.Equal(expectedFresh, fresh);
        _ = caseName;
    }
}

internal sealed record RowView(
    string? Id, string? UserId, string Title, string Content, string? Icon,
    bool IsPinned, bool ShowInMenuBar, bool ShowArchivedInMenuBar,
    long? CreatedAt, long UpdatedAt, long? DeletedAt, long? ArchivedAt,
    long? ServerRevision, string SyncStatus)
{
    public static RowView From(Item item, bool isNew = false) => new(
        isNew ? null : item.Id, item.UserId, item.Title, item.Content, item.Icon,
        item.IsPinned, item.ShowInMenuBar, item.ShowArchivedInMenuBar,
        isNew ? null : item.CreatedAt, item.UpdatedAt, item.DeletedAt, item.ArchivedAt,
        item.ServerRevision, item.SyncStatus.Raw());
}
