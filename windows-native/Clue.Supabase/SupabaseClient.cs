using System.Net.Http.Headers;
using System.Text;
using System.Text.Json.Nodes;

namespace Clue.Supabase;

/// <summary>The few GoTrue and PostgREST calls Clue needs, over HttpClient.</summary>
public sealed class SupabaseClient : IDisposable
{
    private readonly HttpClient http;
    private readonly bool ownsHttp;
    public string Url { get; }
    public string Key { get; }
    public ISessionStore Store { get; }
    public Session? CurrentSession { get; private set; }

    public SupabaseClient(string url, string key, ISessionStore store, HttpClient? http = null)
    {
        Url = url.TrimEnd('/');
        Key = key;
        Store = store;
        ownsHttp = http is null;
        this.http = http ?? new HttpClient { Timeout = TimeSpan.FromSeconds(30) };
    }

    public string? CurrentUserId => CurrentSession?.UserId;
    public string? AccessToken => CurrentSession?.AccessToken;

    public async Task RestoreAsync(CancellationToken cancellationToken = default)
    {
        CurrentSession = await Store.LoadAsync(cancellationToken).ConfigureAwait(false);
        if (CurrentSession is not null && CurrentSession.ExpiresAt <= DateTimeOffset.UtcNow.ToUnixTimeSeconds() + 30)
            await RefreshAsync(cancellationToken).ConfigureAwait(false);
    }

    public async Task<Session> SetSessionAsync(Session session, CancellationToken cancellationToken = default)
    {
        CurrentSession = session;
        await Store.SaveAsync(session, cancellationToken).ConfigureAwait(false);
        return session;
    }

    public async Task<Session> RefreshAsync(CancellationToken cancellationToken = default)
    {
        var refresh = CurrentSession?.RefreshToken ?? throw new InvalidOperationException("No session");
        var body = new JsonObject { ["refresh_token"] = refresh };
        var json = await SendAsync(HttpMethod.Post, "/auth/v1/token?grant_type=refresh_token", body, auth: false, cancellationToken)
            .ConfigureAwait(false);
        return await SetSessionAsync(SessionJson.FromGoTrue(json!), cancellationToken).ConfigureAwait(false);
    }

    public async Task SignOutAsync(CancellationToken cancellationToken = default)
    {
        try
        {
            if (CurrentSession is not null)
                await SendAsync(HttpMethod.Post, "/auth/v1/logout", null, auth: true, cancellationToken).ConfigureAwait(false);
        }
        catch (HttpRequestException)
        {
            // Local sign-out still proceeds.
        }
        CurrentSession = null;
        await Store.ClearAsync(cancellationToken).ConfigureAwait(false);
    }

    public async Task<JsonNode?> RpcAsync(string name, JsonNode? args = null, CancellationToken cancellationToken = default) =>
        await SendAsync(HttpMethod.Post, $"/rest/v1/rpc/{name}", args ?? new JsonObject(), auth: true, cancellationToken)
            .ConfigureAwait(false);

    public async Task<JsonNode?> GetAsync(string pathAndQuery, CancellationToken cancellationToken = default) =>
        await SendAsync(HttpMethod.Get, pathAndQuery, null, auth: true, cancellationToken).ConfigureAwait(false);

    public async Task<JsonNode?> AuthPostAsync(string path, JsonNode body, CancellationToken cancellationToken = default) =>
        await SendAsync(HttpMethod.Post, path, body, auth: false, cancellationToken).ConfigureAwait(false);

    private async Task<JsonNode?> SendAsync(HttpMethod method, string path, JsonNode? body, bool auth, CancellationToken cancellationToken)
    {
        using var request = new HttpRequestMessage(method, Url + path);
        request.Headers.TryAddWithoutValidation("apikey", Key);
        var bearer = auth ? CurrentSession?.AccessToken ?? Key : Key;
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", bearer);
        request.Headers.TryAddWithoutValidation("Prefer", "return=representation");
        if (body is not null)
            request.Content = new StringContent(body.ToJsonString(), Encoding.UTF8, "application/json");
        using var response = await http.SendAsync(request, cancellationToken).ConfigureAwait(false);
        var text = await response.Content.ReadAsStringAsync(cancellationToken).ConfigureAwait(false);
        if (!response.IsSuccessStatusCode)
            throw new HttpRequestException($"Supabase answered {(int)response.StatusCode}: {text}");
        if (string.IsNullOrWhiteSpace(text)) return null;
        return JsonNode.Parse(text);
    }

    public void Dispose()
    {
        if (ownsHttp) http.Dispose();
    }
}
