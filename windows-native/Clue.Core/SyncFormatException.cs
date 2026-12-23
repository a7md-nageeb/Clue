namespace Clue.Core;

/// <summary>The server sent something this client can't use.</summary>
public sealed class SyncFormatException : Exception
{
    public SyncFormatException(string message) : base(message) { }
}
