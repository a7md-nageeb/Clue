using System.Text;
using Clue.Core;

namespace Clue.Core.Tests;

internal sealed class FakeFiles : IFileBackend
{
    public Dictionary<string, byte[]> Stored { get; } = [];
    public HashSet<string> Taken { get; } = [];
    public FileReservation? Answer { get; set; }
    public bool FailNetwork { get; set; }

    public Task<FileReservation> ReserveAsync(string id, long storedBytes, CancellationToken cancellationToken = default)
    {
        if (FailNetwork) throw new IOException("offline");
        if (Taken.Contains(id)) return Task.FromResult(FileReservation.Taken);
        return Task.FromResult(Stored.ContainsKey(id) ? FileReservation.Ready : Answer ?? FileReservation.Upload);
    }

    public Task UploadAsync(string id, byte[] data, Action<float> progress, CancellationToken cancellationToken = default)
    {
        Stored[id] = data;
        return Task.CompletedTask;
    }

    public Task<byte[]> DownloadAsync(string id, Action<float> progress, CancellationToken cancellationToken = default) =>
        Stored.TryGetValue(id, out var data) ? Task.FromResult(data) : throw new IOException("404");
}

public class FileClueTests : IDisposable
{
    private readonly string temp = Path.Combine(Path.GetTempPath(), "clue-tests-" + Guid.NewGuid().ToString("N"));
    private readonly FakeFiles files = new();
    private readonly FakeServer items = new();
    private const long T0 = 1_795_000_000_000L;

    public FileClueTests() => Directory.CreateDirectory(temp);

    public void Dispose()
    {
        if (Directory.Exists(temp)) Directory.Delete(temp, recursive: true);
    }

    private sealed class FileAwareServer : ISyncBackend
    {
        private readonly FakeServer items;
        private readonly FakeFiles files;
        public FileAwareServer(FakeServer items, FakeFiles files) { this.items = items; this.files = files; }

        public Task<UploadResponse> SyncItemAsync(SyncItemParams parameters, CancellationToken cancellationToken = default)
        {
            var file = parameters.Item.File;
            if (!parameters.Item.IsDeletion && file is not null && !files.Stored.ContainsKey(file.Id))
                return Task.FromResult(new UploadResponse("file_missing", null));
            return items.SyncItemAsync(parameters, cancellationToken);
        }

        public Task<IReadOnlyList<ItemChange>> FetchChangesAsync(string userId, long after, int limit, CancellationToken cancellationToken = default) =>
            items.FetchChangesAsync(userId, after, limit, cancellationToken);
    }

    private sealed class Device
    {
        public ItemStore Store { get; } = Fixtures.Store();
        public FileFolder Folder { get; }
        public Dictionary<string, FileTransferState?> States { get; } = [];
        public SyncEngine Engine { get; }
        public FileTransfers Transfers { get; }

        public Device(string temp, FakeFiles files, ISyncBackend server)
        {
            Folder = new FileFolder(Path.Combine(temp, Item.NewId()));
            Engine = new SyncEngine(Store, server, () => Task.FromResult<string?>("u1"));
            Transfers = new FileTransfers(Store, Folder, files, () => Task.FromResult<string?>("u1"),
                onState: (id, state) => States[id] = state);
        }

        public async Task<ClueFile> Add(string id)
        {
            var file = Folder.Add(Encoding.UTF8.GetBytes("secret passport"), "passport.pdf");
            await Store.SaveAsync(new Item
            {
                Id = id, UserId = "u1", Title = "", Content = file.Name, CreatedAt = T0, UpdatedAt = T0,
                SyncStatus = ItemSyncStatus.PendingInsert, File = file,
            });
            return file;
        }
    }

    private Device NewDevice() => new(temp, files, new FileAwareServer(items, files));

    [Fact]
    public async Task AFileReachesAnotherDeviceEncrypted()
    {
        var phone = NewDevice();
        var mac = NewDevice();
        var file = await phone.Add("n1");
        await phone.Engine.SyncAsync();
        Assert.Equal(0, items.Calls);
        await phone.Transfers.RunAsync();
        await phone.Engine.SyncAsync();
        Assert.Equal(ItemSyncStatus.Synced, (await phone.Store.ItemAsync("n1"))?.SyncStatus);

        var stored = files.Stored[file.Id];
        Assert.Equal(file.Size + 28, stored.Length);
        Assert.DoesNotContain("passport", Encoding.Latin1.GetString(stored));

        await mac.Engine.SyncAsync();
        await mac.Transfers.RunAsync();
        Assert.Equal(file, (await mac.Store.ItemAsync("n1"))?.File);
        Assert.Equal("secret passport", File.ReadAllText(mac.Folder.Existing(file)!));
        Assert.Null(mac.States.GetValueOrDefault(file.Id));
    }

    [Fact]
    public void ReadsTheSharedStoredLayout()
    {
        var file = new ClueFile("x", "a.txt", "text/plain", 16, FileCrypto.Sha256(new byte[16]), Convert.ToBase64String(new byte[32]));
        var stored = Convert.FromHexString("000000000000000000000000cea7403d4d606b6e074ec5d3baf39d18d0d1c8a799996bf0265b98b5d48ab919");
        Assert.Equal(new byte[16], FileCrypto.Decrypt(stored, file));
        Assert.Equal(44, FileCrypto.NewKey().Length);
    }

    [Fact]
    public async Task WhileUploadsAreOffOnlyTheFileClueWaits()
    {
        files.Answer = FileReservation.Off;
        var phone = NewDevice();
        var file = await phone.Add("n1");
        await phone.Store.SaveAsync(new Item
        {
            Id = "n2", UserId = "u1", Title = "Milk", Content = "2L", CreatedAt = T0, UpdatedAt = T0,
            SyncStatus = ItemSyncStatus.PendingInsert,
        });
        await phone.Transfers.RunAsync();
        await phone.Engine.SyncAsync();
        Assert.Equal(new FileTransferState.Held(FileHold.Off), phone.States[file.Id]);
        Assert.Null(items.GetRow("n1"));
        Assert.NotNull(items.GetRow("n2"));
        Assert.Equal(1, await phone.Store.PendingCountAsync("u1"));

        files.Answer = null;
        await phone.Transfers.RunAsync();
        Assert.Equal(new FileTransferState.Held(FileHold.Off), phone.States[file.Id]);
        await phone.Transfers.RunAsync(askAgain: true);
        await phone.Engine.SyncAsync();
        Assert.Null(phone.States[file.Id]);
        Assert.NotNull(items.GetRow("n1"));
    }

    [Fact]
    public async Task OfflineThenBackUploads()
    {
        files.FailNetwork = true;
        var phone = NewDevice();
        var file = await phone.Add("n1");
        await phone.Transfers.RunAsync();
        Assert.Equal(new FileTransferState.Waiting(), phone.States[file.Id]);
        files.FailNetwork = false;
        await phone.Transfers.RunAsync();
        Assert.Contains(file.Id, files.Stored.Keys);
    }

    [Fact]
    public async Task AFileTheServerLostGoesUpUnderANewId()
    {
        var phone = NewDevice();
        var file = await phone.Add("n1");
        await phone.Transfers.RunAsync();
        files.Stored.Remove(file.Id);
        files.Taken.Add(file.Id);
        await phone.Engine.SyncAsync();
        Assert.Null(items.GetRow("n1"));
        await phone.Transfers.RunAsync();
        await phone.Engine.SyncAsync();
        var renamed = (await phone.Store.ItemAsync("n1"))?.File;
        Assert.NotNull(renamed);
        Assert.NotEqual(file.Id, renamed!.Id);
        Assert.NotEqual(file.Key, renamed.Key);
        Assert.Equal(renamed, items.GetRow("n1")?.Item.File);
    }

    [Fact]
    public async Task ADamagedDownloadIsNotKept()
    {
        var phone = NewDevice();
        var mac = NewDevice();
        var file = await phone.Add("n1");
        await phone.Transfers.RunAsync();
        await phone.Engine.SyncAsync();
        files.Stored[file.Id][20] ^= 1;
        await mac.Engine.SyncAsync();
        await mac.Transfers.RunAsync();
        Assert.Null(mac.Folder.Existing(file));
        Assert.Equal(new FileTransferState.Waiting(), mac.States[file.Id]);
    }

    [Fact]
    public async Task DeletingAClueThatNeverUploadedDoesNotWait()
    {
        files.Answer = FileReservation.Off;
        var phone = NewDevice();
        await phone.Add("n1");
        await phone.Store.SoftDeleteAsync("n1");
        await phone.Engine.SyncAsync();
        Assert.Equal(0, await phone.Store.PendingCountAsync("u1"));
    }

    [Fact]
    public async Task ARowWithoutAFileKeyKeepsTheFile()
    {
        var store = Fixtures.Store();
        var file = NewDevice().Folder.Add("x"u8.ToArray(), "a.pdf");
        var saved = new Item
        {
            Id = "n1", UserId = "u1", Title = "", Content = "a.pdf", CreatedAt = T0, UpdatedAt = T0,
            ServerRevision = 1, SyncStatus = ItemSyncStatus.Synced, File = file,
        };
        await store.SaveAsync(saved);
        await store.ApplySyncPageAsync("u1", 5, [saved with { Title = "New", ServerRevision = 2, File = null }], keepingLocalFile: new HashSet<string> { "n1" });
        Assert.Equal("New", (await store.ItemAsync("n1"))?.Title);
        Assert.Equal(file, (await store.ItemAsync("n1"))?.File);
        await store.SaveAsync(saved with { File = null });
        await store.ApplySyncPageAsync("u1", 6, [saved]);
        Assert.Equal(file, (await store.ItemAsync("n1"))?.File);
    }

    [Fact]
    public void ChecksFormatAndSizeAndKeepsNamesInside()
    {
        var folder = NewDevice().Folder;
        FileProblem Problem(Action block) => Assert.Throws<FileProblemException>(block).Problem;
        Assert.Equal(FileProblem.NotAccepted, Problem(() => folder.Add("x"u8.ToArray(), "run.exe")));
        Assert.Equal(FileProblem.TooLarge, Problem(() => folder.Add(new byte[FileLimits.MaxBytes + 1], "a.pdf")));
        Assert.Equal("JPG", folder.Add(new byte[FileLimits.MaxBytes], "a.JPEG").Label);
        var file = folder.Add("x"u8.ToArray(), "a.pdf");
        Assert.Equal(file.Id, Path.GetFileName(Path.GetDirectoryName(Path.GetFullPath(folder.Location(file with { Name = "../../../evil.pdf" })))));
        Assert.Equal("invalid", Path.GetFileName(Path.GetDirectoryName(Path.GetFullPath(folder.Location(file with { Id = "../.." })))));
        var longName = folder.Add("x"u8.ToArray(), string.Concat(Enumerable.Repeat("جواز", 80)) + ".pdf");
        Assert.Equal("pdf", Path.GetExtension(folder.Existing(longName)!).TrimStart('.'));
        Assert.DoesNotContain(file.Key, file.ToString());
    }

    [Fact]
    public async Task CleanupKeepsFilesInUse()
    {
        var phone = NewDevice();
        var used = await phone.Add("n1");
        var unused = phone.Folder.Add("x"u8.ToArray(), "a.pdf");
        phone.Folder.RemoveAllExcept(await phone.Store.FileIdsAsync());
        Assert.NotNull(phone.Folder.Existing(used));
        Assert.Null(phone.Folder.Existing(unused));
    }

    [Fact]
    public async Task AZipBackupRestoresFiles()
    {
        var phone = NewDevice();
        var other = NewDevice();
        var file = await phone.Add("n1");
        var backup = Path.Combine(temp, "b.zip");
        int missing;
        await using (var output = File.Create(backup))
            missing = NoteBackup.Export([(await phone.Store.ItemAsync("n1"))!], phone.Folder, output);
        Assert.Equal(0, missing);
        var copy = NoteBackup.Read(backup, null, other.Folder).Single().File;
        Assert.NotNull(copy);
        Assert.NotEqual(file.Id, copy!.Id);
        Assert.Equal(file.Sha256, copy.Sha256);
        Assert.NotNull(other.Folder.Existing(copy));

        var text = new Item { UserId = null, Title = "Milk", Content = "2L", CreatedAt = T0, UpdatedAt = T0, SyncStatus = ItemSyncStatus.Synced };
        var json = Path.Combine(temp, "b.json");
        await using (var output = File.Create(json))
            NoteBackup.Export([text], phone.Folder, output);
        Assert.StartsWith("{", File.ReadAllText(json));
        Assert.Equal("Milk", NoteBackup.Read(json, null, other.Folder).Single().Title);
        var broken = Path.Combine(temp, "c.zip");
        File.WriteAllText(broken, "PK broken broken");
        Assert.ThrowsAny<NoteBackup.Failure>(() => NoteBackup.Read(broken, null, other.Folder));
    }

    [Fact]
    public void FindsTheLinkInAClue()
    {
        Assert.Equal("https://example.com/a", WebLink.First("Wifi guide: https://example.com/a."));
        Assert.Equal("https://maps.app.goo.gl/x", WebLink.First("maps.app.goo.gl/x"));
        Assert.Equal("https://example.com", WebLink.First("(see example.com)"));
        Assert.Equal("https://en.wikipedia.org/wiki/A_(b)", WebLink.First("https://en.wikipedia.org/wiki/A_(b)"));
        Assert.Equal("https://alert.com", WebLink.First("javascript:alert.com(1)x"));
        foreach (var none in new[] { "me@example.com", "passport.pdf", "No link. Just text", "3.14", "v1.2.3", "https://" })
            Assert.Null(WebLink.First(none));
    }

    [Fact]
    public async Task FindsTheFileServerAgainWhenItMoves()
    {
        string? saved = null;
        string? answer = null;
        var asked = 0;
        var server = new FileServer(() => { asked++; return Task.FromResult(answer); }, () => saved, value => saved = value);
        Assert.Null(await server.AddressAsync());
        await Assert.ThrowsAsync<FileServer.NoAddress>(() => server.UseAsync(x => Task.FromResult(x)));
        foreach (var bad in new[] { "http://a.example", "https://a.example/x", "https://me@a.example" })
        {
            answer = bad;
            Assert.Null(await server.AddressAsync());
        }
        answer = "https://a.example";
        Assert.Equal("https://a.example", await server.AddressAsync());
        asked = 0;
        Assert.Equal("https://a.example", await server.UseAsync(x => Task.FromResult(x)));
        Assert.Equal(0, asked);
        await Assert.ThrowsAsync<FileServer.NotThere>(() => server.UseAsync<string>(_ => throw new FileServer.NotThere()));
        Assert.Equal(1, asked);
        answer = "https://b.example";
        Assert.Equal("https://b.example", await server.UseAsync(x => x == "https://a.example" ? throw new FileServer.NotThere() : Task.FromResult(x)));
        Assert.Equal("https://b.example", saved);
    }
}
