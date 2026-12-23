namespace Clue.Core;

/// <summary>
/// A note's icon color. See docs/native-migration/icon-colors.md.
/// Grey is the default and is stored as null.
/// </summary>
public enum IconColor
{
    Grey,
    Blue,
    Red,
    Yellow,
    Green,
    Purple,
}

public static class IconColors
{
    public static readonly IconColor[] Choices =
        [IconColor.Blue, IconColor.Red, IconColor.Yellow, IconColor.Green, IconColor.Purple];

    public static string Raw(this IconColor color) => color switch
    {
        IconColor.Blue => "blue",
        IconColor.Red => "red",
        IconColor.Yellow => "yellow",
        IconColor.Green => "green",
        IconColor.Purple => "purple",
        _ => "grey",
    };

    /// <summary>The value saved in `icon_color`: null for grey.</summary>
    public static string? Stored(this IconColor color) => color == IconColor.Grey ? null : color.Raw();

    public static string Label(this IconColor color) =>
        color == IconColor.Grey ? "Default" : char.ToUpperInvariant(color.Raw()[0]) + color.Raw()[1..];

    /// <summary>SQL matching notes of this color; grey includes unknown values.</summary>
    internal static string SqlFilter(this IconColor color) =>
        color == IconColor.Grey
            ? "(icon_color IS NULL OR icon_color NOT IN ('blue', 'red', 'yellow', 'green', 'purple'))"
            : $"icon_color = '{color.Raw()}'";

    /// <summary>Unknown values and null read as grey.</summary>
    public static IconColor FromStored(string? stored) => stored switch
    {
        "blue" => IconColor.Blue,
        "red" => IconColor.Red,
        "yellow" => IconColor.Yellow,
        "green" => IconColor.Green,
        "purple" => IconColor.Purple,
        _ => IconColor.Grey,
    };
}
