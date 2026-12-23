using System.IO.Compression;
using System.Text;
using System.Text.Json;
using System.Text.Json.Nodes;

namespace Clue.Core;

/// <summary>The `clue-notes` version 1 backup file.</summary>
public static class NoteBackup
{
    public abstract class Failure : Exception
    {
        protected Failure(string message) : base(message) { }
        public sealed class UnsupportedFormat : Failure
        {
            public UnsupportedFormat() : base("Unsupported backup format") { }
        }
        public sealed class InvalidNote : Failure
        {
            public int Index { get; }
            public InvalidNote(int index) : base($"Invalid note at {index}") => Index = index;
        }
    }

    private const string Entry = "clue-notes.json";

    public static bool NeedsZip(IReadOnlyList<Item> notes) => notes.Any(n => n.File is not null);

    public static string Encode(IReadOnlyList<Item> notes, long? exportedAt = null) =>
        Encode(notes, new Dictionary<string, string>(), exportedAt ?? DateTimeOffset.UtcNow.ToUnixTimeMilliseconds());

    public static int Export(IReadOnlyList<Item> notes, FileFolder folder, Stream output, long? exportedAt = null)
    {
        var at = exportedAt ?? DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
        if (!NeedsZip(notes))
        {
            var bytes = Encoding.UTF8.GetBytes(Encode(notes, at));
            output.Write(bytes);
            return 0;
        }
        var found = notes.Select(n => n.File).Where(f => f is not null).Select(f => f!)
            .DistinctBy(f => f.Id)
            .Select(f => (File: f, Path: folder.Existing(f)))
            .Where(x => x.Path is not null)
            .ToDictionary(x => x.File.Id, x => (x.File, Path: x.Path!));
        var paths = found.ToDictionary(x => x.Key, x => $"files/{x.Key}/{Path.GetFileName(x.Value.Path)}");
        var kept = notes.Where(n => n.File is null || found.ContainsKey(n.File.Id)).ToList();
        using var zip = new ZipArchive(output, ZipArchiveMode.Create, leaveOpen: true);
        var json = zip.CreateEntry(Entry);
        using (var writer = new StreamWriter(json.Open(), Encoding.UTF8))
            writer.Write(Encode(kept, paths, at));
        foreach (var (id, pair) in found)
        {
            var entry = zip.CreateEntry(paths[id]);
            using var source = File.OpenRead(pair.Path);
            using var dest = entry.Open();
            source.CopyTo(dest);
        }
        return notes.Count - kept.Count;
    }

    public static List<Item> Read(string backup, string? userId, FileFolder folder, long? now = null)
    {
        var start = new byte[2];
        using (var input = File.OpenRead(backup))
            _ = input.Read(start, 0, 2);
        if (start[0] != (byte)'P' || start[1] != (byte)'K')
            return Decode(File.ReadAllText(backup), userId, now);
        try
        {
            using var zip = ZipFile.OpenRead(backup);
            var json = zip.GetEntry(Entry) ?? throw new Failure.UnsupportedFormat();
            using var reader = new StreamReader(json.Open(), Encoding.UTF8);
            var text = reader.ReadToEnd();
            if (Encoding.UTF8.GetByteCount(text) > 100_000_000) throw new Failure.UnsupportedFormat();
            return Decode(text, userId, now, (name, path) =>
            {
                var entry = zip.GetEntry(path) ?? throw new Failure.UnsupportedFormat();
                using var stream = entry.Open();
                using var memory = new MemoryStream();
                stream.CopyTo(memory);
                if (memory.Length > FileLimits.MaxBytes) throw new FileProblemException(FileProblem.TooLarge);
                return folder.Add(memory.ToArray(), name);
            });
        }
        catch (Failure) { throw; }
        catch (FileProblemException) { throw; }
        catch (Exception) { throw new Failure.UnsupportedFormat(); }
    }

    public static List<Item> Decode(string text, string? userId, long? now = null) =>
        Decode(text, userId, now, (_, _) => throw new Failure.UnsupportedFormat());

    private static string Encode(IReadOnlyList<Item> notes, IReadOnlyDictionary<string, string> paths, long exportedAt)
    {
        var file = new JsonObject
        {
            ["exported_at"] = Timestamp.Format(exportedAt),
            ["format"] = "clue-notes",
            ["notes"] = new JsonArray(notes.Select(note =>
            {
                var o = new JsonObject
                {
                    ["archived_at"] = note.ArchivedAt is { } archived ? Timestamp.Format(archived) : null,
                    ["content"] = note.Content,
                    ["created_at"] = Timestamp.Format(note.CreatedAt),
                    ["icon"] = note.Icon,
                    ["pinned"] = note.IsPinned,
                    ["show_archived_in_menu_bar"] = note.ShowArchivedInMenuBar,
                    ["show_in_menu_bar"] = note.ShowInMenuBar,
                    ["title"] = note.Title,
                };
                if (note.File is { } clueFile && paths.TryGetValue(clueFile.Id, out var path))
                    o["file"] = new JsonObject { ["name"] = clueFile.Name, ["path"] = path };
                if (note.Color.Stored() is { } color) o["icon_color"] = color;
                return (JsonNode)o;
            }).ToArray()),
            ["version"] = 1,
        };
        return file.ToJsonString(new JsonSerializerOptions { WriteIndented = true });
    }

    private static List<Item> Decode(string text, string? userId, long? now, Func<string, string, ClueFile> restore)
    {
        JsonObject file;
        try { file = JsonUtil.ParseObject(text); }
        catch (Exception) { throw new Failure.UnsupportedFormat(); }
        var format = file["format"] is JsonValue fv && fv.TryGetValue<string>(out var f) ? f : null;
        int? version = null;
        if (file["version"] is JsonValue vv)
        {
            if (vv.TryGetValue<int>(out var v)) version = v;
            else if (vv.TryGetValue<long>(out var l)) version = (int)l;
        }
        if (format != "clue-notes" || version != 1 || file["notes"] is not JsonArray notes)
            throw new Failure.UnsupportedFormat();

        var at = now ?? DateTimeOffset.UtcNow.ToUnixTimeMilliseconds();
        var result = new List<Item>();
        for (var index = 0; index < notes.Count; index++)
        {
            try
            {
                var note = JsonUtil.Object(notes[index]);
                result.Add(new Item
                {
                    UserId = userId,
                    Title = note.String("title"),
                    Content = note.String("content"),
                    Icon = note.OptionalString("icon"),
                    IconColor = IconColors.FromStored(
                        note["icon_color"] is JsonValue cv && cv.TryGetValue<string>(out var c) ? c : null).Stored(),
                    IsPinned = note.Bool("pinned"),
                    ShowInMenuBar = note.Bool("show_in_menu_bar"),
                    ShowArchivedInMenuBar = note.Bool("show_archived_in_menu_bar"),
                    CreatedAt = Timestamp.Parse(note.String("created_at")),
                    UpdatedAt = at,
                    ArchivedAt = note.OptionalString("archived_at") is { } archived ? Timestamp.Parse(archived) : null,
                    SyncStatus = userId is null ? ItemSyncStatus.Synced : ItemSyncStatus.PendingInsert,
                    File = note["file"] is JsonObject fo ? restore(fo.String("name"), fo.String("path")) : null,
                });
            }
            catch (Failure) { throw; }
            catch (Exception) { throw new Failure.InvalidNote(index); }
        }
        return result;
    }
}
