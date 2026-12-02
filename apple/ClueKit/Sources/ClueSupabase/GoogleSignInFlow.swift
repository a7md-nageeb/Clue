import Foundation

extension ClueAuth {
    public enum GoogleSignInFailure: Error {
        case notConfigured, canceled, noToken
    }
}

#if canImport(UIKit)
import GoogleSignIn
import Supabase
import UIKit

extension ClueAuth {
    /// Shows Google's sign-in sheet and signs in to Supabase with its token.
    /// The client IDs come from `GIDClientID` and `GIDServerClientID` in the
    /// app's Info.plist, the same ones the Flutter app used.
    @MainActor
    @discardableResult
    public func signInWithGoogle(presenting controller: UIViewController) async throws -> Session {
        guard Bundle.main.object(forInfoDictionaryKey: "GIDClientID") != nil else {
            throw GoogleSignInFailure.notConfigured
        }
        let result: GIDSignInResult
        do {
            result = try await GIDSignIn.sharedInstance.signIn(withPresenting: controller)
        } catch let error as GIDSignInError where error.code == .canceled {
            throw GoogleSignInFailure.canceled
        }
        guard let idToken = result.user.idToken?.tokenString else { throw GoogleSignInFailure.noToken }
        return try await signInWithGoogle(idToken: idToken, accessToken: result.user.accessToken.tokenString)
    }

    /// Passes Google's redirect back to its SDK. Call from `onOpenURL`.
    @MainActor
    public static func handleGoogleURL(_ url: URL) -> Bool {
        GIDSignIn.sharedInstance.handle(url)
    }

    /// Google keeps its own session; sign out of it too so the next sign-in
    /// can pick another account.
    @MainActor
    public static func signOutOfGoogle() {
        GIDSignIn.sharedInstance.signOut()
    }
}
#endif
