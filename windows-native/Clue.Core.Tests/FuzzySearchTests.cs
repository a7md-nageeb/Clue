using Clue.Core;

namespace Clue.Core.Tests;

public class FuzzySearchTests
{
    private const long Now = 1_795_348_800_000L;

    private static Item Note(string title, string content, string? icon = null) => new()
    {
        UserId = null, Title = title, Content = content, Icon = icon,
        CreatedAt = Now, UpdatedAt = Now, SyncStatus = ItemSyncStatus.PendingInsert,
    };

    private readonly List<Item> notes =
    [
        Note("Wi-Fi password", "sunny-garden-42", "wifi"),
        Note("Parking spot", "Level B2, row 14", "car"),
        Note("Hotel room", "412", "bed"),
        Note("", "Café on Rue Cler"),
        Note("Passport number", "A18422", "person-square"),
    ];

    private static string Label(Item item) => item.Title.Length == 0 ? item.Content : item.Title;
    private List<string> Titles(string query) => FuzzySearch.Filter(notes, query).Select(Label).ToList();

    [Fact] public void EmptyQueryKeepsEverythingInOrder() => Assert.Equal(notes.Select(Label), Titles("  "));

    [Fact]
    public void MatchesInsideWordsAndIgnoresCase()
    {
        Assert.Equal(["Wi-Fi password", "Passport number"], Titles("PASS"));
        Assert.Equal(["Wi-Fi password"], Titles("garden"));
    }

    [Fact] public void IgnoresAccents() => Assert.Equal(["Café on Rue Cler"], Titles("cafe"));

    [Fact]
    public void ForgivesTypos()
    {
        Assert.Equal(["Parking spot"], Titles("parkng"));
        Assert.Equal(["Hotel room"], Titles("hotle"));
        Assert.Equal(["Passport number"], Titles("pasport"));
    }

    [Fact] public void MatchesLettersInOrder() => Assert.Equal(["Wi-Fi password"], Titles("wfpss"));

    [Fact]
    public void EveryWordHasToMatch()
    {
        Assert.Equal(["Parking spot"], Titles("parking 14"));
        Assert.Empty(Titles("parking 99"));
    }

    [Fact] public void SearchesTheCategory() => Assert.Equal(["Parking spot"], Titles("car"));

    [Fact]
    public void ShortWordsDoNotMatchLoosely()
    {
        Assert.Empty(Titles("zq"));
        Assert.Empty(Titles("xyz"));
    }

    [Fact]
    public void TitleMatchesRankAboveContentMatches()
    {
        var list = new[] { Note("Gym locker", "code 4471"), Note("Locker code", "4471") };
        Assert.Equal(["Locker code", "Gym locker"], FuzzySearch.Filter(list, "code").Select(i => i.Title));
    }

    [Fact]
    public void EditDistanceCountsSwapsAsOneEdit()
    {
        Assert.Equal(1, FuzzySearch.EditDistance("hotle", "hotel"));
        Assert.Equal(3, FuzzySearch.EditDistance("kitten", "sitting"));
    }
}
