using System.Text.Json.Nodes;
using Clue.Core;

namespace Clue.Core.Tests;

public class NoteBackupTests
{
    private const long T0 = 1_795_348_800_000L;
    private const long T1 = 1_795_352_400_000L;
    private static string Backup => File.ReadAllText(Path.Combine(Fixtures.Directory, "backup-v1.json"));

    [Fact]
    public void ReadsABackupExportedByTheFlutterApp()
    {
        const long now = 1_800_000_000_000L;
        var notes = NoteBackup.Decode(Backup, "u9", now);
        Assert.Equal(["Title synced", "Title pending-edit", "Title pending-insert", "Title archived"], notes.Select(n => n.Title));
        var synced = notes[0];
        Assert.Equal("cart", synced.Icon);
        Assert.True(synced.IsPinned);
        Assert.Equal(T0, synced.CreatedAt);
        Assert.Equal("u9", synced.UserId);
        Assert.Equal(now, synced.UpdatedAt);
        Assert.Equal(ItemSyncStatus.PendingInsert, synced.SyncStatus);
        Assert.Null(synced.ServerRevision);
        Assert.Equal("Unsynced text", notes[1].Content);
        Assert.Equal(T1, notes[3].ArchivedAt);
        Assert.True(notes[3].ShowArchivedInMenuBar);
        Assert.Equal(4, notes.Select(n => n.Id).ToHashSet().Count);
    }

    [Fact]
    public void GuestRestoreDoesNotQueueUploads() =>
        Assert.All(NoteBackup.Decode(Backup, null), n =>
        {
            Assert.Null(n.UserId);
            Assert.Equal(ItemSyncStatus.Synced, n.SyncStatus);
        });

    [Fact]
    public async Task RoundTripKeepsEveryField()
    {
        var original = new List<Item>
        {
            new()
            {
                UserId = "u1", Title = "ملاحظة", Content = "Private\nline two", Icon = "key", IsPinned = true,
                ShowInMenuBar = false, ShowArchivedInMenuBar = true, CreatedAt = T0, UpdatedAt = T1,
                ArchivedAt = T1, ServerRevision = 7, SyncStatus = ItemSyncStatus.Synced,
            },
            new()
            {
                UserId = "u1", Title = "", Content = "", CreatedAt = T1, UpdatedAt = T1,
                SyncStatus = ItemSyncStatus.PendingUpdate,
            },
        };
        var text = NoteBackup.Encode(original, T1);
        var json = JsonUtil.ParseObject(text);
        Assert.Equal("clue-notes", json["format"]!.GetValue<string>());
        Assert.Equal(1, json["version"]!.GetValue<int>());
        var last = json["notes"]!.AsArray().Last()!.AsObject();
        Assert.Null(last["icon"]);
        Assert.Null(last["archived_at"]);

        var restored = NoteBackup.Decode(text, "u1");
        foreach (var (a, b) in original.Zip(restored))
        {
            Assert.Equal(a with { Id = b.Id, UpdatedAt = b.UpdatedAt, ServerRevision = null, SyncStatus = b.SyncStatus }, b);
            Assert.NotEqual(a.Id, b.Id);
        }

        var store = Fixtures.Store();
        foreach (var item in original) await store.SaveAsync(item);
        await store.InsertBackupAsync(restored);
        Assert.Equal(4, (await store.Database.ReadAsync(db => db.AllItems())).Count);
    }

    [Fact]
    public void RejectsOtherFiles()
    {
        Assert.Throws<NoteBackup.Failure.UnsupportedFormat>(() => NoteBackup.Decode("not json", null));
        Assert.Throws<NoteBackup.Failure.UnsupportedFormat>(() =>
            NoteBackup.Decode("""{"format":"clue-notes","version":2,"notes":[]}""", null));
        var bad = """{"format":"clue-notes","version":1,"notes":[{"title":"ok","content":"","icon":null,"pinned":false,"show_in_menu_bar":true,"show_archived_in_menu_bar":false,"created_at":"2026-11-22T12:00:00Z","archived_at":null},{"title":3}]}""";
        Assert.Equal(1, Assert.Throws<NoteBackup.Failure.InvalidNote>(() => NoteBackup.Decode(bad, null)).Index);
    }
}
