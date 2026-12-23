using System.Security.Cryptography;
using System.Text;

namespace Clue.Core;

/// <summary>
/// Files are encrypted on the device with AES-256-GCM before upload. The stored
/// bytes are the 12-byte nonce, the ciphertext and the 16-byte tag.
/// </summary>
public static class FileCrypto
{
    public const int Overhead = 28;
    private const int NonceSize = 12;
    private const int TagSize = 16;

    public static string NewKey() => Convert.ToBase64String(RandomNumberGenerator.GetBytes(32));

    public static string Sha256(byte[] data) =>
        Convert.ToHexString(SHA256.HashData(data)).ToLowerInvariant();

    public static byte[] Encrypt(byte[] data, ClueFile file)
    {
        var nonce = RandomNumberGenerator.GetBytes(NonceSize);
        var cipher = new byte[data.Length];
        var tag = new byte[TagSize];
        using var aes = new AesGcm(KeyBytes(file), TagSize);
        aes.Encrypt(nonce, data, cipher, tag);
        var stored = new byte[NonceSize + cipher.Length + TagSize];
        nonce.CopyTo(stored, 0);
        cipher.CopyTo(stored, NonceSize);
        tag.CopyTo(stored, NonceSize + cipher.Length);
        return stored;
    }

    /// <summary>The plain file. Throws unless it's exactly the one the clue describes.</summary>
    public static byte[] Decrypt(byte[] stored, ClueFile file)
    {
        if (stored.Length < Overhead) throw new FileProblemException(FileProblem.Unreadable);
        var nonce = stored.AsSpan(0, NonceSize);
        var tag = stored.AsSpan(stored.Length - TagSize, TagSize);
        var cipher = stored.AsSpan(NonceSize, stored.Length - Overhead);
        var plain = new byte[cipher.Length];
        try
        {
            using var aes = new AesGcm(KeyBytes(file), TagSize);
            aes.Decrypt(nonce, cipher, tag, plain);
        }
        catch (CryptographicException)
        {
            throw new FileProblemException(FileProblem.Unreadable);
        }
        if (plain.Length != file.Size || Sha256(plain) != file.Sha256)
            throw new FileProblemException(FileProblem.Unreadable);
        return plain;
    }

    private static byte[] KeyBytes(ClueFile file)
    {
        byte[] key;
        try { key = Convert.FromBase64String(file.Key); }
        catch (FormatException) { key = []; }
        if (key.Length != 32) throw new FileProblemException(FileProblem.Unreadable);
        return key;
    }
}
