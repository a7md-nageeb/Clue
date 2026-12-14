package com.forgottenthings.forgotten_things.items

import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.unit.sp

/**
 * Lists in the note editor, as in a chat box: "1. " or "- " at the start of
 * a line starts a list, Return carries it on, and Return on an empty item
 * or Backspace right after a marker ends it. Lists stay plain text, so
 * copying, the widgets and sync see them as typed.
 */
object ListFormatting {
    /** The field after one keystroke turned [old] into [new]. */
    fun apply(old: TextFieldValue, new: TextFieldValue): TextFieldValue {
        if (!new.selection.collapsed) return new
        val edit = apply(old.text, new.text, new.selection.start) ?: return new
        return TextFieldValue(edit.first, TextRange(edit.second))
    }

    /** The rewritten text and cursor, or null when the keystroke needs nothing more. */
    fun apply(old: String, new: String, cursor: Int?): Pair<String, Int>? {
        if (new.length == old.length + 1) {
            val at = changedOffset(new, old, cursor?.minus(1)) ?: return null
            return when (new[at]) {
                '\n' -> returnPressed(old, at)
                ' ' -> spaceTyped(new, at)
                else -> null
            }
        }
        if (new.length == old.length - 1) {
            val at = changedOffset(old, new, cursor) ?: return null
            return backspaced(old, at)
        }
        return null
    }

    /** Return inside a list item: the next item, or the end of the list. */
    private fun returnPressed(text: String, offset: Int): Pair<String, Int>? {
        val (start, end) = lineBounds(text, offset)
        val marker = marker(text.substring(start, end)) ?: return null
        if (offset < start + marker.length) return null
        if (text.substring(start + marker.length, end).isBlank()) {
            // An empty item: drop its marker and leave a plain line.
            val kept = start + marker.indent
            return text.substring(0, kept) + text.substring(end) to kept
        }
        val next = "\n" + marker.next
        return text.substring(0, offset) + next + text.substring(offset) to offset + next.length
    }

    /** "* " at the start of a line shows as a bullet. */
    private fun spaceTyped(text: String, offset: Int): Pair<String, Int>? {
        val (start, _) = lineBounds(text, offset)
        if (offset < 1 || text[offset - 1] != '*' || offset - 1 < start) return null
        if (!text.substring(start, offset - 1).all(::isIndent)) return null
        return text.substring(0, offset - 1) + "•" + text.substring(offset) to offset + 1
    }

    /** Backspace right after a marker removes the whole marker. */
    private fun backspaced(text: String, offset: Int): Pair<String, Int>? {
        val (start, end) = lineBounds(text, offset)
        val marker = marker(text.substring(start, end)) ?: return null
        if (offset + 1 != start + marker.length) return null
        val kept = start + marker.indent
        return text.substring(0, kept) + text.substring(start + marker.length) to kept
    }

    /**
     * Spaces before the marker ([indent], kept on the next item), its
     * [length] up to and including the space after it, and what the [next]
     * item starts with.
     */
    class Marker(val indent: Int, val length: Int, val next: String)

    /**
     * "- ", "• ", "* " or a number and ". " at the start of a line. Numbers
     * in any script count, and the next one is written in the same script,
     * so Arabic "١. " goes on to "٢. ".
     */
    fun marker(line: String): Marker? {
        val indent = line.takeWhile(::isIndent).length
        val prefix = line.substring(0, indent)
        val body = line.substring(indent)
        if (body.length >= 2 && body[0] in "-•*" && body[1] == ' ') {
            return Marker(indent, indent + 2, prefix + body[0] + " ")
        }
        val digits = body.takeWhile(Character::isDigit)
        if (digits.length !in 1..4 || !body.startsWith(". ", digits.length)) return null
        val zero = digits[0] - Character.digit(digits[0], 10)
        val value = digits.fold(0) { n, c -> n * 10 + Character.digit(c, 10) }
        val next = (value + 1).toString().map { zero + (it - '0') }.joinToString("")
        return Marker(indent, indent + digits.length + 2, prefix + next + ". ")
    }

    private fun isIndent(c: Char) = c == ' ' || c == '\t'

    /**
     * Where one character was added to (or taken from) [shorter] to make
     * [longer]: the cursor's place if it fits, else the first difference.
     */
    private fun changedOffset(longer: String, shorter: String, hint: Int?): Int? {
        fun fits(at: Int) = at >= 0 && at < longer.length &&
            longer.regionMatches(0, shorter, 0, at) &&
            longer.regionMatches(at + 1, shorter, at, shorter.length - at)
        if (hint != null && fits(hint)) return hint
        val first = longer.commonPrefixWith(shorter).length
        return if (fits(first)) first else null
    }

    /** The line holding [offset]: after the last newline before it, to the next newline at or after it. */
    private fun lineBounds(text: String, offset: Int): Pair<Int, Int> {
        val start = text.lastIndexOf('\n', offset - 1) + 1
        val end = text.indexOf('\n', offset).let { if (it < 0) text.length else it }
        return start to end
    }
}

/** How far a list item sits in from a plain line, in sp. */
private const val ITEM_INDENT_SP = 10f

/**
 * Indents the note's list items as they show in the editor: each item moves
 * in a little, and a long item's wrapped lines line up with its text after
 * the marker rather than under it. Only paragraph styles are added, never
 * characters, so the note stays plain text.
 */
@androidx.compose.runtime.Composable
fun rememberListIndent(style: androidx.compose.ui.text.TextStyle): androidx.compose.ui.text.input.VisualTransformation {
    val measurer = androidx.compose.ui.text.rememberTextMeasurer()
    val density = androidx.compose.ui.platform.LocalDensity.current
    return androidx.compose.runtime.remember(style, measurer, density) {
        androidx.compose.ui.text.input.VisualTransformation { text ->
            val raw = text.text
            // Lines as [start, end) with end at their newline (or the text's end).
            val lines = buildList {
                var start = 0
                while (true) {
                    val nl = raw.indexOf('\n', start)
                    if (nl < 0) { add(start to raw.length); break }
                    add(start to nl); start = nl + 1
                }
            }
            val shown = raw.toCharArray()
            val styles = mutableListOf<Triple<Int, Int, Float>>()
            // Each run of list lines is one paragraph, so the items stay as
            // tight as plain lines. Compose draws a newline at a paragraph's
            // edge as an extra empty line, so the newlines at a run's edges
            // show as zero-width spaces instead (same length, so the cursor
            // maps one to one); a newline that ends the text stays, as that
            // empty last line is real.
            var k = 0
            while (k < lines.size) {
                if (ListFormatting.marker(raw.substring(lines[k].first, lines[k].second)) == null) { k++; continue }
                var end = k
                while (end + 1 < lines.size && ListFormatting.marker(raw.substring(lines[end + 1].first, lines[end + 1].second)) != null) end++
                var widest = 0
                for (n in k..end) {
                    val (a, b) = lines[n]
                    val m = ListFormatting.marker(raw.substring(a, b))!!
                    widest = maxOf(widest, measurer.measure(raw.substring(a, a + minOf(m.length, b - a)), style).size.width)
                }
                val start = lines[k].first
                var stop = lines[end].second
                if (start > 0) shown[start - 1] = '\u200B'
                if (stop < raw.length) {
                    if (stop + 1 < raw.length) shown[stop] = '\u200B'
                    stop += 1
                }
                styles += Triple(start, stop, with(density) { widest.toSp().value })
                k = end + 1
            }
            if (styles.isEmpty()) return@VisualTransformation androidx.compose.ui.text.input.TransformedText(text, androidx.compose.ui.text.input.OffsetMapping.Identity)
            val out = androidx.compose.ui.text.AnnotatedString.Builder(String(shown))
            text.spanStyles.forEach { out.addStyle(it.item, it.start, it.end) }
            styles.forEach { (a, b, w) ->
                out.addStyle(
                    androidx.compose.ui.text.ParagraphStyle(
                        textIndent = androidx.compose.ui.text.style.TextIndent(ITEM_INDENT_SP.sp, (ITEM_INDENT_SP + w).sp),
                    ),
                    a, b,
                )
            }
            androidx.compose.ui.text.input.TransformedText(out.toAnnotatedString(), androidx.compose.ui.text.input.OffsetMapping.Identity)
        }
    }
}
