// Generated from docs/native-migration/icon-search-cases.json by generate_icon_tags.py. Do not edit.
namespace Clue.Core.Tests;

internal static class IconSearchCases
{
    /// <summary>A search and the icon it should find among the first 5 results.</summary>
    public static readonly (string Query, string Icon)[] Searches =
    [
        ("groceries", "shopping-cart"),
        ("internet", "wifi"),
        ("wifi", "wifi"),
        ("flight", "plane"),
        ("ice cream", "ice-cream"),
        ("door code", "key"),
        ("parking", "car"),
        ("hotel", "bed"),
        ("bank card", "credit-card"),
        ("password", "lock-locked"),
        ("passport", "passport"),
        ("blood type", "droplet"),
        ("luggage", "suitcase"),
        ("spotify", "logo-spotify"),
        ("home address", "home"),
        ("shopping cart", "shopping-cart"),
        ("credt card", "credit-card"),
        ("car", "car"),
        ("pin code", "lock-locked"),
        ("birthday", "cake"),
        ("coffee order", "coffee-cup"),
        ("doctor", "cross-medical"),
        ("gym", "weight"),
        ("pet", "paw-print"),
        ("phone number", "phone"),
        ("email", "envelope"),
        ("train ticket", "train"),
        ("gift ideas", "gift"),
        ("salary", "banknote"),
        ("allergy", "peanut"),
        ("spanner", "wrench"),
    ];

    /// <summary>A note's title and text, and an icon among its first 3 suggestions.</summary>
    public static readonly (string Title, string Content, string Icon)[] Suggestions =
    [
        ("Wi-Fi password", "sunny-garden-42", "wifi"),
        ("Flight to Dubai", "EK 202, seat 14A", "plane"),
        ("Parking spot", "Level B2", "car"),
        ("Hotel room", "412", "bed"),
        ("Car insurance", "Policy 88231", "car"),
    ];
}
