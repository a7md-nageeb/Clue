#if os(macOS)
import ClueSupabase
import Foundation
import Supabase
import Testing

/// The Mac browser sign-in's loopback listener, with the test playing the
/// browser. The callback carries an OAuth error, which the SDK rejects
/// without contacting the server.
@Suite struct BrowserSignInTests {
    @Test func loopbackReceivesTheRedirect() async throws {
        let client = SupabaseClient(supabaseURL: URL(string: "https://example.invalid")!, supabaseKey: "test")
        let auth = ClueAuth(client: client)
        let opened = OpenedURL()

        await #expect(throws: (any Error).self) {
            try await auth.signInInBrowser(.google) { url in
                opened.value = url
                Task {
                    var callback = URLComponents(url: ClueAuth.loopbackRedirect, resolvingAgainstBaseURL: false)!
                    callback.queryItems = [.init(name: "error", value: "access_denied"),
                                           .init(name: "error_description", value: "Cancelled")]
                    let (data, response) = try await URLSession.shared.data(from: callback.url!)
                    opened.status = (response as? HTTPURLResponse)?.statusCode
                    opened.body = String(decoding: data, as: UTF8.self)
                }
            }
        }

        let signInURL = try #require(opened.value)
        #expect(signInURL.path().hasSuffix("/auth/v1/authorize"))
        #expect(signInURL.query()?.contains("provider=google") == true)
        #expect(signInURL.query()?.contains("127.0.0.1") == true)
        // The listener answered the browser before the SDK looked at the URL.
        try await Task.sleep(for: .milliseconds(200))
        #expect(opened.status == 200)
        #expect(opened.body?.contains("Signed in successfully") == true)
    }
}

private final class OpenedURL: @unchecked Sendable {
    var value: URL?
    var status: Int?
    var body: String?
}
#endif
