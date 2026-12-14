package com.forgottenthings.forgotten_things.ui

import android.content.Context
import android.media.AudioAttributes
import android.os.Build
import android.os.VibrationAttributes
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.view.HapticFeedbackConstants
import android.view.View

/**
 * Haptics named by what happened, each played with the feedback Android
 * itself uses for that moment, picked by version and falling back on older
 * phones. All of them go through [View.performHapticFeedback], so the system's
 * touch-feedback setting turns them off; the two custom ones ([copy], [logo])
 * check that setting themselves.
 */
object Haptics {
    private val api = Build.VERSION.SDK_INT

    private fun View.play(constant: Int) = performHapticFeedback(constant)

    /** A value stepped: a slider notch, a picker or filter choice. */
    fun selection(view: View) =
        view.play(if (api >= 34) HapticFeedbackConstants.SEGMENT_TICK else HapticFeedbackConstants.CLOCK_TICK)

    /** A light tap on a control that acts at once. */
    fun tap(view: View) = view.play(HapticFeedbackConstants.VIRTUAL_KEY)

    /** Something meaningful opened, such as a shared link arriving. */
    fun confirm(view: View) =
        view.play(if (api >= 30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.VIRTUAL_KEY)

    /** A switch turned on or off. */
    fun toggle(view: View, on: Boolean) = view.play(
        when {
            api >= 34 -> if (on) HapticFeedbackConstants.TOGGLE_ON else HapticFeedbackConstants.TOGGLE_OFF
            else -> HapticFeedbackConstants.CLOCK_TICK
        },
    )

    /** A long press that opens a menu: the system's long-press buzz. */
    fun menuOpen(view: View) = view.play(HapticFeedbackConstants.LONG_PRESS)

    /** A row or chip lifted to be dragged. */
    fun dragStart(view: View) =
        view.play(if (api >= 34) HapticFeedbackConstants.DRAG_START else HapticFeedbackConstants.LONG_PRESS)

    /** The dragged item moved past a neighbor. */
    fun dragMove(view: View) =
        view.play(if (api >= 34) HapticFeedbackConstants.SEGMENT_FREQUENT_TICK else HapticFeedbackConstants.CLOCK_TICK)

    /** The dragged item settled into place. */
    fun dragDrop(view: View) =
        view.play(if (api >= 30) HapticFeedbackConstants.GESTURE_END else HapticFeedbackConstants.VIRTUAL_KEY)

    /** A swipe crossed the point where letting go acts. */
    /**
     * A firm click, like iOS's rigid tap, so a pull or swipe clearly says
     * "let go now". The system's GESTURE_THRESHOLD_ACTIVATE is too faint to
     * feel on many phones, and KEYBOARD_TAP only plays with keyboard
     * vibration on.
     */
    fun threshold(view: View) {
        val played = vibrate(view) { vibrator ->
            composition(vibrator, listOf(Primitive(VibrationEffect.Composition.PRIMITIVE_CLICK, 1f, 0)))
                ?: if (api >= 29) VibrationEffect.createPredefined(VibrationEffect.EFFECT_HEAVY_CLICK) else null
        }
        if (!played) view.play(if (api >= 30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.VIRTUAL_KEY)
    }

    /** A swipe pulled back before the point where letting go acts. */
    fun thresholdRelease(view: View) {
        if (api >= 34) view.play(HapticFeedbackConstants.GESTURE_THRESHOLD_DEACTIVATE)
    }

    /** Done: archived, restored. */
    fun success(view: View) =
        view.play(if (api >= 30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.VIRTUAL_KEY)

    /** Done, but worth a second look: a note deleted. Android has no warning
     *  feedback of its own, so this is its firmest confirmation. */
    fun warning(view: View) =
        view.play(if (api >= 30) HapticFeedbackConstants.CONFIRM else HapticFeedbackConstants.LONG_PRESS)

    /** Something failed. */
    fun error(view: View) =
        view.play(if (api >= 30) HapticFeedbackConstants.REJECT else HapticFeedbackConstants.LONG_PRESS)

    /**
     * Copied to the clipboard: Clue's own "snap", a light tick then a firm
     * click. Used for copying only.
     */
    fun copy(view: View) {
        val played = vibrate(view) { vibrator ->
            composition(vibrator, listOf(
                Primitive(VibrationEffect.Composition.PRIMITIVE_TICK, 0.6f, 0),
                Primitive(VibrationEffect.Composition.PRIMITIVE_CLICK, 1f, 30),
            ))
        }
        if (!played) {
            view.play(HapticFeedbackConstants.VIRTUAL_KEY)
            view.postDelayed({ view.play(HapticFeedbackConstants.VIRTUAL_KEY) }, 70)
        }
    }

    /**
     * The logo replayed by a tap, timed to its animation: a thump as the icon
     * springs up, then ticks that fade as the wordmark slides out at 0.35 s.
     */
    fun logo(view: View) {
        val played = vibrate(view) { vibrator ->
            composition(vibrator, listOf(
                Primitive(VibrationEffect.Composition.PRIMITIVE_THUD, 0.8f, 0),
                Primitive(VibrationEffect.Composition.PRIMITIVE_QUICK_FALL, 0.4f, 20),
                Primitive(VibrationEffect.Composition.PRIMITIVE_TICK, 0.7f, 180),
                Primitive(VibrationEffect.Composition.PRIMITIVE_LOW_TICK, 0.5f, 60),
                Primitive(VibrationEffect.Composition.PRIMITIVE_LOW_TICK, 0.3f, 70),
            ))
        }
        if (!played) {
            view.play(HapticFeedbackConstants.LONG_PRESS)
            view.postDelayed({ view.play(HapticFeedbackConstants.CLOCK_TICK) }, 350)
        }
    }

    private class Primitive(val id: Int, val scale: Float, val delayMs: Int)

    /** The primitives as one composition, or null when the phone can't play all of them. */
    private fun composition(vibrator: Vibrator, primitives: List<Primitive>): VibrationEffect? {
        if (api < 30) return null
        val ids = primitives.map { it.id }.distinct().toIntArray()
        if (!vibrator.areAllPrimitivesSupported(*ids)) return null
        val composition = VibrationEffect.startComposition()
        primitives.forEach { composition.addPrimitive(it.id, it.scale, it.delayMs) }
        return composition.compose()
    }

    /**
     * Plays a custom effect as touch feedback. False when the view has haptics
     * off, the phone has no suitable vibrator or can't play the effect, so the
     * caller falls back to the system constants (which also honour the
     * system's touch-feedback setting).
     */
    private fun vibrate(view: View, effect: (Vibrator) -> VibrationEffect?): Boolean {
        if (!view.isHapticFeedbackEnabled || !touchFeedbackOn(view.context)) return false
        val vibrator = vibrator(view.context) ?: return false
        if (!vibrator.hasVibrator()) return false
        val built = effect(vibrator) ?: return false
        if (api >= 33) {
            vibrator.vibrate(built, VibrationAttributes.createForUsage(VibrationAttributes.USAGE_TOUCH))
        } else {
            @Suppress("DEPRECATION")
            vibrator.vibrate(built, AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION).build())
        }
        return true
    }

    private fun touchFeedbackOn(context: Context): Boolean =
        android.provider.Settings.System.getInt(context.contentResolver, android.provider.Settings.System.HAPTIC_FEEDBACK_ENABLED, 1) != 0

    private fun vibrator(context: Context): Vibrator? =
        if (api >= 31) {
            (context.getSystemService(Context.VIBRATOR_MANAGER_SERVICE) as? VibratorManager)?.defaultVibrator
        } else {
            @Suppress("DEPRECATION")
            context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
        }
}
