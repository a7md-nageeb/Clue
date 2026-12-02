#if os(macOS)
import Foundation
import Network
import Supabase

/// Mac sign-in through the browser, like auth_service.dart's
/// `_signInWithGoogleBrowser` and macos_oauth_callback.dart: Supabase
/// redirects to a listener on 127.0.0.1, which is already an allowed
/// redirect URL, so no custom URL scheme has to be registered.
extension ClueAuth {
    public enum BrowserProvider: Sendable {
        case google, apple

        var supabase: Provider { self == .google ? .google : .apple }
    }

    public enum BrowserSignInFailure: Error {
        case timedOut, couldNotListen
    }

    public static let loopbackRedirect = URL(string: "http://127.0.0.1:46489/auth/callback")!

    /// Opens the provider's sign-in page with `open` and waits up to five
    /// minutes for the browser to come back.
    @discardableResult
    public func signInInBrowser(_ provider: BrowserProvider,
                                open: @escaping @MainActor @Sendable (URL) -> Void) async throws -> Session {
        let redirect = Self.loopbackRedirect
        let listener = try LoopbackCallback(port: UInt16(redirect.port ?? 46489), path: redirect.path)
        defer { listener.stop() }
        let url = try client.auth.getOAuthSignInURL(provider: provider.supabase, redirectTo: redirect)
        let callback = try await listener.wait(timeout: .seconds(300)) {
            await open(url)
        }
        return try await client.auth.session(from: callback)
    }
}

/// A one-shot HTTP listener for the OAuth redirect.
private final class LoopbackCallback: @unchecked Sendable {
    private let listener: NWListener
    private let path: String
    private let port: UInt16
    private let queue = DispatchQueue(label: "clue.oauth-callback")
    private let lock = NSLock()
    private var continuation: CheckedContinuation<URL, any Error>?

    init(port: UInt16, path: String) throws {
        self.port = port
        self.path = path
        let parameters = NWParameters.tcp
        parameters.allowLocalEndpointReuse = true
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: port)!)
        do {
            listener = try NWListener(using: parameters)
        } catch {
            throw ClueAuth.BrowserSignInFailure.couldNotListen
        }
    }

    /// Starts listening, runs `opened`, then waits for the callback URL.
    func wait(timeout: Duration, opened: @escaping @Sendable () async -> Void) async throws -> URL {
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                lock.withLock { self.continuation = continuation }
                listener.newConnectionHandler = { [weak self] connection in self?.handle(connection) }
                listener.stateUpdateHandler = { [weak self] state in
                    switch state {
                    case .ready: Task { await opened() }
                    case .failed: self?.finish(.failure(ClueAuth.BrowserSignInFailure.couldNotListen))
                    default: break
                    }
                }
                listener.start(queue: queue)
                Task { [weak self] in
                    try? await Task.sleep(for: timeout)
                    self?.finish(.failure(ClueAuth.BrowserSignInFailure.timedOut))
                }
            }
        } onCancel: {
            finish(.failure(CancellationError()))
        }
    }

    func stop() { listener.cancel() }

    private func handle(_ connection: NWConnection) {
        connection.start(queue: queue)
        connection.receive(minimumIncompleteLength: 1, maximumLength: 64 * 1024) { [weak self] data, _, _, _ in
            guard let self else { return connection.cancel() }
            // "GET /auth/callback?code=… HTTP/1.1"
            let requestLine = data.flatMap { String(data: $0, encoding: .utf8) }?
                .split(separator: "\r\n").first?.split(separator: " ")
            let target = requestLine.flatMap { $0.count >= 2 ? String($0[1]) : nil } ?? ""
            let url = URL(string: "http://127.0.0.1:\(self.port)\(target)")
            guard let url, url.path == self.path else {
                return self.reply(connection, status: "404 Not Found", body: "")
            }
            self.reply(connection, status: "200 OK", body: """
                <!DOCTYPE html><html><body style="font-family:system-ui;text-align:center;padding:48px;">\
                <h2>Signed in successfully</h2><p>You can close this tab and return to Clue.</p></body></html>
                """)
            self.finish(.success(url))
        }
    }

    private func reply(_ connection: NWConnection, status: String, body: String) {
        let response = "HTTP/1.1 \(status)\r\nContent-Type: text/html; charset=utf-8\r\n"
            + "Content-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n\(body)"
        connection.send(content: Data(response.utf8), completion: .contentProcessed { _ in connection.cancel() })
    }

    private func finish(_ result: Result<URL, any Error>) {
        let continuation = lock.withLock {
            let pending = self.continuation
            self.continuation = nil
            return pending
        }
        continuation?.resume(with: result)
    }
}
#endif
