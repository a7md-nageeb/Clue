using System.Text;
using System.Text.RegularExpressions;

namespace Clue.Core;

public sealed record IconEntry(string Id, string Name, IReadOnlyList<string> Tags, IReadOnlyList<string>? Keywords = null)
{
    public IReadOnlyList<string> KeywordList => Keywords ?? [];
}

public static class IconSearch
{
    private static readonly HashSet<string> StopWords =
    [
        "the", "and", "for", "with", "from", "this", "that", "are", "was", "you", "your", "our", "his", "her",
        "its", "not", "but", "all", "any", "can", "has", "have", "had", "will", "just", "into", "about",
        "what", "when", "where", "who", "how", "out", "off", "too", "very", "also", "than", "then",
        "there", "here", "they", "them", "their", "were", "been", "being", "one", "two", "new", "old",
        "get", "got", "use", "used", "need", "note", "notes", "number", "code", "info",
    ];

    private static readonly Dictionary<string, string> Names = new();
    private static (IReadOnlyList<IconEntry> List, List<Prepared> Items)? cache;

    public static List<string> Search(string query, IReadOnlyList<IconEntry>? entries = null)
    {
        entries ??= IconTags.PickerEntries;
        var words = FuzzySearch.Tokens(query);
        if (words.Count == 0) return [];
        var prepared = PreparedFor(entries);
        var phrase = string.Join(" ", words);
        var scored = new List<(int Index, double Score)>();
        for (var index = 0; index < prepared.Count; index++)
        {
            var entry = prepared[index];
            var total = entry.PlainName == phrase || entry.IdWords == phrase ? 30.0 : 0.0;
            var matched = true;
            foreach (var word in words)
            {
                var best = entry.Score(word);
                if (best <= 0) { matched = false; break; }
                total += best;
            }
            if (matched) scored.Add((index, total * (entry.IsVariant ? 0.97 : 1.0)));
        }
        return scored.OrderByDescending(s => s.Score).ThenBy(s => s.Index).Select(s => prepared[s.Index].Id).ToList();
    }

    public static List<string> Suggestions(string title, string content, int limit = 8, IReadOnlyList<IconEntry>? entries = null)
    {
        entries ??= IconTags.PickerEntries;
        var titleWords = NoteWords(title);
        var contentWords = NoteWords(content).Where(w => !titleWords.Contains(w)).ToList();
        if (titleWords.Count == 0 && contentWords.Count == 0) return [];
        var words = titleWords.Select(w => (w, 2.0)).Concat(contentWords.Take(40).Select(w => (w, 1.0))).ToList();
        var prepared = PreparedFor(entries);
        var scored = new List<(int Index, double Score)>();
        for (var index = 0; index < prepared.Count; index++)
        {
            var entry = prepared[index];
            if (entry.IsVariant) continue;
            var total = 0.0;
            foreach (var (word, weight) in words)
            {
                var best = entry.Score(word, keywords: false);
                if (best >= 50) total += best * weight;
            }
            if (total > 0) scored.Add((index, total));
        }
        return scored.OrderByDescending(s => s.Score).ThenBy(s => s.Index).Take(limit).Select(s => prepared[s.Index].Id).ToList();
    }

    public static string NameOf(string id)
    {
        if (Names.Count == 0)
            foreach (var entry in IconTags.Entries) Names[entry.Id] = entry.Name;
        if (Names.TryGetValue(id, out var name)) return name;
        var words = WordsOfId(id);
        return words.Length == 0 ? words : char.ToUpperInvariant(words[0]) + words[1..];
    }

    public static string WordsOfId(string id)
    {
        var baseId = id.EndsWith("-alt1", StringComparison.Ordinal) ? id[..^5]
            : id.EndsWith("-alt2", StringComparison.Ordinal) ? id[..^5] : id;
        var output = new StringBuilder();
        char? previous = null;
        foreach (var character in baseId)
        {
            if (character is '-' or '_') output.Append(' ');
            else if (char.IsUpper(character) && previous is { } p && (char.IsLower(p) || char.IsDigit(p)))
                output.Append(' ').Append(character);
            else if (char.IsDigit(character) && previous is { } q && char.IsLetter(q))
                output.Append(' ').Append(character);
            else output.Append(character);
            previous = character;
        }
        return string.Join(" ", output.ToString().ToLowerInvariant().Split(' ', StringSplitOptions.RemoveEmptyEntries));
    }

    internal static List<string> NoteWords(string text) =>
        FuzzySearch.Tokens(new string(text.Select(c => char.IsLetterOrDigit(c) ? c : ' ').ToArray()))
            .Where(w => w.Length >= 3 && !w.All(char.IsDigit) && !StopWords.Contains(w))
            .Distinct()
            .ToList();

    private static HashSet<string> WordSet(string text) =>
        Regex.Split(text, @"[^\p{L}\p{N}]+").Where(w => w.Length > 0).ToHashSet();

    private static List<Prepared> PreparedFor(IReadOnlyList<IconEntry> entries)
    {
        if (cache is { } hit && ReferenceEquals(hit.List, entries)) return hit.Items;
        var items = entries.Select(entry =>
        {
            var name = FuzzySearch.Normalize(entry.Name);
            var idWords = FuzzySearch.Normalize(WordsOfId(entry.Id));
            var tags = FuzzySearch.Normalize(string.Join(", ", entry.Tags));
            return new Prepared(
                entry.Id, name, idWords, tags,
                FuzzySearch.Normalize(string.Join(", ", entry.KeywordList)),
                entry.Id.EndsWith("-alt1") || entry.Id.EndsWith("-alt2") || entry.Name.EndsWith("(alt)"),
                WordSet(name).Concat(WordSet(idWords)).ToHashSet(),
                WordSet(tags),
                string.Join(" ", Regex.Split(name, @"[^\p{L}\p{N}]+").Where(w => w.Length > 0)));
        }).ToList();
        cache = (entries, items);
        return items;
    }

    private sealed record Prepared(
        string Id, string Name, string IdWords, string Tags, string Keywords, bool IsVariant,
        HashSet<string> NameWords, HashSet<string> TagWords, string PlainName)
    {
        public double Score(string word, bool keywords = true)
        {
            var best = Math.Max(
                Math.Max(FuzzySearch.WordScore(word, Name), FuzzySearch.WordScore(word, IdWords)),
                Math.Max(FuzzySearch.WordScore(word, Tags) * 0.85, keywords ? FuzzySearch.WordScore(word, Keywords) * 0.7 : 0));
            if (best <= 0) return 0;
            return best + (NameWords.Contains(word) ? 20 : TagWords.Contains(word) ? 10 : 0);
        }
    }
}
