using System.Text.Json;
using System.Text.Json.Nodes;

namespace Clue.Core;

/// <summary>
/// The file a clue holds instead of text. Stored as JSON in the `file` column.
/// See docs/files/PRD.md.
/// </summary>
public sealed record ClueFile(
    string Id,
    string Name,
    string Type,
    long Size,
    string Sha256,
    string Key)
{
    public FileFormat? Format => FileFormats.OfName(Name) ?? FileFormats.OfType(Type);

    public string Label
    {
        get
        {
            if (Format is { } format) return format.Label();
            var ext = Path.GetExtension(Name).TrimStart('.').ToUpperInvariant();
            return ext.Length == 0 ? "" : ext[..Math.Min(5, ext.Length)];
        }
    }

    public JsonObject ToJson() => new()
    {
        ["id"] = Id,
        ["key"] = Key,
        ["name"] = Name,
        ["sha256"] = Sha256,
        ["size"] = Size,
        ["type"] = Type,
    };

    /// <summary>Leaves the key out, so printing or logging a clue can't leak it.</summary>
    public override string ToString() => $"ClueFile({Id})";

    public static ClueFile FromJson(JsonNode json)
    {
        var o = JsonUtil.Object(json);
        return new ClueFile(o.String("id"), o.String("name"), o.String("type"), o.Long("size"), o.String("sha256"), o.String("key"));
    }

    public static ClueFile? FromText(string text)
    {
        try { return FromJson(JsonNode.Parse(text)!); }
        catch (Exception) { return null; }
    }
}

public enum FileFormat
{
    Pdf, Jpg, Png, Heic, Webp, Doc, Docx, Xls, Xlsx, Ppt, Pptx, Txt,
}

public static class FileFormats
{
    public static string MimeType(this FileFormat format) => format switch
    {
        FileFormat.Pdf => "application/pdf",
        FileFormat.Jpg => "image/jpeg",
        FileFormat.Png => "image/png",
        FileFormat.Heic => "image/heic",
        FileFormat.Webp => "image/webp",
        FileFormat.Doc => "application/msword",
        FileFormat.Docx => "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        FileFormat.Xls => "application/vnd.ms-excel",
        FileFormat.Xlsx => "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet",
        FileFormat.Ppt => "application/vnd.ms-powerpoint",
        FileFormat.Pptx => "application/vnd.openxmlformats-officedocument.presentationml.presentation",
        _ => "text/plain",
    };

    public static string Label(this FileFormat format) => format.ToString().ToUpperInvariant();
    public static string Extension(this FileFormat format) => format.ToString().ToLowerInvariant();
    public static bool IsImage(this FileFormat format) =>
        format is FileFormat.Jpg or FileFormat.Png or FileFormat.Heic or FileFormat.Webp;

    public static FileFormat? OfName(string name)
    {
        var ext = Path.GetExtension(name).TrimStart('.').ToLowerInvariant();
        return ext switch
        {
            "jpeg" => FileFormat.Jpg,
            "heif" => FileFormat.Heic,
            "pdf" => FileFormat.Pdf,
            "jpg" => FileFormat.Jpg,
            "png" => FileFormat.Png,
            "heic" => FileFormat.Heic,
            "webp" => FileFormat.Webp,
            "doc" => FileFormat.Doc,
            "docx" => FileFormat.Docx,
            "xls" => FileFormat.Xls,
            "xlsx" => FileFormat.Xlsx,
            "ppt" => FileFormat.Ppt,
            "pptx" => FileFormat.Pptx,
            "txt" => FileFormat.Txt,
            _ => null,
        };
    }

    public static FileFormat? OfType(string type)
    {
        var t = type.ToLowerInvariant();
        if (t == "image/heif") return FileFormat.Heic;
        foreach (FileFormat format in Enum.GetValues<FileFormat>())
            if (format.MimeType() == t) return format;
        return null;
    }
}

public static class FileLimits
{
    public const int MaxFiles = 10;
    public const long MaxBytes = 5L * 1024 * 1024;
}

public enum FileProblem { TooLarge, NotAccepted, TooMany, Unreadable }

public sealed class FileProblemException : Exception
{
    public FileProblem Problem { get; }
    public FileProblemException(FileProblem problem) : base(problem.ToString()) => Problem = problem;
}
