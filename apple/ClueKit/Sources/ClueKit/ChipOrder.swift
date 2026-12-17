import Foundation

/// The user's order for the home screen's icon chips, synced with the
/// account. A list of icon ids: chips in it come first, in that order, and
/// any others follow alphabetically. Ids of chips with no clues right now
/// stay in the list, so a chip comes back in the same place.
public enum ChipOrder {
    /// `counts` in the saved order.
    public static func apply(_ order: [String], to counts: [CategoryCount]) -> [CategoryCount] {
        var rank: [String: Int] = [:]
        for (index, id) in order.enumerated() where rank[IconRenames.current(id)] == nil {
            rank[IconRenames.current(id)] = index
        }
        return counts.sorted { a, b in
            switch (rank[a.category], rank[b.category]) {
            case let (x?, y?): x < y
            case (.some, nil): true
            case (nil, .some): false
            case (nil, nil): a.category < b.category
            }
        }
    }

    /// The saved order once the visible chips are rearranged to `visible`.
    /// Hidden chips keep their slots; chips new to the list go last.
    public static func merge(visible: [String], into saved: [String]) -> [String] {
        let shown = Set(visible)
        var queue = visible[...]
        var result: [String] = []
        var seen = Set<String>()
        for id in saved.map(IconRenames.current) where !seen.contains(id) {
            if shown.contains(id) {
                guard let next = queue.popFirst() else { continue }
                result.append(next)
                seen.insert(next)
            } else {
                result.append(id)
            }
            seen.insert(id)
        }
        for id in queue where !seen.contains(id) {
            result.append(id)
            seen.insert(id)
        }
        return result
    }
}

/// The chip order as one device holds it.
public struct SavedChipOrder: Codable, Sendable, Equatable {
    public var order: [String]
    /// When this device last changed it, in ms; the newest change wins.
    public var updatedAt: Int64
    /// Changed here and not yet on the server.
    public var pending: Bool

    public init(order: [String] = [], updatedAt: Int64 = 0, pending: Bool = false) {
        self.order = order
        self.updatedAt = updatedAt
        self.pending = pending
    }
}
