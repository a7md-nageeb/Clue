namespace Clue.Core;

/// <summary>Where a local note stands with the server.</summary>
public enum ItemSyncStatus
{
    Synced,
    PendingInsert,
    PendingUpdate,
    PendingDelete,
}

public static class ItemSyncStatuses
{
    public static string Raw(this ItemSyncStatus status) => status switch
    {
        ItemSyncStatus.PendingInsert => "pending_insert",
        ItemSyncStatus.PendingUpdate => "pending_update",
        ItemSyncStatus.PendingDelete => "pending_delete",
        _ => "synced",
    };

    public static ItemSyncStatus? FromRaw(string raw) => raw switch
    {
        "synced" => ItemSyncStatus.Synced,
        "pending_insert" => ItemSyncStatus.PendingInsert,
        "pending_update" => ItemSyncStatus.PendingUpdate,
        "pending_delete" => ItemSyncStatus.PendingDelete,
        _ => null,
    };
}

/// <summary>
/// One note as stored on this device. See docs/native-migration/sync-protocol.md.
/// Timestamps are Unix milliseconds.
/// </summary>
public sealed record Item
{
    public string Id { get; init; } = NewId();
    /// <summary>Null for a guest note, which never syncs.</summary>
    public string? UserId { get; init; }
    public required string Title { get; init; }
    public required string Content { get; init; }
    public string? Icon { get; init; }
    /// <summary>The icon color's stored name; null is grey.</summary>
    public string? IconColor { get; init; }
    public bool IsPinned { get; init; }
    public bool ShowInMenuBar { get; init; } = true;
    public bool ShowArchivedInMenuBar { get; init; }
    public required long CreatedAt { get; init; }
    public required long UpdatedAt { get; init; }
    public long? DeletedAt { get; init; }
    public long? ArchivedAt { get; init; }
    /// <summary>The server revision this local version is based on.</summary>
    public long? ServerRevision { get; init; }
    public required ItemSyncStatus SyncStatus { get; init; }
    /// <summary>
    /// Set when the clue holds a file instead of text. Content is then the
    /// file's name, so search and older builds have something to show.
    /// </summary>
    public ClueFile? File { get; init; }

    /// <summary>Uploads of this note are sent as deletions.</summary>
    public bool IsDeletion => SyncStatus == ItemSyncStatus.PendingDelete || DeletedAt != null;

    /// <summary>The icon doubles as the note's category; notes without one are "note".</summary>
    public string Category => IconRenames.Current(Icon ?? "note");

    public IconColor Color => IconColors.FromStored(IconColor);

    public Item WithColor(IconColor color) => this with { IconColor = color.Stored() };

    public static string NewId() => Guid.NewGuid().ToString("D").ToLowerInvariant();
}
