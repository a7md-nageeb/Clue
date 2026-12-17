import ClueKit
import CryptoKit
import Foundation
import Supabase

/// Sign-in on top of Supabase Auth. The Sign in with Apple sheet lives in
/// the app and hands its token to this type; Google Sign-In is in
/// GoogleSignInFlow.swift.
///
/// The session is stored in the Keychain by supabase-swift.
public final class ClueAuth: Sendable {
    public let client: SupabaseClient

    public init(client: SupabaseClient) {
        self.client = client
    }

    /// The signed-in account's id, lowercased to match `items.user_id` as
    /// Postgres returns it. `UUID.uuidString` alone is uppercase.
    public var currentUserId: String? {
        client.auth.currentUser?.id.uuidString.lowercased()
    }

    /// A fresh nonce for Sign in with Apple: pass `hashed` to the Apple
    /// request and `raw` to `signInWithApple`.
    public static func makeNonce() -> (raw: String, hashed: String) {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        let raw = Data(bytes).base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let hashed = SHA256.hash(data: Data(raw.utf8)).map { String(format: "%02x", $0) }.joined()
        return (raw, hashed)
    }

    @discardableResult
    public func signInWithApple(idToken: String, rawNonce: String) async throws -> Session {
        try await client.auth.signInWithIdToken(
            credentials: OpenIDConnectCredentials(provider: .apple, idToken: idToken, nonce: rawNonce)
        )
    }

    @discardableResult
    public func signInWithGoogle(idToken: String, accessToken: String?) async throws -> Session {
        try await client.auth.signInWithIdToken(
            credentials: OpenIDConnectCredentials(provider: .google, idToken: idToken, accessToken: accessToken)
        )
    }

    @discardableResult
    public func signIn(email: String, password: String) async throws -> Session {
        try await client.auth.signIn(email: email, password: password)
    }

    /// Creates an account. Supabase emails a confirmation link first.
    public func signUp(email: String, password: String) async throws {
        _ = try await client.auth.signUp(email: email, password: password)
    }

    /// Signs in with the refresh token the Flutter app left behind, so the
    /// update doesn't sign anyone out. The new session goes to the Keychain.
    @discardableResult
    public func restoreLegacySession(refreshToken: String) async throws -> Session {
        try await client.auth.refreshSession(refreshToken: refreshToken)
    }

    /// Ends the session on this device. The SDK drops the local session
    /// before asking the server to revoke it.
    public func signOut() async throws {
        try await client.auth.signOut(scope: .local)
    }
}

extension SupabaseClient {
    /// The client configured for Clue.
    public static func clue(url: URL, publishableKey: String) -> SupabaseClient {
        SupabaseClient(supabaseURL: url, supabaseKey: publishableKey)
    }
}
