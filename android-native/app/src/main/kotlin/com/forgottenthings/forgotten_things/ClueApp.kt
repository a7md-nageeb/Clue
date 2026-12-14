package com.forgottenthings.forgotten_things

import android.app.Application
import android.content.Context
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.util.Log
import androidx.core.content.edit
import androidx.sqlite.driver.bundled.BundledSQLiteDriver
import com.forgottenthings.clue.core.ClueDatabase
import com.forgottenthings.clue.core.ItemStore
import com.forgottenthings.clue.core.LegacyDatabaseImport
import com.forgottenthings.clue.core.LegacyPreferences
import com.forgottenthings.clue.core.SyncEngine
import com.forgottenthings.clue.core.SyncEvent
import com.forgottenthings.clue.core.SyncState
import io.github.jan.supabase.auth.Auth
import io.github.jan.supabase.createSupabaseClient
import io.github.jan.supabase.postgrest.Postgrest
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.launch
import java.io.File

private const val TAG = "Clue"

/**
 * Owns the database, Supabase client and sync engine for the whole process,
 * like AppModel.swift. Screens read from here.
 */
class ClueApp : Application() {
    val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main.immediate)
    private val driver = BundledSQLiteDriver()

    lateinit var settings: AppSettings private set
    lateinit var store: ItemStore private set
    lateinit var auth: ClueAuth private set
    lateinit var engine: SyncEngine private set
    lateinit var chipOrder: ChipOrderStore private set

    private val _userId = MutableStateFlow<String?>(null)
    val userId: StateFlow<String?> = _userId
    private val _syncState = MutableStateFlow(SyncState.Idle)
    val syncState: StateFlow<SyncState> = _syncState
    private val _ready = MutableStateFlow(false)
    val ready: StateFlow<Boolean> = _ready

    override fun onCreate() {
        super.onCreate()
        settings = AppSettings(this)
        com.forgottenthings.forgotten_things.ui.Sounds.init(this, settings.soundsEnabled)
        com.forgottenthings.forgotten_things.ui.FluidMotion.load(this)
        com.forgottenthings.forgotten_things.ui.MenuMotion.load(this)
        com.forgottenthings.forgotten_things.ui.TopGlowTuning.load(this)
        val client = createSupabaseClient(AppConfig.SUPABASE_URL, AppConfig.SUPABASE_KEY) {
            install(Auth) {
                scheme = AppConfig.AUTH_SCHEME
                host = AppConfig.AUTH_HOST
            }
            install(Postgrest)
        }
        auth = ClueAuth(client)
        chipOrder = ChipOrderStore(this, client)
        scope.launch {
            userId.collect { id ->
                chipOrder.accountChanged(id)
                chipOrder.sync()
            }
        }
        val databaseFile = File(filesDir, "Clue/notes.sqlite").apply { parentFile?.mkdirs() }
        store = ItemStore(ClueDatabase.open(driver, databaseFile))
        val network = NetworkMonitor(this)
        engine = SyncEngine(
            store = store,
            backend = SupabaseSyncBackend(client),
            scope = scope,
            currentUserId = { auth.currentUserId },
            isOnline = { network.isOnline },
            onEvent = ::onSyncEvent,
        )
        network.onReconnect = { scope.launch { engine.sync() } }

        scope.launch {
            importFromFlutterApp()
            auth.awaitInitialization()
            _userId.value = auth.currentUserId
            _ready.value = true
            launch {
                auth.userIds.collect { id ->
                    if (id == _userId.value) return@collect
                    _userId.value = id
                    if (id != null) settings.setGuestMode(false)
                    engine.accountChanged()
                }
            }
            network.start()
            engine.start()
            WidgetBridge(this@ClueApp).start(scope)
        }
    }

    // Account

    /** Signs out on this device. With `removeLocalData`, also deletes the account's notes, unless more became unsynced than the user approved. Returns the toast to show. */
    suspend fun signOut(removeLocalData: Boolean, approvedPending: Int): Pair<String, Boolean> {
        val account = _userId.value ?: return getString(R.string.toast_signed_out) to true
        engine.pause()
        try {
            if (removeLocalData && !store.removeLocalAccountData(account, approvedPending)) {
                return getString(R.string.error_unsynced_increased) to false
            }
            auth.signOut()
            _userId.value = auth.currentUserId
            _syncState.value = SyncState.Idle
            return getString(if (removeLocalData) R.string.toast_signed_out_removed else R.string.toast_signed_out_kept) to true
        } catch (error: Exception) {
            Log.e(TAG, "Sign-out failed", error)
            return getString(if (auth.currentUserId == account) R.string.error_sign_out
            else R.string.error_sign_out_partial) to false
        } finally {
            engine.resume()
        }
    }

    suspend fun restoreBackup(notes: List<com.forgottenthings.clue.core.Item>) {
        store.insertBackup(notes)
        if (_userId.value != null) engine.scheduleSync()
    }

    /** Saves the home chips' new order and sends it to the account. */
    fun setChipOrder(visible: List<String>) {
        if (chipOrder.setVisible(visible)) scope.launch { chipOrder.sync() }
    }

    /** Puts back the order from before arranging started (Cancel). */
    fun restoreChipOrder(order: List<String>) {
        if (chipOrder.restore(order)) scope.launch { chipOrder.sync() }
    }

    /** Puts the home chips back in alphabetical order (Developer Tools). */
    fun resetChipOrder() {
        chipOrder.reset()
        scope.launch { chipOrder.sync() }
    }

    /** Called right after a sign-in call returns, so the screen switches without waiting for the session flow. */
    fun didSignIn() {
        val id = auth.currentUserId ?: return
        if (id == _userId.value) return
        _userId.value = id
        settings.setGuestMode(false)
        engine.accountChanged()
    }

    private fun onSyncEvent(event: SyncEvent) {
        when (event) {
            is SyncEvent.StateChanged -> if (event.userId == _userId.value) _syncState.value = event.state
            is SyncEvent.Synced -> {
                settings.setLastSyncedAt(event.userId, event.at)
                if (event.userId == _userId.value) scope.launch { chipOrder.sync() }
            }
        }
    }

    /**
     * First launch after updating from the Flutter app: copy its notes,
     * settings and session. Safe to run on every launch.
     *
     * Debug builds have their own package, so they can never see the Flutter
     * app's data; they import `db.sqlite` pushed to their external files
     * folder instead, and leave preferences alone.
     */
    private suspend fun importFromFlutterApp() {
        val legacy = if (BuildConfig.DEBUG) File(getExternalFilesDir(null), "db.sqlite")
        else LegacyDatabaseImport.defaultLocation(dataDir)
        try {
            LegacyDatabaseImport.run(legacy, store, driver, cacheDir)?.let {
                Log.i(TAG, "Imported ${it.notes} notes from the Flutter app")
            }
        } catch (error: Exception) {
            // The old file stays in place, so the next launch retries.
            Log.e(TAG, "Flutter import failed", error)
        }
        if (BuildConfig.DEBUG) return

        val flutterPrefs = getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
        val values = flutterPrefs.all
        val prefs = LegacyPreferences.read(values, AppConfig.SUPABASE_HOST)
        if (prefs.isEmpty) return
        settings.adopt(prefs)
        val token = prefs.refreshToken
        if (token != null) {
            auth.awaitInitialization()
            if (auth.currentUserId == null) {
                try {
                    auth.restoreLegacySession(token)
                } catch (error: Exception) {
                    // Keep the old keys so a later launch, perhaps online, can retry.
                    Log.e(TAG, "Could not restore the Flutter session", error)
                    return
                }
            }
        }
        flutterPrefs.edit { LegacyPreferences.keys(values).forEach(::remove) }
    }
}

/** Whether the device has a usable network, and a callback when it comes back. */
class NetworkMonitor(context: Context) {
    private val manager = context.getSystemService(ConnectivityManager::class.java)
    var onReconnect: () -> Unit = {}
    @Volatile private var online = true
    val isOnline: Boolean get() = online

    fun start() {
        online = manager.getNetworkCapabilities(manager.activeNetwork)
            ?.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) == true
        manager.registerDefaultNetworkCallback(object : ConnectivityManager.NetworkCallback() {
            override fun onAvailable(network: Network) {
                val wasOffline = !online
                online = true
                if (wasOffline) onReconnect()
            }
            override fun onLost(network: Network) { online = false }
        })
    }
}
