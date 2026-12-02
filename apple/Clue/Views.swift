// A plain shell to exercise ClueKit end to end. The real screens, matching
// the Flutter design, replace these in Phase 2.
import AuthenticationServices
import ClueKit
import ClueSupabase
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        switch model.phase {
        case .loading:
            ProgressView()
        case .failed(let message):
            ContentUnavailableView("Something went wrong", systemImage: "exclamationmark.triangle", description: Text(message))
        case .ready:
            if model.userId != nil || model.guestMode {
                HomeView()
            } else {
                WelcomeView()
            }
        }
    }
}

struct WelcomeView: View {
    @Environment(AppModel.self) private var model
    @State private var nonce = ClueAuth.makeNonce()
    @State private var error: String?

    var body: some View {
        VStack(spacing: 20) {
            Spacer()
            Image(systemName: "note.text")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
            Text("Clue").font(.largeTitle.bold())
            Text("Small things worth remembering.")
                .foregroundStyle(.secondary)
            Spacer()

            SignInWithAppleButton(.signIn) { request in
                nonce = ClueAuth.makeNonce()
                request.requestedScopes = [.email, .fullName]
                request.nonce = nonce.hashed
            } onCompletion: { result in
                Task { await finishAppleSignIn(result) }
            }
            .frame(height: 50)

            Button("Continue without an account") { model.guestMode = true }
                .buttonStyle(.glass)

            if let error {
                Text(error).font(.footnote).foregroundStyle(.red)
            }
        }
        .padding(24)
    }

    private func finishAppleSignIn(_ result: Result<ASAuthorization, any Error>) async {
        do {
            let authorization = try result.get()
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let tokenData = credential.identityToken,
                  let token = String(data: tokenData, encoding: .utf8)
            else {
                error = "Apple didn't return a sign-in token."
                return
            }
            try await model.signInWithApple(idToken: token, rawNonce: nonce.raw)
        } catch let failure as ASAuthorizationError where failure.code == .canceled {
            return
        } catch {
            self.error = "Sign-in failed. Please try again."
        }
    }
}

/// Stand-in for screens not ported yet.
struct PlaceholderScreen: View {
    var title: String
    var body: some View {
        NavigationStack { Text("Coming next").navigationTitle(title) }
    }
}

struct SettingsPlaceholder: View {
    @Environment(AppModel.self) private var model
    var body: some View {
        NavigationStack {
            List {
                if model.userId != nil {
                    Button("Sign out", role: .destructive) { Task { await model.signOut() } }
                } else {
                    Button("Sign in") { model.guestMode = false }
                }
            }
            .navigationTitle("Settings")
        }
    }
}

struct NoteEditorView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var content = ""

    var body: some View {
        NavigationStack {
            Form {
                TextField("Title", text: $title)
                TextField("Details", text: $content, axis: .vertical)
                    .lineLimit(4...12)
            }
            .navigationTitle("New note")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            await model.addNote(title: title, content: content)
                            dismiss()
                        }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty && content.isEmpty)
                }
            }
        }
    }
}
