package com.forgottenthings.forgotten_things.ui

import android.view.HapticFeedbackConstants
import android.view.View

/** Flutter's HapticFeedback on Android, by the constants it maps to. */
object Haptics {
    /** `AppHaptics.copySuccess`: two light ticks 70 ms apart. */
    fun copySuccess(view: View) {
        view.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
        view.postDelayed({ view.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY) }, 70)
    }
    fun selection(view: View) = view.performHapticFeedback(HapticFeedbackConstants.CLOCK_TICK)
    fun light(view: View) = view.performHapticFeedback(HapticFeedbackConstants.VIRTUAL_KEY)
    /** A long press that opens a menu: the system's long-press buzz. */
    fun longPress(view: View) = view.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
    fun medium(view: View) = view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
    fun heavy(view: View) = view.performHapticFeedback(HapticFeedbackConstants.CONTEXT_CLICK)
}
