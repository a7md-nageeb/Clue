package com.forgottenthings.forgotten_things.ui

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioManager
import android.media.SoundPool
import com.forgottenthings.forgotten_things.R
import kotlinx.coroutines.flow.StateFlow

/**
 * Clue's few, quiet sounds. The originals and their license are in
 * `assets/sounds`. They play as UI sonification at low volume, stay quiet when
 * the phone is on silent or vibrate, and the Settings switch turns them off.
 */
object Sounds {
    enum class Effect(val res: Int) {
        Copy(R.raw.sound_copy),
        Delete(R.raw.sound_delete),
    }

    /** Low enough to sit under whatever else is playing. */
    private const val VOLUME = 0.3f

    private var pool: SoundPool? = null
    private val ids = mutableMapOf<Effect, Int>()
    private val loaded = mutableSetOf<Int>()
    private var audio: AudioManager? = null
    private var enabled: StateFlow<Boolean>? = null

    /** Loads the sounds at launch so the first one isn't late. */
    fun init(context: Context, enabled: StateFlow<Boolean>) {
        if (pool != null) return
        this.enabled = enabled
        audio = context.getSystemService(AudioManager::class.java)
        val attributes = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()
        val pool = SoundPool.Builder().setMaxStreams(2).setAudioAttributes(attributes).build()
        pool.setOnLoadCompleteListener { _, id, status -> if (status == 0) synchronized(loaded) { loaded += id } }
        Effect.entries.forEach { ids[it] = pool.load(context, it.res, 1) }
        this.pool = pool
    }

    fun play(effect: Effect) {
        if (enabled?.value != true) return
        if (audio?.ringerMode != AudioManager.RINGER_MODE_NORMAL) return
        val pool = pool ?: return
        val id = ids[effect] ?: return
        if (synchronized(loaded) { id !in loaded }) return
        pool.play(id, VOLUME, VOLUME, 1, 0, 1f)
    }
}
