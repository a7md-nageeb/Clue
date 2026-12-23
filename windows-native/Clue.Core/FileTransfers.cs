namespace Clue.Core;

public interface IFileBackend
{
    Task<FileReservation> ReserveAsync(string id, long storedBytes, CancellationToken cancellationToken = default);
    Task UploadAsync(string id, byte[] data, Action<float> progress, CancellationToken cancellationToken = default);
    Task<byte[]> DownloadAsync(string id, Action<float> progress, CancellationToken cancellationToken = default);
}

public enum FileReservation { Upload, Ready, Off, Taken, Full, TooLarge, DailyLimit, FileLimit }

public static class FileReservations
{
    public static FileReservation? FromRaw(string raw) => raw switch
    {
        "upload" => FileReservation.Upload,
        "ready" => FileReservation.Ready,
        "off" => FileReservation.Off,
        "taken" => FileReservation.Taken,
        "full" => FileReservation.Full,
        "too_large" => FileReservation.TooLarge,
        "daily_limit" => FileReservation.DailyLimit,
        "file_limit" => FileReservation.FileLimit,
        _ => null,
    };
}

public enum FileHold { Off, Full, DailyLimit, FileLimit, TooLarge }

public abstract record FileTransferState
{
    public sealed record Uploading(float Done) : FileTransferState;
    public sealed record Downloading(float Done) : FileTransferState;
    public sealed record Held(FileHold Reason) : FileTransferState;
    public sealed record Waiting() : FileTransferState;
}

internal sealed record FileJob(ClueFile File, bool Uploaded, bool Missing)
{
    public bool NeedsWork(FileFolder folder) => Uploaded == (folder.Existing(File) is null);
}

public sealed class FileTransfers
{
    private static readonly int[] RetryDelays = [5, 15, 60, 300];
    private readonly ItemStore store;
    private readonly FileFolder folder;
    private readonly IFileBackend backend;
    private readonly Func<Task<string?>> currentUserId;
    private readonly Func<Task<bool>> isOnline;
    private readonly Action<string, FileTransferState?> onState;
    private readonly Action onUploaded;
    private readonly SemaphoreSlim gate = new(1, 1);
    private bool running;
    private bool queued;
    private bool paused;
    private int failures;
    private CancellationTokenSource? retryCts;
    private readonly Dictionary<string, long> askAgainAt = [];
    private string? urgent;

    public FileTransfers(
        ItemStore store,
        FileFolder folder,
        IFileBackend backend,
        Func<Task<string?>> currentUserId,
        Func<Task<bool>>? isOnline = null,
        Action<string, FileTransferState?>? onState = null,
        Action? onUploaded = null)
    {
        this.store = store;
        this.folder = folder;
        this.backend = backend;
        this.currentUserId = currentUserId;
        this.isOnline = isOnline ?? (() => Task.FromResult(true));
        this.onState = onState ?? ((_, _) => { });
        this.onUploaded = onUploaded ?? (() => { });
    }

    public async Task PauseAsync()
    {
        await gate.WaitAsync().ConfigureAwait(false);
        try
        {
            paused = true;
            retryCts?.Cancel();
            retryCts = null;
        }
        finally { gate.Release(); }
    }

    public void Resume() => _ = RunAsync();

    public async Task RunAsync(string? first = null, bool askAgain = false)
    {
        await gate.WaitAsync().ConfigureAwait(false);
        try
        {
            if (first is not null) urgent = first;
            if (askAgain) askAgainAt.Clear();
            if (paused) return;
            if (running) { queued = true; return; }
            running = true;
            retryCts?.Cancel();
            retryCts = null;
            try
            {
                do
                {
                    queued = false;
                    await PassAsync().ConfigureAwait(false);
                } while (queued && !paused);
            }
            finally { running = false; }
        }
        finally { gate.Release(); }
    }

    private async Task PassAsync()
    {
        var userId = await currentUserId().ConfigureAwait(false);
        if (userId is null) return;
        var jobs = await store.FileJobsAsync(userId).ConfigureAwait(false);
        if (!await isOnline().ConfigureAwait(false))
        {
            foreach (var job in jobs.Where(j => j.NeedsWork(folder)))
                onState(job.File.Id, new FileTransferState.Waiting());
            return;
        }
        var failed = false;
        var done = new HashSet<string>();
        while (Next(jobs, done) is { } job)
        {
            done.Add(job.File.Id);
            if (paused || await currentUserId().ConfigureAwait(false) != userId) return;
            try
            {
                if (job.Uploaded) await DownloadAsync(job.File).ConfigureAwait(false);
                else await UploadAsync(job.File, userId, job.Missing).ConfigureAwait(false);
            }
            catch (OperationCanceledException) { throw; }
            catch
            {
                failed = true;
                onState(job.File.Id, new FileTransferState.Waiting());
            }
        }
        if (failed) ScheduleRetry(); else failures = 0;
    }

    private FileJob? Next(List<FileJob> jobs, HashSet<string> done)
    {
        var left = jobs.Where(j => !done.Contains(j.File.Id) && j.NeedsWork(folder)).ToList();
        var pick = left.FirstOrDefault(j => j.File.Id == urgent) ?? left.FirstOrDefault();
        if (pick is not null && pick.File.Id == urgent) urgent = null;
        return pick;
    }

    private async Task UploadAsync(ClueFile original, string userId, bool startOver)
    {
        if (askAgainAt.GetValueOrDefault(original.Id) > DateTimeOffset.UtcNow.ToUnixTimeMilliseconds()) return;
        var local = folder.Existing(original);
        if (local is null) return;
        var data = await File.ReadAllBytesAsync(local).ConfigureAwait(false);
        var file = startOver ? await RenameAsync(original, data, userId).ConfigureAwait(false) : original;
        var answer = await backend.ReserveAsync(file.Id, file.Size + FileCrypto.Overhead).ConfigureAwait(false);
        if (answer == FileReservation.Taken)
        {
            file = await RenameAsync(file, data, userId).ConfigureAwait(false);
            answer = await backend.ReserveAsync(file.Id, file.Size + FileCrypto.Overhead).ConfigureAwait(false);
        }
        switch (answer)
        {
            case FileReservation.Upload:
                onState(file.Id, new FileTransferState.Uploading(0));
                var stored = FileCrypto.Encrypt(data, file);
                await backend.UploadAsync(file.Id, stored, done => onState(file.Id, new FileTransferState.Uploading(done)))
                    .ConfigureAwait(false);
                break;
            case FileReservation.Ready:
                break;
            case FileReservation.Off: Hold(file, FileHold.Off); return;
            case FileReservation.Full: Hold(file, FileHold.Full); return;
            case FileReservation.DailyLimit: Hold(file, FileHold.DailyLimit); return;
            case FileReservation.FileLimit: Hold(file, FileHold.FileLimit); return;
            case FileReservation.TooLarge: Hold(file, FileHold.TooLarge); return;
            default: throw new FileProblemException(FileProblem.Unreadable);
        }
        await store.SetFileStateAsync(file.Id, "uploaded").ConfigureAwait(false);
        onState(file.Id, null);
        onUploaded();
    }

    private void Hold(ClueFile file, FileHold reason)
    {
        askAgainAt[file.Id] = DateTimeOffset.UtcNow.ToUnixTimeMilliseconds() + 300_000;
        onState(file.Id, new FileTransferState.Held(reason));
    }

    private async Task<ClueFile> RenameAsync(ClueFile file, byte[] data, string userId)
    {
        var renamed = file with { Id = Item.NewId(), Key = FileCrypto.NewKey() };
        folder.Write(data, renamed);
        await store.ReplaceFileAsync(file.Id, renamed, userId).ConfigureAwait(false);
        onState(file.Id, null);
        return renamed;
    }

    private async Task DownloadAsync(ClueFile file)
    {
        onState(file.Id, new FileTransferState.Downloading(0));
        var stored = await backend.DownloadAsync(file.Id, done => onState(file.Id, new FileTransferState.Downloading(done)))
            .ConfigureAwait(false);
        folder.Write(FileCrypto.Decrypt(stored, file), file);
        onState(file.Id, null);
    }

    private void ScheduleRetry()
    {
        if (retryCts is not null || paused) return;
        var seconds = RetryDelays[Math.Min(failures, RetryDelays.Length - 1)];
        failures++;
        retryCts = new CancellationTokenSource();
        var token = retryCts.Token;
        _ = Task.Run(async () =>
        {
            try { await Task.Delay(TimeSpan.FromSeconds(seconds), token).ConfigureAwait(false); }
            catch (OperationCanceledException) { return; }
            retryCts = null;
            await RunAsync().ConfigureAwait(false);
        }, token);
    }
}
