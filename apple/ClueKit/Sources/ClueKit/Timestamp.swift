import Foundation

/// Timestamp conversions shared by storage and the wire format.
public enum Timestamp {
    /// Milliseconds since 1970, rounded to the nearest millisecond.
    public static func millis(_ date: Date) -> Int64 {
        Int64((date.timeIntervalSince1970 * 1000).rounded())
    }

    public static func date(millis: Int64) -> Date {
        Date(timeIntervalSince1970: Double(millis) / 1000)
    }

    public static func normalized(_ date: Date) -> Date {
        self.date(millis: millis(date))
    }

    /// `2026-11-22T12:00:00.000Z`
    public static func format(_ date: Date) -> String {
        date.formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true))
    }

    /// Parses the ISO-8601 forms Postgres and clients produce: `T` or space,
    /// any number of fraction digits, and `Z`, `+hh`, `+hhmm` or `+hh:mm`.
    /// A timestamp without an offset is read as UTC.
    public static func parse(_ text: String) throws -> Date {
        let pattern = /^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2}):(\d{2})(?:\.(\d+))?(Z|z|[+-]\d{2}(?::?\d{2})?)?$/
        guard let match = text.wholeMatch(of: pattern) else {
            throw SyncError.format("Bad timestamp")
        }
        var components = DateComponents()
        components.year = Int(match.1)
        components.month = Int(match.2)
        components.day = Int(match.3)
        components.hour = Int(match.4)
        components.minute = Int(match.5)
        components.second = Int(match.6)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        guard let base = calendar.date(from: components) else {
            throw SyncError.format("Bad timestamp")
        }

        var fraction = 0.0
        if let digits = match.7 {
            fraction = Double("0." + digits) ?? 0
        }

        var offsetSeconds = 0
        if let zone = match.8, zone != "Z", zone != "z" {
            let sign = zone.hasPrefix("-") ? -1 : 1
            let digits = zone.dropFirst().filter(\.isNumber)
            let hours = Int(digits.prefix(2)) ?? 0
            let minutes = digits.count >= 4 ? Int(digits.suffix(2)) ?? 0 : 0
            offsetSeconds = sign * (hours * 3600 + minutes * 60)
        }

        return base.addingTimeInterval(fraction - Double(offsetSeconds))
    }
}

public enum SyncError: Error, Equatable, Sendable {
    /// The server sent something this client can't use.
    case format(String)
}
