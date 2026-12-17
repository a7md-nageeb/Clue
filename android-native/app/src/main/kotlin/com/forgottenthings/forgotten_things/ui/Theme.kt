// Design tokens: colors, fonts and text metrics.
package com.forgottenthings.forgotten_things.ui

import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.ReadOnlyComposable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.forgottenthings.forgotten_things.R

object Palette {
    val white2 = Color(0xFFF8F8FF)
    val black = Color(0xFF141414)

    val charcoal50 = Color(0xFFF5F5F7)
    val charcoal100 = Color(0xFFE5E5E8)
    val charcoal200 = Color(0xFFC2C2C6)
    val charcoal300 = Color(0xFFA0A0A2)
    val charcoal400 = Color(0xFF7D7D80)
    val charcoal500 = Color(0xFF5C5C5E)
    val charcoal600 = Color(0xFF404041)
    val charcoal700 = Color(0xFF292929)
    val charcoal800 = Color(0xFF1A1A1A)
    val charcoal900 = Color(0xFF141414)

    val ocean50 = Color(0xFFF0F6FF)
    val ocean100 = Color(0xFFC4DBFF)
    val ocean200 = Color(0xFF98C0FF)
    val ocean300 = Color(0xFF669DF2)
    val ocean400 = Color(0xFF5286D5)
    val ocean500 = Color(0xFF4170B8)
    val ocean600 = Color(0xFF315B9B)
    val ocean700 = Color(0xFF24477D)
    val ocean800 = Color(0xFF183560)
    val ocean900 = Color(0xFF0F2343)

    val green = Color(0xFF2CC75C)
    val coral50 = Color(0xFFFFEFEF)
    val coral = Color(0xFFFF6464)
    val coral600 = Color(0xFF992929)
    val orange = Color(0xFFBA6B27)
    val teal = Color(0xFF3BC9BC)
    val yellow = Color(0xFFFFDC49)

    val darkBackground = charcoal900
    val darkSurface = charcoal800
    val darkCard = charcoal700
    val lightBackground = charcoal50
    val primaryOcean = ocean300
    val deleteRed = coral

    fun background(dark: Boolean) = if (dark) darkBackground else lightBackground

    // White at fixed opacities.
    val white70 = Color.White.copy(alpha = 0.70f)
    val white60 = Color.White.copy(alpha = 0.60f)
    val white38 = Color.White.copy(alpha = 0.38f)
}

fun white(alpha: Float) = Color.White.copy(alpha = alpha)
fun black(alpha: Float) = Color.Black.copy(alpha = alpha)

val Nunito = FontFamily(
    Font(R.font.nunito_regular, FontWeight.Normal),
    Font(R.font.nunito_medium, FontWeight.Medium),
    Font(R.font.nunito_bold, FontWeight.Bold),
)

/** Rubik, one variable font: each weight is a point on its "wght" axis. */
@OptIn(androidx.compose.ui.text.ExperimentalTextApi::class)
private fun rubik(weight: FontWeight) = Font(
    R.font.rubik_variable, weight,
    variationSettings = androidx.compose.ui.text.font.FontVariation.Settings(
        androidx.compose.ui.text.font.FontVariation.weight(weight.weight),
    ),
)

/** Rubik for the Arabic app: it has Arabic letters, which Nunito lacks. */
val Rubik = FontFamily(rubik(FontWeight.Normal), rubik(FontWeight.Medium), rubik(FontWeight.Bold))

/** The language the app is showing; set by MainActivity from its resources. */
object AppLanguage {
    var isArabic = false
}

/**
 * Nunito at a numeric weight: 400, 500 or 700 are bundled. The Arabic
 * app uses Rubik at the same weight instead, so its letters match.
 */
fun nunito(
    size: Float,
    weight: Int = 400,
    color: Color = Color.Unspecified,
    height: Float? = null,
    letterSpacing: TextUnit = TextUnit.Unspecified,
) = TextStyle(
    fontFamily = if (AppLanguage.isArabic) Rubik else Nunito,
    fontSize = size.sp,
    fontWeight = when {
        weight < 500 -> FontWeight.Normal
        weight < 600 -> FontWeight.Medium
        else -> FontWeight.Bold
    },
    color = color,
    lineHeight = height?.em ?: TextUnit.Unspecified,
    letterSpacing = letterSpacing,
)

object NoteTextSizes {
    val sizes = listOf(14, 16, 18, 20, 22)
    const val DEFAULT_INDEX = 2
    private const val STEP = 2f

    fun clamp(index: Int) = index.coerceIn(0, sizes.size - 1)
    fun scaled(base: Float, index: Int) = base + (clamp(index) - DEFAULT_INDEX) * STEP
}

val LocalDark = staticCompositionLocalOf { false }

/** The whole app screen as a blur source, for sheets and menus drawn above it. */
val LocalRootHaze = staticCompositionLocalOf<dev.chrisbanes.haze.HazeState?> { null }

object Clue {
    val dark: Boolean @Composable @ReadOnlyComposable get() = LocalDark.current
}

@Composable
fun ClueTheme(dark: Boolean, content: @Composable () -> Unit) {
    CompositionLocalProvider(LocalDark provides dark, content = content)
}
