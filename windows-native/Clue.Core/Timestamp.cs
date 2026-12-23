using System.Globalization;
using System.Text.RegularExpressions;

namespace Clue.Core;

/// <summary>Timestamp conversions shared by storage and the wire format.</summary>
public static class Timestamp
{
    private static readonly Regex Pattern = new(
        @"^(\d{4})-(\d{2})-(\d{2})[T ](\d{2}):(\d{2}):(\d{2})(?:\.(\d+))?(Z|z|[+-]\d{2}(?::?\d{2})?)?$",
        RegexOptions.CultureInvariant | RegexOptions.Compiled);

    /// <summary>`2026-11-22T12:00:00.000Z`</summary>
    public static string Format(long millis) =>
        DateTimeOffset.FromUnixTimeMilliseconds(millis).UtcDateTime
            .ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'", CultureInfo.InvariantCulture);

    /// <summary>
    /// Parses the ISO-8601 forms Postgres and clients produce: `T` or space,
    /// any number of fraction digits, and `Z`, `+hh`, `+hhmm` or `+hh:mm`.
    /// A timestamp without an offset is read as UTC. Returns milliseconds,
    /// rounded to the nearest one.
    /// </summary>
    public static long Parse(string text)
    {
        var match = Pattern.Match(text);
        if (!match.Success) throw new SyncFormatException("Bad timestamp");
        DateTime local;
        try
        {
            local = new DateTime(
                int.Parse(match.Groups[1].Value, CultureInfo.InvariantCulture),
                int.Parse(match.Groups[2].Value, CultureInfo.InvariantCulture),
                int.Parse(match.Groups[3].Value, CultureInfo.InvariantCulture),
                int.Parse(match.Groups[4].Value, CultureInfo.InvariantCulture),
                int.Parse(match.Groups[5].Value, CultureInfo.InvariantCulture),
                int.Parse(match.Groups[6].Value, CultureInfo.InvariantCulture),
                DateTimeKind.Utc);
        }
        catch (Exception)
        {
            throw new SyncFormatException("Bad timestamp");
        }

        var fraction = match.Groups[7].Success && match.Groups[7].Value.Length > 0
            ? double.Parse("0." + match.Groups[7].Value, CultureInfo.InvariantCulture)
            : 0.0;
        var offsetSeconds = 0L;
        var zone = match.Groups[8].Success ? match.Groups[8].Value : "";
        if (zone.Length > 0 && zone is not "Z" and not "z")
        {
            var sign = zone.StartsWith('-') ? -1 : 1;
            var digits = new string(zone.Skip(1).Where(char.IsDigit).ToArray());
            var hours = digits.Length >= 2 ? long.Parse(digits[..2], CultureInfo.InvariantCulture) : 0;
            var minutes = digits.Length >= 4 ? long.Parse(digits[^2..], CultureInfo.InvariantCulture) : 0;
            offsetSeconds = sign * (hours * 3600 + minutes * 60);
        }

        var epoch = new DateTimeOffset(local).ToUnixTimeSeconds();
        return (long)Math.Round((epoch - offsetSeconds + fraction) * 1000);
    }
}
