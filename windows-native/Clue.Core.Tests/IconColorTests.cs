using System.Text.Json.Nodes;
using Clue.Core;

namespace Clue.Core.Tests;

public class IconColorTests
{
    private const long T0 = 1_795_348_800_000L;
    private const long T1 = 1_795_352_400_000L;

    [Fact]
    public void UnknownAndMissingValuesReadAsGrey()
    {
        Assert.Equal(IconColor.Grey, IconColors.FromStored(null));
        Assert.Equal(IconColor.Grey, IconColors.FromStored("magenta"));
        Assert.Equal(IconColor.Grey, IconColors.FromStored("grey"));
        Assert.Equal(IconColor.Blue, IconColors.FromStored("blue"));
        Assert.Equal(IconColor.Green, IconColors.FromStored("green"));
        Assert.Null(IconColor.Grey.Stored());
        Assert.Equal("blue", IconColor.Blue.Stored());
        Assert.Equal("purple", IconColor.Purple.Stored());
        Assert.Equal("Yellow", IconColor.Yellow.Label());
    }

    [Fact]
    public async Task DatabaseKeepsTheColorAndRecoloringQueuesAnUpload()
    {
        var store = Fixtures.Store();
        var note = new Item
        {
            UserId = "u1", Title = "Locker", Content = "1234", IconColor = "red",
            CreatedAt = T0, UpdatedAt = T0, ServerRevision = 3, SyncStatus = ItemSyncStatus.Synced,
        };
        await store.SaveAsync(note);
        Assert.Equal(IconColor.Red, (await store.ItemAsync(note.Id))?.Color);

        await store.SetIconColorAsync(note.Id, "u1", IconColor.Green, T1);
        var saved = (await store.ItemAsync(note.Id))!;
        Assert.Equal("green", saved.IconColor);
        Assert.Equal(T1, saved.UpdatedAt);
        Assert.Equal(ItemSyncStatus.PendingUpdate, saved.SyncStatus);
    }

    [Fact]
    public void PayloadAlwaysSendsTheColorExceptForDeletes()
    {
        JsonObject Payload(Item item) => new SyncItemParams(item).ToJson()["p_item"]!.AsObject();
        var note = new Item
        {
            UserId = "u1", Title = "", Content = "", CreatedAt = T0, UpdatedAt = T0,
            SyncStatus = ItemSyncStatus.PendingInsert,
        };
        Assert.Null(Payload(note)["icon_color"]);
        Assert.Equal("purple", Payload(note.WithColor(IconColor.Purple))["icon_color"]!.GetValue<string>());
        Assert.False(Payload(note.WithColor(IconColor.Purple) with { DeletedAt = T1 }).ContainsKey("icon_color"));
    }

    [Fact]
    public void RemoteRowsReadTheColor()
    {
        const string row = """
            {"id":"n1","user_id":"u1","title":"","content":"","icon":"key","icon_color":"yellow",
             "is_pinned":false,"show_in_menu_bar":true,"show_archived_in_menu_bar":false,
             "created_at":"2026-12-05T10:00:00Z","updated_at":"2026-12-05T10:00:00Z",
             "deleted_at":null,"archived_at":null,"revision":1}
            """;
        Assert.Equal(IconColor.Yellow, RemoteItem.FromJson(JsonNode.Parse(row)!).AsItem.Color);
        var old = row.Replace("\"icon_color\":\"yellow\",", "");
        Assert.Equal(IconColor.Grey, RemoteItem.FromJson(JsonNode.Parse(old)!).AsItem.Color);
    }

    [Fact]
    public void BackupWritesOnlyNonGreyColors()
    {
        var notes = new List<Item>
        {
            new() { UserId = null, Title = "a", Content = "", IconColor = "green", CreatedAt = T0, UpdatedAt = T0, SyncStatus = ItemSyncStatus.Synced },
            new() { UserId = null, Title = "b", Content = "", CreatedAt = T0, UpdatedAt = T0, SyncStatus = ItemSyncStatus.Synced },
        };
        var text = NoteBackup.Encode(notes, T1);
        var written = JsonUtil.ParseObject(text)["notes"]!.AsArray();
        Assert.Equal("green", written[0]!["icon_color"]!.GetValue<string>());
        Assert.False(written[1]!.AsObject().ContainsKey("icon_color"));
        Assert.Equal([IconColor.Green, IconColor.Grey], NoteBackup.Decode(text, null).Select(n => n.Color));
    }

    [Fact]
    public async Task HomeListFiltersAndCountsByColor()
    {
        var store = Fixtures.Store();
        foreach (var item in new[]
        {
            new Item { UserId = null, Title = "Locker", Content = "", Icon = "key", IconColor = "yellow", CreatedAt = T0, UpdatedAt = T0, SyncStatus = ItemSyncStatus.Synced },
            new Item { UserId = null, Title = "Door", Content = "", Icon = "key", CreatedAt = T0, UpdatedAt = T1, SyncStatus = ItemSyncStatus.Synced },
            new Item { UserId = null, Title = "Card", Content = "", Icon = "creditCard", IconColor = "red", CreatedAt = T0, UpdatedAt = T0, SyncStatus = ItemSyncStatus.Synced },
            new Item { UserId = null, Title = "Odd", Content = "", IconColor = "magenta", CreatedAt = T0, UpdatedAt = T0, SyncStatus = ItemSyncStatus.Synced },
        }) await store.SaveAsync(item);

        await store.Database.ReadAsync(db =>
        {
            Assert.Equal(["Locker"], db.NotePage(null, 10, category: "key", color: IconColor.Yellow).Select(i => i.Title));
            Assert.Equal(["Door", "Odd"], db.NotePage(null, 10, color: IconColor.Grey).Select(i => i.Title).OrderBy(t => t));
            var key = db.CategoryCounts(null).First(c => c.Category == "key");
            Assert.Equal(2, key.Count);
            Assert.Equal(1, key.CountFor(IconColor.Yellow));
            Assert.Equal(0, key.CountFor(IconColor.Red));
            Assert.Equal(IconColor.Grey, key.Color);
            return 0;
        });
    }
}
