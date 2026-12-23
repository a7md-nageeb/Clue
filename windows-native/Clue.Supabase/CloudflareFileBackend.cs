using System.Net.Http.Headers;
using System.Text.Json.Nodes;
using Clue.Core;

namespace Clue.Supabase;

public sealed class CloudflareFileBackend : IFileBackend
{
    private readonly SupabaseClient client;
    private readonly FileServer server;
    private readonly HttpClient http;

    public CloudflareFileBackend(SupabaseClient client, Func<string?> load, Action<string?> save, HttpClient? http = null)
    {
        this.client = client;
        this.http = http ?? new HttpClient(new HttpClientHandler { AllowAutoRedirect = false })
        {
            Timeout = TimeSpan.FromSeconds(60),
        };
        server = new FileServer(
            ask: async () =>
            {
                try
                {
                    var json = await client.RpcAsync("file_server_url").ConfigureAwait(false);
                    return json?.GetValue<string>();
                }
                catch (HttpRequestException) { return null; }
            },
            load: load,
            save: save);
    }

    public async Task<FileReservation> ReserveAsync(string id, long storedBytes, CancellationToken cancellationToken = default)
    {
        if (await server.AddressAsync().ConfigureAwait(false) is null) return FileReservation.Off;
        var json = await client.RpcAsync("reserve_file", new JsonObject
        {
            ["p_id"] = id,
            ["p_stored_bytes"] = storedBytes,
        }, cancellationToken).ConfigureAwait(false);
        var answer = json?.GetValue<string>() ?? throw new IOException("Unexpected answer from reserve_file");
        return FileReservations.FromRaw(answer) ?? throw new IOException("Unexpected answer from reserve_file");
    }

    public Task UploadAsync(string id, byte[] data, Action<float> progress, CancellationToken cancellationToken = default) =>
        server.UseAsync(async address =>
        {
            using var request = Request(HttpMethod.Put, address, id);
            request.Content = new ByteArrayContent(data);
            request.Content.Headers.ContentType = new MediaTypeHeaderValue("application/octet-stream");
            progress(0);
            using var response = await Reach(() => http.SendAsync(request, cancellationToken)).ConfigureAwait(false);
            Check(response);
            progress(1);
            return 0;
        });

    public Task<byte[]> DownloadAsync(string id, Action<float> progress, CancellationToken cancellationToken = default) =>
        server.UseAsync(async address =>
        {
            using var request = Request(HttpMethod.Get, address, id);
            progress(0);
            using var response = await Reach(() => http.SendAsync(request, cancellationToken)).ConfigureAwait(false);
            Check(response);
            var data = await response.Content.ReadAsByteArrayAsync(cancellationToken).ConfigureAwait(false);
            if (data.Length > FileLimits.MaxBytes + FileCrypto.Overhead)
                throw new IOException("The stored file is too large");
            progress(1);
            return data;
        });

    private HttpRequestMessage Request(HttpMethod method, string address, string id)
    {
        var token = client.AccessToken ?? throw new IOException("Not signed in");
        var request = new HttpRequestMessage(method, $"{address}/v1/files/{id.ToLowerInvariant()}");
        request.Headers.Authorization = new AuthenticationHeaderValue("Bearer", token);
        return request;
    }

    private static async Task<HttpResponseMessage> Reach(Func<Task<HttpResponseMessage>> send)
    {
        try { return await send().ConfigureAwait(false); }
        catch (HttpRequestException error) { throw new FileServer.NotThere(error); }
    }

    private static void Check(HttpResponseMessage response)
    {
        if ((int)response.StatusCode == 404) throw new FileServer.NotThere();
        if ((int)response.StatusCode is not (200 or 201))
            throw new IOException($"The file server answered {(int)response.StatusCode}");
    }
}
