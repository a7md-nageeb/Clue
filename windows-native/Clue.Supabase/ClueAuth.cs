using System.Net;
using System.Security.Cryptography;
using System.Text;
using System.Text.Json.Nodes;

namespace Clue.Supabase;

public sealed class ClueAuth
{
    public static readonly Uri LoopbackRedirect = new("http://127.0.0.1:46489/auth/callback");
    private readonly SupabaseClient client;

    public ClueAuth(SupabaseClient client) => this.client = client;

    public string? CurrentUserId => client.CurrentUserId;
    public string? Email => client.CurrentSession?.Email;

    public enum BrowserProvider { Google, Apple }

    public sealed class BrowserSignInFailure : Exception
    {
        public BrowserSignInFailure(string message) : base(message) { }
        public static BrowserSignInFailure TimedOut() => new("timed out");
        public static BrowserSignInFailure CouldNotListen() => new("could not listen");
    }

    public async Task<Session> SignInInBrowserAsync(
        BrowserProvider provider,
        Func<Uri, Task> open,
        CancellationToken cancellationToken = default)
    {
        var verifier = Pkce.Verifier();
        var challenge = Pkce.Challenge(verifier);
        var listener = new LoopbackCallback(LoopbackRedirect);
        try
        {
            var callback = await listener.WaitAsync(TimeSpan.FromMinutes(5), async () =>
            {
                var name = provider == BrowserProvider.Google ? "google" : "apple";
                var url = $"{client.Url}/auth/v1/authorize?provider={name}" +
                          $"&redirect_to={Uri.EscapeDataString(LoopbackRedirect.ToString())}" +
                          $"&code_challenge={Uri.EscapeDataString(challenge)}" +
                          "&code_challenge_method=s256";
                await open(new Uri(url)).ConfigureAwait(false);
            }, cancellationToken).ConfigureAwait(false);

            var query = ParseQuery(callback.Query);
            if (query.TryGetValue("error", out var error))
                throw new InvalidOperationException(query.GetValueOrDefault("error_description") ?? error);
            if (!query.TryGetValue("code", out var code) || string.IsNullOrEmpty(code))
                throw new InvalidOperationException("Sign-in callback without a code");

            var json = await client.AuthPostAsync("/auth/v1/token?grant_type=pkce", new JsonObject
            {
                ["auth_code"] = code,
                ["code_verifier"] = verifier,
            }, cancellationToken).ConfigureAwait(false);
            return await client.SetSessionAsync(SessionJson.FromGoTrue(json!), cancellationToken).ConfigureAwait(false);
        }
        finally { listener.Stop(); }
    }

    public async Task<Session> SignInAsync(string email, string password, CancellationToken cancellationToken = default)
    {
        var json = await client.AuthPostAsync("/auth/v1/token?grant_type=password", new JsonObject
        {
            ["email"] = email,
            ["password"] = password,
        }, cancellationToken).ConfigureAwait(false);
        return await client.SetSessionAsync(SessionJson.FromGoTrue(json!), cancellationToken).ConfigureAwait(false);
    }

    public async Task SignUpAsync(string email, string password, CancellationToken cancellationToken = default)
    {
        var json = await client.AuthPostAsync("/auth/v1/signup", new JsonObject
        {
            ["email"] = email,
            ["password"] = password,
        }, cancellationToken).ConfigureAwait(false);
        if (json is JsonObject o && o["access_token"] is not null)
            await client.SetSessionAsync(SessionJson.FromGoTrue(o), cancellationToken).ConfigureAwait(false);
    }

    public async Task<Session> RestoreLegacySessionAsync(string refreshToken, CancellationToken cancellationToken = default)
    {
        await client.SetSessionAsync(new Session("", refreshToken, "", null, 0), cancellationToken).ConfigureAwait(false);
        return await client.RefreshAsync(cancellationToken).ConfigureAwait(false);
    }

    public async Task<Session> RefreshAsync(CancellationToken cancellationToken = default) =>
        await client.RefreshAsync(cancellationToken).ConfigureAwait(false);

    public Task SignOutAsync(CancellationToken cancellationToken = default) => client.SignOutAsync(cancellationToken);

    public async Task DeleteAccountAsync(CancellationToken cancellationToken = default) =>
        await client.RpcAsync("delete_account", new JsonObject(), cancellationToken).ConfigureAwait(false);

    private static Dictionary<string, string> ParseQuery(string query)
    {
        var result = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
        foreach (var part in query.TrimStart('?').Split('&', StringSplitOptions.RemoveEmptyEntries))
        {
            var pair = part.Split('=', 2);
            result[Uri.UnescapeDataString(pair[0])] = pair.Length > 1 ? Uri.UnescapeDataString(pair[1]) : "";
        }
        return result;
    }
}

internal static class Pkce
{
    public static string Verifier()
    {
        var bytes = RandomNumberGenerator.GetBytes(32);
        return Base64Url(bytes);
    }

    public static string Challenge(string verifier) =>
        Base64Url(SHA256.HashData(Encoding.ASCII.GetBytes(verifier)));

    private static string Base64Url(byte[] data) =>
        Convert.ToBase64String(data).TrimEnd('=').Replace('+', '-').Replace('/', '_');
}

internal sealed class LoopbackCallback
{
    private readonly HttpListener listener = new();
    private readonly Uri redirect;

    public LoopbackCallback(Uri redirect)
    {
        this.redirect = redirect;
        listener.Prefixes.Add($"http://127.0.0.1:{redirect.Port}/");
        try { listener.Start(); }
        catch (Exception) { throw ClueAuth.BrowserSignInFailure.CouldNotListen(); }
    }

    public async Task<Uri> WaitAsync(TimeSpan timeout, Func<Task> opened, CancellationToken cancellationToken)
    {
        using var timeoutCts = CancellationTokenSource.CreateLinkedTokenSource(cancellationToken);
        timeoutCts.CancelAfter(timeout);
        var accept = listener.GetContextAsync();
        await opened().ConfigureAwait(false);
        HttpListenerContext context;
        try
        {
            context = await accept.WaitAsync(timeoutCts.Token).ConfigureAwait(false);
        }
        catch (OperationCanceledException) when (!cancellationToken.IsCancellationRequested)
        {
            throw ClueAuth.BrowserSignInFailure.TimedOut();
        }

        var url = context.Request.Url ?? throw new InvalidOperationException("Callback without a URL");
        var ok = url.AbsolutePath == redirect.AbsolutePath;
        var body = ok
            ? "<!DOCTYPE html><html><body style=\"font-family:system-ui;text-align:center;padding:48px;\"><h2>Signed in successfully</h2><p>You can close this tab and return to Clue.</p></body></html>"
            : "";
        var bytes = Encoding.UTF8.GetBytes(body);
        context.Response.StatusCode = ok ? 200 : 404;
        context.Response.ContentType = "text/html; charset=utf-8";
        context.Response.ContentLength64 = bytes.Length;
        await context.Response.OutputStream.WriteAsync(bytes, cancellationToken).ConfigureAwait(false);
        context.Response.Close();
        if (!ok) throw new InvalidOperationException("Unexpected callback path");
        return url;
    }

    public void Stop()
    {
        try { listener.Stop(); listener.Close(); }
        catch (Exception) { }
    }
}
