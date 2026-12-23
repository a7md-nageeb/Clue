using System.Text.RegularExpressions;

namespace Clue.Core;

public static class WebLink
{
    private static readonly Regex Full = new(@"https?://[^\s<>""'،؛]+", RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);
    private const string Endings =
        "com|net|org|edu|gov|int|io|app|dev|co|me|gl|ly|be|ai|tv|cc|gg|so|sh|to|fm|im|is|it|" +
        "us|uk|ca|au|nz|ie|de|fr|es|pt|nl|ch|at|se|no|dk|fi|pl|cz|gr|ro|hu|ru|ua|tr|il|in|pk|bd|lk|cn|jp|kr|hk|tw|sg|my|id|th|vn|ph|" +
        "br|mx|ar|cl|eg|sa|ae|kw|qa|bh|om|jo|lb|iq|sy|ye|sd|ma|dz|tn|za|ng|ke|eu|" +
        "info|biz|xyz|online|store|shop|site|website|tech|cloud|blog|page|link|live|news|design|studio|agency|space|world|today|email|games|club|pro|one";
    private static readonly Regex Bare = new(
        $@"(?<![\p{{L}}\p{{N}}@._/\-])(?:[a-z0-9](?:[a-z0-9\-]{{0,61}}[a-z0-9])?\.)+(?:{Endings})(?![\p{{L}}\p{{N}}\-@]|\.[\p{{L}}\p{{N}}])(?::\d{{2,5}})?(?:[/?#][^\s<>""'،؛]*)?",
        RegexOptions.IgnoreCase | RegexOptions.CultureInvariant);

    public static string? First(string text)
    {
        if (!text.Contains('.') && !text.Contains("://")) return null;
        var full = Full.Match(text);
        var bare = Bare.Match(text);
        Match found;
        bool isFull;
        if (!full.Success)
        {
            if (!bare.Success) return null;
            found = bare;
            isFull = false;
        }
        else if (!bare.Success || full.Index <= bare.Index)
        {
            found = full;
            isFull = true;
        }
        else
        {
            found = bare;
            isFull = false;
        }
        var link = Trimmed(found.Value);
        if (isFull) return link[(link.IndexOf("://", StringComparison.Ordinal) + 3)..].Length > 0 ? link : null;
        return "https://" + link;
    }

    private static string Trimmed(string link)
    {
        var text = link;
        while (text.Length > 0)
        {
            var last = text[^1];
            var stray = ".,;:!?…*_".Contains(last)
                || (last == ')' && text.Count(c => c == '(') < text.Count(c => c == ')'))
                || (last == ']' && !text.Contains('['));
            if (!stray) break;
            text = text[..^1];
        }
        return text;
    }
}
