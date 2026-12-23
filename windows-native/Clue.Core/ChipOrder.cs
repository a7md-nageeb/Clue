namespace Clue.Core;

public static class ChipOrder
{
    public static List<CategoryCount> Apply(IReadOnlyList<string> order, IReadOnlyList<CategoryCount> counts)
    {
        var rank = new Dictionary<string, int>();
        for (var i = 0; i < order.Count; i++)
            rank.TryAdd(IconRenames.Current(order[i]), i);
        return counts.OrderBy(c => c, Comparer<CategoryCount>.Create((a, b) =>
        {
            var hasX = rank.TryGetValue(a.Category, out var x);
            var hasY = rank.TryGetValue(b.Category, out var y);
            if (hasX && hasY) return x.CompareTo(y);
            if (hasX) return -1;
            if (hasY) return 1;
            return string.CompareOrdinal(a.Category, b.Category);
        })).ToList();
    }

    public static List<string> Merge(IReadOnlyList<string> visible, IReadOnlyList<string> saved)
    {
        var shown = visible.ToHashSet();
        var queue = new Queue<string>(visible);
        var result = new List<string>();
        var seen = new HashSet<string>();
        foreach (var raw in saved)
        {
            var id = IconRenames.Current(raw);
            if (!seen.Add(id)) continue;
            if (shown.Contains(id))
            {
                if (queue.Count == 0) continue;
                var next = queue.Dequeue();
                result.Add(next);
                seen.Add(next);
            }
            else
            {
                result.Add(id);
            }
            seen.Add(id);
        }
        foreach (var id in queue)
            if (seen.Add(id)) result.Add(id);
        return result;
    }
}

public sealed record SavedChipOrder
{
    public IReadOnlyList<string> Order { get; init; } = [];
    public long UpdatedAt { get; init; }
    public bool Pending { get; init; }
}
