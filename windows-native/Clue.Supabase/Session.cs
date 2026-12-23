using System.Text.Json;
using System.Text.Json.Nodes;

namespace Clue.Supabase;

public sealed record Session(
    string AccessToken,
    string RefreshToken,
    string UserId,
    string? Email,
    long ExpiresAt);

public interface ISessionStore
{
    Task SaveAsync(Session session, CancellationToken cancellationToken = default);
    Task<Session?> LoadAsync(CancellationToken cancellationToken = default);
    Task ClearAsync(CancellationToken cancellationToken = default);
}

public sealed class MemorySessionStore : ISessionStore
{
    private Session? session;
    public Task SaveAsync(Session value, CancellationToken cancellationToken = default)
    {
        session = value;
        return Task.CompletedTask;
    }
    public Task<Session?> LoadAsync(CancellationToken cancellationToken = default) => Task.FromResult(session);
    public Task ClearAsync(CancellationToken cancellationToken = default)
    {
        session = null;
        return Task.CompletedTask;
    }
}

public static class SessionJson
{
    public static string Serialize(Session session) => JsonSerializer.Serialize(session);

    public static Session? Deserialize(string text)
    {
        try { return JsonSerializer.Deserialize<Session>(text); }
        catch (JsonException) { return null; }
    }

    public static Session FromGoTrue(JsonNode json)
    {
        var o = json as JsonObject ?? throw new InvalidOperationException("Expected a session object");
        var user = o["user"] as JsonObject ?? throw new InvalidOperationException("Session without user");
        var expiresIn = o["expires_in"]?.GetValue<long>() ?? 3600;
        return new Session(
            o["access_token"]!.GetValue<string>(),
            o["refresh_token"]!.GetValue<string>(),
            user["id"]!.GetValue<string>().ToLowerInvariant(),
            user["email"]?.GetValue<string>(),
            DateTimeOffset.UtcNow.ToUnixTimeSeconds() + expiresIn);
    }
}
