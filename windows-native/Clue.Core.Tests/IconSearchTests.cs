using Clue.Core;

namespace Clue.Core.Tests;

public class IconSearchTests
{
    [Fact]
    public void FindsTheIcon()
    {
        var misses = IconSearchCases.Searches.Select(pair =>
        {
            var top = IconSearch.Search(pair.Query).Take(5).ToList();
            return top.Contains(pair.Icon) ? null : $"{pair.Query} → {string.Join(", ", top)}";
        }).Where(m => m is not null).ToList();
        Assert.Empty(misses);
    }

    [Fact]
    public void ExactNamesComeFirst()
    {
        Assert.Equal("car", IconSearch.Search("car")[0]);
        Assert.Equal("wifi", IconSearch.Search("wifi")[0]);
    }

    [Fact]
    public void VariantsFollowTheirMainIcon()
    {
        var results = IconSearch.Search("fish", IconTags.Entries);
        Assert.True(results.IndexOf("fish") < results.IndexOf("fish-diagonal"));
    }

    [Fact] public void EmptyQueryFindsNothing() => Assert.Empty(IconSearch.Search("   "));

    [Fact]
    public void EveryCatalogIconHasTags()
    {
        Assert.Equal(760, IconTags.Entries.Length);
        Assert.All(IconTags.Entries, e =>
        {
            Assert.NotEmpty(e.Name);
            Assert.NotEmpty(e.Tags);
        });
    }

    [Fact]
    public void SplitsCodeNames()
    {
        Assert.Equal("shopping cart", IconSearch.WordsOfId("shoppingCart"));
        Assert.Equal("fish", IconSearch.WordsOfId("fish-alt2"));
        Assert.Equal("gift", IconSearch.WordsOfId("gift-alt1"));
        Assert.Equal("shopping cart", IconSearch.WordsOfId("shopping-cart"));
        Assert.Equal("battery 25%", IconSearch.WordsOfId("battery-25%"));
        Assert.Equal("tower big ben", IconSearch.WordsOfId("tower-bigBen"));
    }

    [Fact]
    public void SuggestsIconsFromTheNote()
    {
        var misses = IconSearchCases.Suggestions.Select(s =>
        {
            var top = IconSearch.Suggestions(s.Title, s.Content).Take(3).ToList();
            return top.Contains(s.Icon) ? null : $"{s.Title} → {string.Join(", ", top)}";
        }).Where(m => m is not null).ToList();
        Assert.Empty(misses);
    }

    [Fact]
    public void EveryIconIsInOneGroup()
    {
        Assert.Equal(14, IconTags.Groups.Length);
        var grouped = IconTags.Groups.SelectMany(g => g.Icons).ToList();
        Assert.Equal(grouped.Count, grouped.ToHashSet().Count);
        Assert.Equal(IconTags.PickerEntries.Select(e => e.Id).ToHashSet(), grouped.ToHashSet());
        Assert.DoesNotContain(grouped, id => IconTags.Hidden.Contains(id));
    }

    [Fact] public void NamesIcons() => Assert.Equal("Shopping cart", IconSearch.NameOf("shopping-cart"));

    [Fact]
    public void OldIconNamesDrawTheirNewIcon()
    {
        Assert.Equal("shopping-cart", IconRenames.Current("shoppingCart"));
        Assert.Equal("magnifying-glass", IconRenames.Current("search"));
        Assert.Equal("car", IconRenames.Current("car"));
        Assert.Equal(new HashSet<string> { "chat-bubbles", "messages", "politics-debate" }, IconRenames.Names("chat-bubbles").ToHashSet());
    }

    [Fact]
    public void NoSuggestionsForEmptyOrCommonWords()
    {
        Assert.Empty(IconSearch.Suggestions("", ""));
        Assert.Empty(IconSearch.Suggestions("the and for", "123 456"));
    }
}
