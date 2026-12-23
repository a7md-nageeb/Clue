using System.Text.Json;
using System.Text.Json.Nodes;

namespace Clue.Core;

internal static class JsonUtil
{
    public static JsonObject Object(JsonNode? node) =>
        node as JsonObject ?? throw new JsonException("Expected an object");

    public static string String(this JsonObject o, string key)
    {
        if (!o.TryGetPropertyValue(key, out var value) || value is null)
            throw new JsonException($"Missing {key}");
        if (value is JsonValue v && v.TryGetValue<string>(out var text)) return text;
        throw new JsonException($"Expected a string for {key}");
    }

    public static string? OptionalString(this JsonObject o, string key)
    {
        if (!o.TryGetPropertyValue(key, out var value) || value is null) return null;
        return o.String(key);
    }

    public static bool Bool(this JsonObject o, string key)
    {
        if (!o.TryGetPropertyValue(key, out var value) || value is null)
            throw new JsonException($"Missing {key}");
        if (value is JsonValue v && v.TryGetValue<bool>(out var flag)) return flag;
        throw new JsonException($"Expected a bool for {key}");
    }

    public static long Long(this JsonObject o, string key)
    {
        if (!o.TryGetPropertyValue(key, out var value) || value is null)
            throw new JsonException($"Missing {key}");
        if (value is JsonValue v)
        {
            if (v.TryGetValue<long>(out var n)) return n;
            if (v.TryGetValue<int>(out var i)) return i;
            if (v.TryGetValue<double>(out var d) && d == Math.Truncate(d)) return (long)d;
        }
        throw new JsonException($"Expected a number for {key}");
    }

    public static long? OptionalLong(this JsonObject o, string key)
    {
        if (!o.TryGetPropertyValue(key, out var value) || value is null) return null;
        return o.Long(key);
    }

    public static JsonObject ParseObject(string text) =>
        JsonNode.Parse(text) as JsonObject ?? throw new JsonException("Expected an object");
}
