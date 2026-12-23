using System.Text;
using System.Text.RegularExpressions;

namespace Clue.Core;

/// <summary>
/// Clue's own copies of files, at `&lt;folder&gt;/&lt;file id&gt;/&lt;file name&gt;`.
/// </summary>
public sealed class FileFolder
{
    private const string Partial = ".partial-";
    private static readonly Regex UuidShape = new(
        "[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}",
        RegexOptions.CultureInvariant | RegexOptions.Compiled);

    public string Root { get; }

    public FileFolder(string root) => Root = root;

    public string Location(ClueFile file) => Path.Combine(Folder(file.Id), SafeName(file.Name));

    public string? Existing(ClueFile file)
    {
        var path = Location(file);
        return File.Exists(path) ? path : null;
    }

    public ClueFile Add(byte[] data, string name)
    {
        var format = FileFormats.OfName(name) ?? throw new FileProblemException(FileProblem.NotAccepted);
        if (data.Length == 0) throw new FileProblemException(FileProblem.Unreadable);
        if (data.Length > FileLimits.MaxBytes) throw new FileProblemException(FileProblem.TooLarge);
        var file = new ClueFile(
            Item.NewId(), Shortened(name), format.MimeType(), data.Length,
            FileCrypto.Sha256(data), FileCrypto.NewKey());
        Write(data, file);
        return file;
    }

    internal void Write(byte[] data, ClueFile file)
    {
        var target = Location(file);
        Directory.CreateDirectory(Path.GetDirectoryName(target)!);
        var partial = Path.Combine(Path.GetDirectoryName(target)!, Partial + Guid.NewGuid());
        try
        {
            File.WriteAllBytes(partial, data);
            File.Move(partial, target, overwrite: true);
        }
        finally
        {
            if (File.Exists(partial)) File.Delete(partial);
        }
    }

    public void Remove(ClueFile file)
    {
        var folder = Folder(file.Id);
        if (Directory.Exists(folder)) Directory.Delete(folder, recursive: true);
    }

    public void RemoveAllExcept(IReadOnlySet<string> ids)
    {
        if (!Directory.Exists(Root)) return;
        foreach (var dir in Directory.GetDirectories(Root))
        {
            if (!ids.Contains(Path.GetFileName(dir)))
                Directory.Delete(dir, recursive: true);
        }
    }

    private string Folder(string id) => Path.Combine(Root, UuidShape.IsMatch(id) ? id : "invalid");

    private static string SafeName(string name)
    {
        var clean = new string(name.Select(c => c is '/' or '\\' or ':' or '\0' or '\n' or '\r' ? '_' : c).ToArray())
            .TrimStart('.');
        var shortened = Shortened(clean);
        return shortened.Length == 0 ? "file" : shortened;
    }

    private static string Shortened(string name)
    {
        if (Encoding.UTF8.GetByteCount(name) <= 200) return name;
        var ext = Path.GetExtension(name).TrimStart('.');
        if (Encoding.UTF8.GetByteCount(ext) >= 20) ext = "";
        var baseName = ext.Length == 0 ? name : name[..^Path.GetExtension(name).Length];
        while (Encoding.UTF8.GetByteCount(baseName) > 180)
        {
            if (baseName.Length == 0) break;
            var last = baseName[^1];
            baseName = baseName[..^(char.IsLowSurrogate(last) && baseName.Length > 1 ? 2 : 1)];
        }
        return ext.Length == 0 ? baseName : $"{baseName}.{ext}";
    }
}
