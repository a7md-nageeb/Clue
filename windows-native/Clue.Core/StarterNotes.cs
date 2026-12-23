namespace Clue.Core;

public static class StarterNotes
{
    public sealed record Note(string Title, string Content, string Icon, IconColor Color);

    public static readonly Note[] Notes =
    [
        new("WiFi Password", "", "wifi", IconColor.Blue),
        new("Membership Number", "", "wallet", IconColor.Green),
        new("Parking Spot", "", "car", IconColor.Yellow),
    ];

    public static bool IsUntouched(Item item) =>
        Notes.Any(n => n.Title == item.Title && n.Content == item.Content && n.Icon == item.Icon);
}
