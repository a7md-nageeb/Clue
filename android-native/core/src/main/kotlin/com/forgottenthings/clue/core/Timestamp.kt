package com.forgottenthings.clue.core

import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneOffset
import java.time.format.DateTimeFormatter
import kotlin.math.roundToLong

/** The server sent something this client can't use. */
class SyncFormatException(message: String) : Exception(message)

/** Timestamp conversions shared by storage and the wire format. */
object Timestamp {
    private val formatter = DateTimeFormatter.ofPattern("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'").withZone(ZoneOffset.UTC)

    private val pattern = Regex(
        """^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2}):(\d{2})(?:\.(\d+))?(Z|z|[+-]\d{2}(?::?\d{2})?)?$"""
    )

    /** `2026-11-22T12:00:00.000Z` */
    fun format(millis: Long): String = formatter.format(Instant.ofEpochMilli(millis))

    /**
     * Parses the ISO-8601 forms Postgres and clients produce: `T` or space,
     * any number of fraction digits, and `Z`, `+hh`, `+hhmm` or `+hh:mm`.
     * A timestamp without an offset is read as UTC. Returns milliseconds,
     * rounded to the nearest one.
     */
    fun parse(text: String): Long {
        val match = pattern.matchEntire(text) ?: throw SyncFormatException("Bad timestamp")
        val g = match.groupValues
        val base = try {
            LocalDateTime.of(g[1].toInt(), g[2].toInt(), g[3].toInt(), g[4].toInt(), g[5].toInt(), g[6].toInt())
                .toEpochSecond(ZoneOffset.UTC)
        } catch (_: Exception) {
            throw SyncFormatException("Bad timestamp")
        }
        val fraction = if (g[7].isEmpty()) 0.0 else "0.${g[7]}".toDouble()
        var offsetSeconds = 0L
        val zone = g[8]
        if (zone.isNotEmpty() && zone != "Z" && zone != "z") {
            val sign = if (zone.startsWith("-")) -1 else 1
            val digits = zone.drop(1).filter(Char::isDigit)
            val hours = digits.take(2).toLongOrNull() ?: 0
            val minutes = if (digits.length >= 4) digits.takeLast(2).toLongOrNull() ?: 0 else 0
            offsetSeconds = sign * (hours * 3600 + minutes * 60)
        }
        return ((base - offsetSeconds + fraction) * 1000).roundToLong()
    }
}
