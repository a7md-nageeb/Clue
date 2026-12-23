using System.Text.Json.Nodes;
using Clue.Core;

namespace Clue.Core.Tests;

public class SyncFixtureTests
{
    private static bool IsFormatError(JsonObject c) => c["error"]?.GetValue<string>() == "format";

    [Fact]
    public async Task Download()
    {
        var userId = Fixtures.Download["user_id"]!.GetValue<string>();
        foreach (var c in Fixtures.Cases(Fixtures.Download))
        {
            var store = Fixtures.Store();
            var before = c.Rows("local_before");
            foreach (var row in before) await store.SaveAsync(Fixtures.LocalItem(row));
            if (c["checkpoint_before"] is JsonValue checkpoint)
                await store.SetCursorAsync(long.Parse(checkpoint.ToString()), userId);

            var pages = c["pages"]!.AsArray().Select(page =>
                page!.AsArray().Select(change =>
                {
                    var o = change!.AsObject();
                    return new ItemChange(o.Cursor(), RemoteItem.FromJson(Fixtures.RemoteRow(o["row"]!.AsObject())).AsItem);
                }).ToList()).ToList();
            var remaining = new Queue<List<ItemChange>>(pages);
            async Task Run() => await SyncRules.DownloadItemChangesAsync(
                store, userId,
                _ => Task.FromResult<IReadOnlyList<ItemChange>>(remaining.Count == 0 ? [] : remaining.Dequeue()),
                () => Task.FromResult(true));

            var ids = before.Select(r => r.String("id")).ToHashSet();
            foreach (var page in pages) foreach (var change in page) ids.Add(change.Item.Id);

            if (IsFormatError(c)) await Assert.ThrowsAsync<SyncFormatException>(Run);
            else await Run();

            await FixtureAssert.AssertLocalRows(store, c.Rows("local_after"), ids, c.Name());
            Assert.Equal(long.Parse(c["checkpoint_after"]!.ToString()), await store.SyncCursorAsync(userId));
        }
    }

    [Fact]
    public async Task Upload()
    {
        var userId = Fixtures.Upload["user_id"]!.GetValue<string>();
        foreach (var c in Fixtures.Cases(Fixtures.Upload))
        {
            var store = Fixtures.Store();
            var before = c.Rows("local_before");
            foreach (var row in before) await store.SaveAsync(Fixtures.LocalItem(row));
            var sentRow = before[0];
            var sent = (await store.ItemAsync(sentRow.String("id")))!;
            if (c["edit_during_flight"] is JsonObject edit)
                await store.SaveAsync(Fixtures.LocalItem(Fixtures.Merge(sentRow, edit)));

            var raw = c["response"]!.AsObject();
            var item = raw["item"];
            var responseJson = Fixtures.Merge(raw, new JsonObject
            {
                ["item"] = item is JsonObject obj ? Fixtures.RemoteRow(obj) : null,
            });
            var response = UploadResponse.FromJson(responseJson);
            if (IsFormatError(c))
            {
                await Assert.ThrowsAsync<SyncFormatException>(() =>
                    SyncRules.ApplyUploadResponseAsync(store, userId, sent, response));
            }
            else
            {
                var requeue = (await SyncRules.ApplyUploadResponseAsync(store, userId, sent, response)).NeedsAnotherPass;
                Assert.Equal(c["requeue"]!.GetValue<bool>(), requeue);
            }
            await FixtureAssert.AssertLocalRows(store, c.Rows("local_after"), before.Select(r => r.String("id")).ToHashSet(), c.Name());
        }
    }

    [Fact]
    public void Payload()
    {
        foreach (var c in Fixtures.Cases(Fixtures.Payload))
        {
            var sent = new SyncItemParams(Fixtures.LocalItem(c["local"]!.AsObject())).ToJson();
            Assert.Equal(Normalized(c["p_item"]!.AsObject()), Normalized(sent["p_item"]!.AsObject()));
            Assert.Equal(c["p_expected_revision"]?.ToJsonString(), sent["p_expected_revision"]?.ToJsonString());
        }
    }

    private static Dictionary<string, string?> Normalized(JsonObject o)
    {
        var timeKeys = new HashSet<string> { "created_at", "updated_at", "deleted_at", "archived_at" };
        return o.ToDictionary(kv => kv.Key, kv =>
        {
            if (timeKeys.Contains(kv.Key) && kv.Value is JsonValue v && v.TryGetValue<string>(out var text))
                return Timestamp.Parse(text).ToString();
            return kv.Value?.ToJsonString();
        });
    }
}
