package com.forgottenthings.clue.core

import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.CoroutineDispatcher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.currentCoroutineContext
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.IOException
import kotlin.time.Duration
import kotlin.time.Duration.Companion.milliseconds
import kotlin.time.Duration.Companion.seconds

/**
 * The server side of sync. The app's Supabase backend is the real one.
 *
 * Network failures should surface as [IOException], which stops a push and
 * keeps every remaining note queued.
 */
interface SyncBackend {
    suspend fun syncItem(params: SyncItemParams): UploadResponse
    suspend fun fetchChanges(userId: String, after: Long, limit: Int): List<ItemChange>
}

enum class SyncState { Idle, Syncing, Synced, Pending, Offline, Error }

sealed interface SyncEvent {
    data class StateChanged(val userId: String, val state: SyncState) : SyncEvent
    /** A pass finished with nothing left to upload. */
    data class Synced(val userId: String, val at: Long) : SyncEvent
}

/**
 * Runs sync passes for the signed-in account: push pending notes, then pull
 * changes. See docs/native-migration/sync-protocol.md. Same behaviour as
 * apple/ClueKit's SyncEngine actor: all state lives on one confined
 * dispatcher, and suspending calls let other triggers in, as actor
 * reentrancy does.
 *
 * The app calls [sync] on launch, on returning to the foreground and when
 * the network comes back, and [scheduleSync] after local edits.
 */
class SyncEngine(
    private val store: ItemStore,
    private val backend: SyncBackend,
    private val scope: CoroutineScope,
    private val currentUserId: suspend () -> String?,
    private val isOnline: suspend () -> Boolean = { true },
    private val onEvent: (SyncEvent) -> Unit = {},
    private val confined: CoroutineDispatcher = Dispatchers.Default.limitedParallelism(1),
) {
    companion object {
        const val PAGE_SIZE = 200
        val EDIT_DELAY: Duration = 350.milliseconds
        /** For saves made while typing, so a note uploads about once per editing session. */
        val TYPING_DELAY: Duration = 5.seconds
        val PULL_INTERVAL: Duration = 300.seconds
        internal val RETRY_DELAYS = listOf(2, 4, 8, 16, 32, 60)
    }

    private var isSyncing = false
    private var syncQueued = false
    private var paused = false
    private var generation = 0
    private var failures = 0
    private var retryJob: Job? = null
    private var editJob: Job? = null
    private var pullJob: Job? = null

    private fun launch(block: suspend () -> Unit) = scope.launch(confined) { block() }

    // Triggers

    /** Starts the periodic pull and runs a first pass. */
    fun start() = launch {
        pullJob?.cancel()
        pullJob = launch {
            while (scope.isActive) {
                delay(PULL_INTERVAL)
                syncPass()
            }
        }
        syncPass()
    }

    fun stop() = launch {
        generation += 1
        pullJob?.cancel(); editJob?.cancel(); retryJob?.cancel()
        pullJob = null; editJob = null; retryJob = null
    }

    /** Syncs [after] the last of a burst of edits. Each call restarts the wait. */
    fun scheduleSync(after: Duration = EDIT_DELAY) = launch {
        editJob?.cancel()
        editJob = launch {
            delay(after)
            syncPass()
        }
    }

    /** Call when the signed-in account changes. Any pass in flight stops writing, and a new pass starts for the new account. */
    fun accountChanged() = launch {
        generation += 1
        resetRetry()
        editJob?.cancel()
        syncQueued = false
        syncPass()
    }

    /** Holds sync during sign-out so nothing is written for an account that is being removed. Pair with [resume]. */
    suspend fun pause() = withContext(confined) {
        paused = true
        generation += 1
        resetRetry()
        editJob?.cancel()
    }

    fun resume() = launch {
        paused = false
        syncPass()
    }

    // A pass

    suspend fun sync() = withContext(confined) { syncPass() }

    private suspend fun syncPass() {
        // Cancelling the edit job from inside it would cancel this pass.
        if (editJob?.let { it != coroutineJob() } == true) editJob?.cancel()
        editJob = null
        if (paused) return
        if (isSyncing) {
            // An edit during a pass (often the launch pass) runs right after it.
            syncQueued = true
            return
        }
        val userId = currentUserId() ?: return
        if (retryJob?.let { it != coroutineJob() } == true) retryJob?.cancel()
        retryJob = null
        val pass = generation

        isSyncing = true
        try {
            onEvent(SyncEvent.StateChanged(userId, SyncState.Syncing))
            runPass(userId, pass)
        } finally {
            isSyncing = false
        }
        finish(pass, userId)
    }

    private suspend fun runPass(userId: String, pass: Int) {
        try {
            if (!isOnline()) {
                onEvent(SyncEvent.StateChanged(userId, SyncState.Offline))
                scheduleRetry()
                return
            }
            if (!canWrite(userId, pass)) return

            push(userId, pass)
            if (!canWrite(userId, pass)) return

            val requeued = downloadItemChanges(
                store = store,
                userId = userId,
                fetchPage = { after -> backend.fetchChanges(userId, after, PAGE_SIZE) },
                isCurrentAccount = { withContext(confined) { canWrite(userId, pass) } },
            )
            if (requeued) syncQueued = true

            val pending = store.pendingCount(userId)
            if (!canWrite(userId, pass)) return
            if (pending > 0) {
                onEvent(SyncEvent.StateChanged(userId, SyncState.Pending))
                scheduleRetry()
            } else {
                onEvent(SyncEvent.Synced(userId, System.currentTimeMillis()))
                onEvent(SyncEvent.StateChanged(userId, SyncState.Synced))
                resetRetry()
            }
        } catch (error: CancellationException) {
            throw error
        } catch (_: Exception) {
            if (canWrite(userId, pass)) {
                onEvent(SyncEvent.StateChanged(userId, SyncState.Error))
                scheduleRetry()
            }
        }
    }

    private suspend fun finish(pass: Int, userId: String) {
        if (!canWrite(userId, pass)) onEvent(SyncEvent.StateChanged(userId, SyncState.Idle))
        if (syncQueued) {
            syncQueued = false
            syncPass()
        }
    }

    private suspend fun push(userId: String, pass: Int) {
        for (item in store.pendingItems(userId)) {
            if (!canWrite(userId, pass)) return
            try {
                val response = backend.syncItem(SyncItemParams(item))
                if (!canWrite(userId, pass)) return
                if (applyUploadResponse(store, userId, item, response)) syncQueued = true
            } catch (error: IOException) {
                // Keep everything queued while the network is failing.
                // `sync_item` is idempotent, so a write that did commit is
                // safe to send again.
                throw error
            } catch (error: CancellationException) {
                throw error
            } catch (_: Exception) {
                // This note stays pending; try the rest.
                continue
            }
        }
    }

    private suspend fun canWrite(userId: String, pass: Int): Boolean {
        if (pass != generation || paused) return false
        return currentUserId() == userId
    }

    // Retry

    private fun scheduleRetry() {
        if (retryJob != null) return
        val seconds = RETRY_DELAYS[minOf(failures, RETRY_DELAYS.size - 1)]
        failures += 1
        retryJob = launch {
            delay(seconds.seconds)
            retryJob = null
            syncPass()
        }
    }

    private fun resetRetry() {
        retryJob?.cancel()
        retryJob = null
        failures = 0
    }

    private suspend fun coroutineJob(): Job? = currentCoroutineContext()[Job]
}
