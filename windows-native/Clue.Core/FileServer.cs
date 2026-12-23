using System.Text.RegularExpressions;

namespace Clue.Core;

public sealed class FileServer
{
    private static readonly Regex AddressPattern = new("^https://[a-z0-9.-]+$", RegexOptions.CultureInvariant);
    private readonly Func<Task<string?>> ask;
    private readonly Func<string?> load;
    private readonly Action<string?> save;

    public FileServer(Func<Task<string?>> ask, Func<string?> load, Action<string?> save)
    {
        this.ask = ask;
        this.load = load;
        this.save = save;
    }

    public sealed class NotThere : IOException
    {
        public NotThere(Exception? cause = null) : base("Nothing at the file server's address", cause) { }
    }

    public sealed class NoAddress : IOException
    {
        public NoAddress() : base("No file server yet") { }
    }

    public async Task<string?> AddressAsync()
    {
        var remembered = load();
        if (remembered is not null && AddressPattern.IsMatch(remembered)) return remembered;
        return await LookUpAsync().ConfigureAwait(false);
    }

    public async Task<T> UseAsync<T>(Func<string, Task<T>> request)
    {
        var first = await AddressAsync().ConfigureAwait(false) ?? throw new NoAddress();
        try { return await request(first).ConfigureAwait(false); }
        catch (NotThere)
        {
            var moved = await LookUpAsync().ConfigureAwait(false);
            if (moved is null || moved == first) throw;
            return await request(moved).ConfigureAwait(false);
        }
    }

    private async Task<string?> LookUpAsync()
    {
        var answer = await ask().ConfigureAwait(false);
        var valid = answer is not null && AddressPattern.IsMatch(answer) ? answer : null;
        save(valid);
        return valid;
    }
}
