using System.Net.Http;

namespace Clue.Core;

public interface ISyncBackend
{
    Task<UploadResponse> SyncItemAsync(SyncItemParams parameters, CancellationToken cancellationToken = default);
    Task<IReadOnlyList<ItemChange>> FetchChangesAsync(string userId, long after, int limit, CancellationToken cancellationToken = default);
}

public enum SyncState { Idle, Syncing, Synced, Pending, Offline, Error }

public abstract record SyncEvent
{
    public sealed record StateChanged(string UserId, SyncState State) : SyncEvent;
    public sealed record Synced(string UserId, long At, bool Pulled) : SyncEvent;
}

/// <summary>
/// Runs sync passes for the signed-in account: push pending notes, then pull changes.
/// </summary>
public sealed class SyncEngine : IAsyncDisposable
{
    public const int PageSize = 200;
    public static readonly TimeSpan EditDelay = TimeSpan.FromMilliseconds(350);
    public static readonly TimeSpan TypingDelay = TimeSpan.FromSeconds(5);
    public static readonly TimeSpan PullInterval = TimeSpan.FromSeconds(300);
    internal static readonly int[] RetryDelays = [2, 4, 8, 16, 32, 60];

    private readonly ItemStore store;
    private readonly ISyncBackend backend;
    private readonly Func<Task<string?>> currentUserId;
    private readonly Func<Task<bool>> isOnline;
    private readonly Action<SyncEvent> onEvent;
    private readonly SemaphoreSlim gate = new(1, 1);

    private bool isSyncing;
    private bool syncQueued;
    private bool paused;
    private int generation;
    private int failures;
    private CancellationTokenSource? retryCts;
    private CancellationTokenSource? editCts;
    private CancellationTokenSource? pullCts;
    private readonly CancellationTokenSource lifetime = new();

    public SyncEngine(
        ItemStore store,
        ISyncBackend backend,
        Func<Task<string?>> currentUserId,
        Func<Task<bool>>? isOnline = null,
        Action<SyncEvent>? onEvent = null)
    {
        this.store = store;
        this.backend = backend;
        this.currentUserId = currentUserId;
        this.isOnline = isOnline ?? (() => Task.FromResult(true));
        this.onEvent = onEvent ?? (_ => { });
    }

    public void Start() => _ = RunExclusive(async () =>
    {
        pullCts?.Cancel();
        pullCts = CancellationTokenSource.CreateLinkedTokenSource(lifetime.Token);
        var token = pullCts.Token;
        _ = Task.Run(async () =>
        {
            while (!token.IsCancellationRequested)
            {
                try { await Task.Delay(PullInterval, token).ConfigureAwait(false); }
                catch (OperationCanceledException) { return; }
                await SyncAsync().ConfigureAwait(false);
            }
        }, token);
        await SyncPassAsync().ConfigureAwait(false);
    });

    public void Stop() => _ = RunExclusive(() =>
    {
        generation++;
        pullCts?.Cancel();
        editCts?.Cancel();
        retryCts?.Cancel();
        pullCts = editCts = retryCts = null;
        return Task.CompletedTask;
    });

    public void ScheduleSync(TimeSpan? after = null) => _ = RunExclusive(() =>
    {
        editCts?.Cancel();
        editCts = CancellationTokenSource.CreateLinkedTokenSource(lifetime.Token);
        var token = editCts.Token;
        var delay = after ?? EditDelay;
        _ = Task.Run(async () =>
        {
            try { await Task.Delay(delay, token).ConfigureAwait(false); }
            catch (OperationCanceledException) { return; }
            await SyncAsync().ConfigureAwait(false);
        }, token);
        return Task.CompletedTask;
    });

    public void AccountChanged() => _ = RunExclusive(async () =>
    {
        generation++;
        ResetRetry();
        editCts?.Cancel();
        syncQueued = false;
        await SyncPassAsync().ConfigureAwait(false);
    });

    public Task PauseAsync() => RunExclusive(() =>
    {
        paused = true;
        generation++;
        ResetRetry();
        editCts?.Cancel();
        return Task.CompletedTask;
    });

    public void Resume() => _ = RunExclusive(async () =>
    {
        paused = false;
        await SyncPassAsync().ConfigureAwait(false);
    });

    public Task SyncAsync() => RunExclusive(SyncPassAsync);

    private async Task SyncPassAsync()
    {
        editCts?.Cancel();
        editCts = null;
        if (paused) return;
        if (isSyncing)
        {
            syncQueued = true;
            return;
        }
        isSyncing = true;
        string? userId;
        try { userId = await currentUserId().ConfigureAwait(false); }
        catch
        {
            isSyncing = false;
            throw;
        }
        if (userId is null)
        {
            isSyncing = false;
            return;
        }
        retryCts?.Cancel();
        retryCts = null;
        var pass = generation;
        try
        {
            onEvent(new SyncEvent.StateChanged(userId, SyncState.Syncing));
            await RunPassAsync(userId, pass).ConfigureAwait(false);
        }
        finally { isSyncing = false; }
        await FinishAsync(pass, userId).ConfigureAwait(false);
    }

    private async Task RunPassAsync(string userId, int pass)
    {
        try
        {
            if (!await isOnline().ConfigureAwait(false))
            {
                onEvent(new SyncEvent.StateChanged(userId, SyncState.Offline));
                ScheduleRetry();
                return;
            }
            if (!await CanWriteAsync(userId, pass).ConfigureAwait(false)) return;

            var upToDate = await PushAsync(userId, pass).ConfigureAwait(false);
            if (!await CanWriteAsync(userId, pass).ConfigureAwait(false)) return;

            if (!upToDate)
            {
                var requeued = await SyncRules.DownloadItemChangesAsync(
                    store, userId,
                    after => backend.FetchChangesAsync(userId, after, PageSize),
                    () => CanWriteAsync(userId, pass),
                    PageSize).ConfigureAwait(false);
                if (requeued) syncQueued = true;
            }

            var pending = await store.UploadableCountAsync(userId).ConfigureAwait(false);
            if (!await CanWriteAsync(userId, pass).ConfigureAwait(false)) return;
            if (pending > 0)
            {
                onEvent(new SyncEvent.StateChanged(userId, SyncState.Pending));
                ScheduleRetry();
            }
            else
            {
                onEvent(new SyncEvent.Synced(userId, DateTimeOffset.UtcNow.ToUnixTimeMilliseconds(), Pulled: !upToDate));
                onEvent(new SyncEvent.StateChanged(userId, SyncState.Synced));
                ResetRetry();
            }
        }
        catch (OperationCanceledException) { throw; }
        catch
        {
            if (await CanWriteAsync(userId, pass).ConfigureAwait(false))
            {
                onEvent(new SyncEvent.StateChanged(userId, SyncState.Error));
                ScheduleRetry();
            }
        }
    }

    private async Task FinishAsync(int pass, string userId)
    {
        if (!await CanWriteAsync(userId, pass).ConfigureAwait(false))
            onEvent(new SyncEvent.StateChanged(userId, SyncState.Idle));
        if (syncQueued)
        {
            syncQueued = false;
            await SyncPassAsync().ConfigureAwait(false);
        }
    }

    private async Task<bool> PushAsync(string userId, int pass)
    {
        var upToDate = false;
        foreach (var item in await store.UploadableItemsAsync(userId).ConfigureAwait(false))
        {
            if (!await CanWriteAsync(userId, pass).ConfigureAwait(false)) return false;
            try
            {
                var response = await backend.SyncItemAsync(new SyncItemParams(item)).ConfigureAwait(false);
                if (!await CanWriteAsync(userId, pass).ConfigureAwait(false)) return false;
                var result = await SyncRules.ApplyUploadResponseAsync(store, userId, item, response).ConfigureAwait(false);
                if (result.NeedsAnotherPass) syncQueued = true;
                upToDate = result.IsUpToDate;
            }
            catch (HttpRequestException) { throw; }
            catch (IOException) { throw; }
            catch (OperationCanceledException) { throw; }
            catch { upToDate = false; }
        }
        return upToDate;
    }

    private async Task<bool> CanWriteAsync(string userId, int pass)
    {
        if (pass != generation || paused) return false;
        return await currentUserId().ConfigureAwait(false) == userId;
    }

    private void ScheduleRetry()
    {
        if (retryCts is not null) return;
        var seconds = RetryDelays[Math.Min(failures, RetryDelays.Length - 1)];
        failures++;
        retryCts = CancellationTokenSource.CreateLinkedTokenSource(lifetime.Token);
        var token = retryCts.Token;
        _ = Task.Run(async () =>
        {
            try { await Task.Delay(TimeSpan.FromSeconds(seconds), token).ConfigureAwait(false); }
            catch (OperationCanceledException) { return; }
            retryCts = null;
            await SyncAsync().ConfigureAwait(false);
        }, token);
    }

    private void ResetRetry()
    {
        retryCts?.Cancel();
        retryCts = null;
        failures = 0;
    }

    private async Task RunExclusive(Func<Task> block)
    {
        await gate.WaitAsync().ConfigureAwait(false);
        try { await block().ConfigureAwait(false); }
        finally { gate.Release(); }
    }

    public async ValueTask DisposeAsync()
    {
        lifetime.Cancel();
        Stop();
        gate.Dispose();
        lifetime.Dispose();
        await Task.CompletedTask;
    }
}
