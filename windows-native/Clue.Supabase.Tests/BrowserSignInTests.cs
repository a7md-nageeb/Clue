using Clue.Supabase;

namespace Clue.Supabase.Tests;

public class BrowserSignInTests
{
    [Fact]
    public async Task LoopbackReceivesTheRedirect()
    {
        var client = new SupabaseClient("https://example.invalid", "test", new MemorySessionStore());
        var auth = new ClueAuth(client);
        Uri? opened = null;
        int? status = null;
        string? body = null;

        await Assert.ThrowsAnyAsync<Exception>(() => auth.SignInInBrowserAsync(ClueAuth.BrowserProvider.Google, async url =>
        {
            opened = url;
            _ = Task.Run(async () =>
            {
                var callback = new Uri(ClueAuth.LoopbackRedirect + "?error=access_denied&error_description=Cancelled");
                using var http = new HttpClient();
                var response = await http.GetAsync(callback);
                status = (int)response.StatusCode;
                body = await response.Content.ReadAsStringAsync();
            });
        }));

        Assert.NotNull(opened);
        Assert.Contains("/auth/v1/authorize", opened!.AbsolutePath);
        Assert.Contains("provider=google", opened.Query);
        Assert.Contains("127.0.0.1", opened.Query);
        await Task.Delay(200);
        Assert.Equal(200, status);
        Assert.Contains("Signed in successfully", body);
    }
}
