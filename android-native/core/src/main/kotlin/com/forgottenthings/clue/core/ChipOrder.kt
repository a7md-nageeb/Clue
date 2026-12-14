package com.forgottenthings.clue.core

/**
 * The user's order for the home screen's icon chips, synced with the
 * account. A list of icon ids: chips in it come first, in that order, and
 * any others follow alphabetically. Ids of chips with no clues right now
 * stay in the list, so a chip comes back in the same place. Same as
 * ChipOrder.swift.
 */
object ChipOrder {
    /** [counts] in the saved order. */
    fun apply(order: List<String>, counts: List<CategoryCount>): List<CategoryCount> {
        val rank = HashMap<String, Int>()
        order.forEachIndexed { index, id -> rank.putIfAbsent(IconRenames.current(id), index) }
        return counts.sortedWith { a, b ->
            val x = rank[a.category]
            val y = rank[b.category]
            when {
                x != null && y != null -> x.compareTo(y)
                x != null -> -1
                y != null -> 1
                else -> a.category.compareTo(b.category)
            }
        }
    }

    /** The saved order once the visible chips are rearranged to [visible]. Hidden chips keep their slots; chips new to the list go last. */
    fun merge(visible: List<String>, saved: List<String>): List<String> {
        val shown = visible.toSet()
        val queue = ArrayDeque(visible)
        val result = mutableListOf<String>()
        val seen = HashSet<String>()
        for (id in saved.map(IconRenames::current)) {
            if (id in seen) continue
            if (id in shown) {
                val next = queue.removeFirstOrNull() ?: continue
                result += next
                seen += next
            } else {
                result += id
            }
            seen += id
        }
        for (id in queue) if (seen.add(id)) result += id
        return result
    }
}

/** The chip order as one device holds it. [updatedAt] is when this device last changed it, in ms; [pending] means not yet on the server. */
data class SavedChipOrder(
    val order: List<String> = emptyList(),
    val updatedAt: Long = 0,
    val pending: Boolean = false,
)
