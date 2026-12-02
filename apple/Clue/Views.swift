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
                NotesListView()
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

struct NotesListView: View {
    @Environment(AppModel.self) private var model
    @State private var notes: [Item] = []
    @State private var search = ""
    @State private var showingEditor = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(notes) { note in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            if note.isPinned { Image(systemName: "pin.fill").foregroundStyle(.orange) }
                            Text(note.title.isEmpty ? "Untitled" : note.title).font(.headline)
                        }
                        if !note.content.isEmpty {
                            Text(note.content).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                        }
                    }
                }
                .onDelete { offsets in
                    let doomed = offsets.map { notes[$0] }
                    Task { for note in doomed { await model.delete(note) } }
                }
            }
            .overlay {
                if notes.isEmpty {
                    ContentUnavailableView(search.isEmpty ? "No notes yet" : "No matches", systemImage: "note.text")
                }
            }
            .searchable(text: $search)
            .navigationTitle("Clue")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { accountMenu }
                ToolbarItem(placement: .primaryAction) {
                    Button("New note", systemImage: "plus") { showingEditor = true }
                }
            }
            .sheet(isPresented: $showingEditor) { NoteEditorView() }
            .refreshable { await model.engine.sync() }
            .task(id: QueryKey(userId: model.userId, search: search)) { await observe() }
        }
    }

    private var accountMenu: some View {
        Menu {
            Text(statusText)
            if model.userId != nil {
                Button("Sync now", systemImage: "arrow.triangle.2.circlepath") {
                    Task { await model.engine.sync() }
                }
                Button("Sign out", systemImage: "rectangle.portrait.and.arrow.right", role: .destructive) {
                    Task { await model.signOut() }
                }
            } else {
                Button("Sign in", systemImage: "person.crop.circle") { model.guestMode = false }
            }
        } label: {
            Image(systemName: model.userId == nil ? "person.crop.circle" : "person.crop.circle.fill")
        }
    }

    private var statusText: String {
        guard model.userId != nil else { return "Notes stay on this device" }
        return switch model.syncState {
        case .idle: "Signed in"
        case .syncing: "Syncing…"
        case .synced: "Up to date"
        case .pending: "Waiting to upload"
        case .offline: "Offline"
        case .error: "Sync problem, retrying"
        }
    }

    private func observe() async {
        let userId = model.userId
        let term = search
        do {
            for try await page in model.store.observe({ db in
                try Item.notePage(userId: userId, search: term, limit: 500).fetchAll(db)
            }) {
                notes = page
            }
        } catch {
            notes = []
        }
    }

    private struct QueryKey: Equatable {
        var userId: String?
        var search: String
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
