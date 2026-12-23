using Clue.Core;
using Clue.Supabase;

namespace Clue.Supabase.Tests;

/// <summary>
/// Skips unless CLUE_SUPABASE_URL and CLUE_SUPABASE_KEY point at a local
/// Supabase, matching apple/ClueKit/Tests/ClueSupabaseTests.
/// </summary>
public sealed class LocalSupabaseFactAttribute : FactAttribute
{
    public LocalSupabaseFactAttribute()
    {
        if (!LocalSupabase.Configured)
            Skip = "Set CLUE_SUPABASE_URL and CLUE_SUPABASE_KEY to run local Supabase tests.";
    }
}

internal static class LocalSupabase
{
    public static string? Url => Environment.GetEnvironmentVariable("CLUE_SUPABASE_URL");
    public static string? Key => Environment.GetEnvironmentVariable("CLUE_SUPABASE_KEY");
    public static bool Configured => !string.IsNullOrEmpty(Url) && !string.IsNullOrEmpty(Key);

    public static SupabaseClient Client() => new(Url!, Key!, new MemorySessionStore());

    public static async Task<(SupabaseClient Client, ClueAuth Auth)> NewAccount()
    {
        var client = Client();
        var auth = new ClueAuth(client);
        var email = $"clue-test-{Guid.NewGuid():N}@example.com";
        await auth.SignUpAsync(email, Guid.NewGuid().ToString());
        Assert.NotNull(auth.CurrentUserId);
        return (client, auth);
    }
}

public class SupabaseIntegrationTests
{
    [LocalSupabaseFact]
    public async Task NoteSyncsBetweenDevices()
    {
        var (client, auth) = await LocalSupabase.NewAccount();
        var userId = auth.CurrentUserId!;
        var phoneStore = new ItemStore(ClueDatabase.InMemory());
        var macStore = new ItemStore(ClueDatabase.InMemory());
        var phone = new SyncEngine(phoneStore, new SupabaseSyncBackend(client), () => Task.FromResult<string?>(userId));
        var mac = new SyncEngine(macStore, new SupabaseSyncBackend(client), () => Task.FromResult<string?>(userId));

        var now = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
        await phoneStore.SaveAsync(new Item
        {
            UserId = userId, Title = "Milk", Content = "2L ü", Icon = "cart",
            CreatedAt = now, UpdatedAt = now, SyncStatus = ItemSyncStatus.PendingInsert,
        });
        await phone.SyncAsync();
        Assert.Equal(0, await phoneStore.PendingCountAsync(userId));

        await mac.SyncAsync();
        var notes = await macStore.Database.ReadAsync(db => db.NotePage(userId, 100));
        Assert.Equal(["Milk"], notes.Select(n => n.Title));
        Assert.Equal("2L ü", notes[0].Content);
        Assert.Equal("cart", notes[0].Icon);
        Assert.Equal(1L, notes[0].ServerRevision);
        Assert.True(await macStore.SyncCursorAsync(userId) > 0);
    }

    [LocalSupabaseFact]
    public async Task SimultaneousEditsKeepBothVersions()
    {
        var (client, auth) = await LocalSupabase.NewAccount();
        var userId = auth.CurrentUserId!;
        ItemStore Store() => new(ClueDatabase.InMemory());
        var phoneStore = Store();
        var macStore = Store();
        var phone = new SyncEngine(phoneStore, new SupabaseSyncBackend(client), () => Task.FromResult<string?>(userId));
        var mac = new SyncEngine(macStore, new SupabaseSyncBackend(client), () => Task.FromResult<string?>(userId));
        var now = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
        var note = new Item
        {
            UserId = userId, Title = "Plan", Content = "v1",
            CreatedAt = now, UpdatedAt = now, SyncStatus = ItemSyncStatus.PendingInsert,
        };
        await phoneStore.SaveAsync(note);
        await phone.SyncAsync();
        await mac.SyncAsync();

        await phoneStore.SaveAsync((await phoneStore.ItemAsync(note.Id))! with { Content = "from phone", UpdatedAt = now + 1, SyncStatus = ItemSyncStatus.PendingUpdate });
        await macStore.SaveAsync((await macStore.ItemAsync(note.Id))! with { Content = "from mac", UpdatedAt = now + 1, SyncStatus = ItemSyncStatus.PendingUpdate });
        await mac.SyncAsync();
        await phone.SyncAsync();
        await mac.SyncAsync();

        foreach (var store in new[] { phoneStore, macStore })
        {
            var notes = await store.Database.ReadAsync(db => db.NotePage(userId, 100));
            Assert.Equal(new HashSet<string> { "from mac", "from phone" }, notes.Select(n => n.Content).ToHashSet());
            Assert.Contains(notes, n => n.Title == "Conflict copy — Plan");
            Assert.Equal(0, await store.PendingCountAsync(userId));
        }
    }

    [LocalSupabaseFact]
    public async Task DeleteLeavesATombstone()
    {
        var (client, auth) = await LocalSupabase.NewAccount();
        var userId = auth.CurrentUserId!;
        var phoneStore = new ItemStore(ClueDatabase.InMemory());
        var macStore = new ItemStore(ClueDatabase.InMemory());
        var phone = new SyncEngine(phoneStore, new SupabaseSyncBackend(client), () => Task.FromResult<string?>(userId));
        var mac = new SyncEngine(macStore, new SupabaseSyncBackend(client), () => Task.FromResult<string?>(userId));
        var now = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
        var note = new Item
        {
            UserId = userId, Title = "Secret", Content = "private",
            CreatedAt = now, UpdatedAt = now, SyncStatus = ItemSyncStatus.PendingInsert,
        };
        await phoneStore.SaveAsync(note);
        await phone.SyncAsync();
        await mac.SyncAsync();
        await phoneStore.SoftDeleteAsync(note.Id);
        await phone.SyncAsync();
        Assert.Equal(0, await phoneStore.PendingCountAsync(userId));
        await mac.SyncAsync();
        Assert.Empty(await macStore.Database.ReadAsync(db => db.NotePage(userId, 100)));
    }

    [LocalSupabaseFact]
    public async Task AccountsCannotSeeEachOther()
    {
        var (clientA, authA) = await LocalSupabase.NewAccount();
        var (clientB, _) = await LocalSupabase.NewAccount();
        var userA = authA.CurrentUserId!;
        var store = new ItemStore(ClueDatabase.InMemory());
        var engine = new SyncEngine(store, new SupabaseSyncBackend(clientA), () => Task.FromResult<string?>(userA));
        var now = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
        await store.SaveAsync(new Item
        {
            UserId = userA, Title = "Mine", Content = "",
            CreatedAt = now, UpdatedAt = now, SyncStatus = ItemSyncStatus.PendingInsert,
        });
        await engine.SyncAsync();
        var leaked = await new SupabaseSyncBackend(clientB).FetchChangesAsync(userA, 0, 10);
        Assert.Empty(leaked);
    }

    [LocalSupabaseFact]
    public async Task LegacySessionCarriesOver()
    {
        var (client, auth) = await LocalSupabase.NewAccount();
        var refresh = client.CurrentSession!.RefreshToken;
        var userId = auth.CurrentUserId;
        var freshClient = LocalSupabase.Client();
        var fresh = new ClueAuth(freshClient);
        Assert.Null(fresh.CurrentUserId);
        await fresh.RestoreLegacySessionAsync(refresh);
        Assert.Equal(userId, fresh.CurrentUserId);
    }
}
