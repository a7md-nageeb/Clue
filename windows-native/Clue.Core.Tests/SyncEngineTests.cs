using Clue.Core;

namespace Clue.Core.Tests;

public class SyncEngineTests
{
    private const string UserId = "u1";
    private const long T0 = 1_795_000_000_000L;

    private sealed class Device
    {
        public ItemStore Store { get; } = Fixtures.Store();
        public SyncEngine Engine { get; }
        public Device(FakeServer server, string? user = UserId, Action<SyncEvent>? onEvent = null) =>
            Engine = new SyncEngine(Store, server, () => Task.FromResult(user), onEvent: onEvent);
    }

    private static Item Note(string id, string title, string content = "") => new()
    {
        Id = id, UserId = UserId, Title = title, Content = content,
        CreatedAt = T0, UpdatedAt = T0, SyncStatus = ItemSyncStatus.PendingInsert,
    };

    private static Task<List<Item>> Visible(ItemStore store) =>
        store.Database.ReadAsync(db => db.NotePage(UserId, 10));

    [Fact]
    public async Task ANoteReachesAnotherDevice()
    {
        var server = new FakeServer();
        var phone = new Device(server);
        var mac = new Device(server);
        await phone.Store.SaveAsync(Note("n1", "Milk", "2L"));
        await phone.Engine.SyncAsync();
        await mac.Engine.SyncAsync();

        var onMac = await mac.Store.ItemAsync("n1");
        Assert.NotNull(onMac);
        Assert.Equal("Milk", onMac!.Title);
        Assert.Equal(ItemSyncStatus.Synced, onMac.SyncStatus);
        Assert.Equal(1L, onMac.ServerRevision);
        Assert.Equal(0, await phone.Store.PendingCountAsync(UserId));
    }

    [Fact]
    public async Task ConcurrentEditsKeepBothVersions()
    {
        var server = new FakeServer();
        var phone = new Device(server);
        var mac = new Device(server);
        await phone.Store.SaveAsync(Note("n1", "Milk", "2L"));
        await phone.Engine.SyncAsync();
        await mac.Engine.SyncAsync();

        await phone.Store.SaveAsync((await phone.Store.ItemAsync("n1"))! with { Content = "From phone", SyncStatus = ItemSyncStatus.PendingUpdate });
        await mac.Store.SaveAsync((await mac.Store.ItemAsync("n1"))! with { Content = "From mac", SyncStatus = ItemSyncStatus.PendingUpdate });

        await mac.Engine.SyncAsync();
        await phone.Engine.SyncAsync();
        await mac.Engine.SyncAsync();

        foreach (var device in new[] { phone, mac })
        {
            var notes = await Visible(device.Store);
            Assert.Equal(new HashSet<string> { "From mac", "From phone" }, notes.Select(n => n.Content).ToHashSet());
            Assert.Contains(notes, n => n.Title == "Conflict copy — Milk");
            Assert.Equal(0, await device.Store.PendingCountAsync(UserId));
        }
    }

    [Fact]
    public async Task DeletesPropagateAsTombstones()
    {
        var server = new FakeServer();
        var phone = new Device(server);
        var mac = new Device(server);
        await phone.Store.SaveAsync(Note("n1", "Milk"));
        await phone.Engine.SyncAsync();
        await mac.Engine.SyncAsync();

        await phone.Store.SoftDeleteAsync("n1");
        await phone.Engine.SyncAsync();
        await mac.Engine.SyncAsync();

        Assert.Empty(await Visible(mac.Store));
        var tombstone = server.GetRow("n1");
        Assert.NotNull(tombstone);
        Assert.Equal("", tombstone!.Item.Title);
        Assert.NotNull(tombstone.Item.DeletedAt);
    }

    [Fact]
    public async Task NetworkFailureKeepsNotesQueued()
    {
        var server = new FakeServer { FailNetwork = true };
        var states = new List<SyncState>();
        var device = new Device(server, onEvent: e =>
        {
            if (e is SyncEvent.StateChanged changed) lock (states) states.Add(changed.State);
        });
        await device.Store.SaveAsync(Note("n1", "One"));
        await device.Store.SaveAsync(Note("n2", "Two"));

        await device.Engine.SyncAsync();
        Assert.Equal(1, server.Calls);
        Assert.Equal(2, await device.Store.PendingCountAsync(UserId));

        server.FailNetwork = false;
        await device.Engine.SyncAsync();
        Assert.Equal(0, await device.Store.PendingCountAsync(UserId));
        await Task.Delay(50);
        Assert.Contains(SyncState.Error, states);
        Assert.Equal(SyncState.Synced, states[^1]);
        device.Engine.Stop();
    }

    [Fact]
    public async Task ASignedOutDeviceDoesNotSync()
    {
        var server = new FakeServer();
        var device = new Device(server, user: null);
        await device.Store.SaveAsync(Note("n1", "One"));
        await device.Engine.SyncAsync();
        Assert.Equal(0, server.Calls);
    }

    [Fact]
    public async Task AnEditOnAnUpToDateDeviceOnlyUploads()
    {
        var server = new FakeServer();
        var phone = new Device(server);
        await phone.Store.SaveAsync(Note("n1", "One"));
        await phone.Store.SaveAsync(Note("n2", "Two"));
        await phone.Engine.SyncAsync();
        var calls = server.Calls;
        var fetches = server.Fetches;

        await phone.Store.SaveAsync((await phone.Store.ItemAsync("n1"))! with { IsPinned = true, SyncStatus = ItemSyncStatus.PendingUpdate });
        await phone.Engine.SyncAsync();

        Assert.Equal(calls + 1, server.Calls);
        Assert.Equal(fetches, server.Fetches);
        Assert.Equal(0, await phone.Store.PendingCountAsync(UserId));
        Assert.Equal(server.GetRow("n1")!.Cursor, await phone.Store.SyncCursorAsync(UserId));
    }

    [Fact]
    public async Task AnEditStillDownloadsAnotherDevicesChange()
    {
        var server = new FakeServer();
        var phone = new Device(server);
        var mac = new Device(server);
        await phone.Store.SaveAsync(Note("n1", "One"));
        await phone.Engine.SyncAsync();
        await mac.Engine.SyncAsync();

        await mac.Store.SaveAsync(Note("n2", "From mac"));
        await mac.Engine.SyncAsync();
        await phone.Store.SaveAsync((await phone.Store.ItemAsync("n1"))! with { IsPinned = true, SyncStatus = ItemSyncStatus.PendingUpdate });
        await phone.Engine.SyncAsync();

        Assert.Equal("From mac", (await phone.Store.ItemAsync("n2"))?.Title);
    }

    [Fact]
    public async Task PausedEngineWritesNothing()
    {
        var server = new FakeServer();
        var device = new Device(server);
        await device.Store.SaveAsync(Note("n1", "One"));
        await device.Engine.PauseAsync();
        await device.Engine.SyncAsync();
        Assert.Equal(0, server.Calls);
        Assert.Equal(1, await device.Store.PendingCountAsync(UserId));
    }
}
