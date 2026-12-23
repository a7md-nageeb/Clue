using System.Globalization;
using System.Text;
using System.Text.RegularExpressions;

namespace Clue.Core;

public static class FuzzySearch
{
    public static List<Item> Filter(IReadOnlyList<Item> items, string query)
    {
        var words = Tokens(query);
        if (words.Count == 0) return items.ToList();
        return items.Select((item, index) => (index, score: Score(words, item.Title, item.Content, item.Category), item))
            .Where(x => x.score is not null)
            .OrderByDescending(x => x.score)
            .ThenBy(x => x.index)
            .Select(x => x.item)
            .ToList();
    }

    internal static double? Score(IReadOnlyList<string> words, string title, string content, string category)
    {
        (string text, double weight)[] fields =
        [
            (Normalize(title), 1.0),
            (Normalize(content), 0.8),
            (Normalize(category.Replace('-', ' ')), 0.6),
        ];
        var total = 0.0;
        foreach (var word in words)
        {
            var best = fields.Max(f => WordScore(word, f.text) * f.weight);
            if (best <= 0) return null;
            total += best;
        }
        return total;
    }

    internal static List<string> Tokens(string query) =>
        Normalize(query).Split((char[]?)null, StringSplitOptions.RemoveEmptyEntries).ToList();

    internal static string Normalize(string text)
    {
        var formD = text.Normalize(NormalizationForm.FormD);
        var stripped = new string(formD.Where(c => CharUnicodeInfo.GetUnicodeCategory(c) != UnicodeCategory.NonSpacingMark).ToArray());
        return stripped.ToLowerInvariant();
    }

    internal static double WordScore(string word, string text)
    {
        if (word.Length == 0 || text.Length == 0) return 0;
        if (Find(word, text) is { } start) return IsWordStart(text, start) ? 100 : 80;
        if (word.Length < 3) return 0;
        var allowed = word.Length >= 8 ? 2 : word.Length >= 4 ? 1 : 0;
        if (allowed > 0)
        {
            var best = int.MaxValue;
            for (var startAt = 0; startAt < text.Length; startAt++)
            {
                if (text[startAt] != word[0] || !IsWordStart(text, startAt)) continue;
                for (var length = Math.Max(1, word.Length - allowed); length <= word.Length + allowed; length++)
                {
                    if (startAt + length > text.Length) break;
                    best = Math.Min(best, EditDistance(word, text.Substring(startAt, length)));
                }
            }
            if (best <= allowed) return 60 - best * 10;
        }
        if (ShortestSpan(word, text) is { } span)
        {
            var tightness = (double)word.Length / span;
            if (tightness >= 0.5) return 20 + 20 * tightness;
        }
        return 0;
    }

    private static bool IsWordStart(string text, int index) =>
        index == 0 || !char.IsLetterOrDigit(text[index - 1]);

    private static int? Find(string word, string text)
    {
        int? found = null;
        var start = text.IndexOf(word, StringComparison.Ordinal);
        while (start >= 0)
        {
            if (IsWordStart(text, start)) return start;
            found ??= start;
            start = text.IndexOf(word, start + 1, StringComparison.Ordinal);
        }
        return found;
    }

    private static int? ShortestSpan(string word, string text)
    {
        int? best = null;
        for (var start = 0; start < text.Length; start++)
        {
            if (text[start] != word[0]) continue;
            var w = 1;
            var i = start + 1;
            while (w < word.Length && i < text.Length)
            {
                if (text[i] == word[w]) w++;
                i++;
            }
            if (w == word.Length) best = Math.Min(best ?? int.MaxValue, i - start);
        }
        return best;
    }

    internal static int EditDistance(string a, string b)
    {
        if (a.Length == 0) return b.Length;
        if (b.Length == 0) return a.Length;
        var d = new int[a.Length + 1, b.Length + 1];
        for (var i = 0; i <= a.Length; i++) d[i, 0] = i;
        for (var j = 0; j <= b.Length; j++) d[0, j] = j;
        for (var i = 1; i <= a.Length; i++)
        {
            for (var j = 1; j <= b.Length; j++)
            {
                var cost = a[i - 1] == b[j - 1] ? 0 : 1;
                d[i, j] = Math.Min(Math.Min(d[i - 1, j] + 1, d[i, j - 1] + 1), d[i - 1, j - 1] + cost);
                if (i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1])
                    d[i, j] = Math.Min(d[i, j], d[i - 2, j - 2] + 1);
            }
        }
        return d[a.Length, b.Length];
    }
}
