using Clue.Supabase;
using Windows.Security.Credentials;

namespace Clue.App;

/// <summary>
/// Keeps the Supabase session in Windows Credential Locker. Compiled only
/// with the WinUI app, on Windows.
/// </summary>
public sealed class CredentialLockerSessionStore : ISessionStore
{
    private const string Resource = "Clue.Supabase";
    private const string UserName = "session";
    private readonly PasswordVault vault = new();

    public Task SaveAsync(Session session, CancellationToken cancellationToken = default)
    {
        ClearUnlocked();
        vault.Add(new PasswordCredential(Resource, UserName, SessionJson.Serialize(session)));
        return Task.CompletedTask;
    }

    public Task<Session?> LoadAsync(CancellationToken cancellationToken = default)
    {
        try
        {
            var credential = vault.Retrieve(Resource, UserName);
            credential.RetrievePassword();
            return Task.FromResult<Session?>(SessionJson.Deserialize(credential.Password));
        }
        catch (Exception)
        {
            return Task.FromResult<Session?>(null);
        }
    }

    public Task ClearAsync(CancellationToken cancellationToken = default)
    {
        ClearUnlocked();
        return Task.CompletedTask;
    }

    private void ClearUnlocked()
    {
        try
        {
            vault.Remove(vault.Retrieve(Resource, UserName));
        }
        catch (Exception)
        {
            // Nothing stored yet.
        }
    }
}
