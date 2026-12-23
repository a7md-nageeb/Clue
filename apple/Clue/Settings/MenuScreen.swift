// The menu, opened from Home's menu button: the account (or a sign-up
// pitch for guests), Archive, Settings, Support Clue, and links to the
// desktop apps. Seven taps on the name and version show or hide Developer
// Tools, which then appear in Settings.
import ClueKit
import SwiftUI

/// Links the menu opens. Placeholders until the real pages exist.
enum AppLinks {
    // TODO: the App Store page, once Clue has its App Store ID.
    static let share = URL(string: "https://apps.apple.com/app/clue")!
    // TODO: the Mac and Windows download pages.
    static let macDownload = URL(string: "https://example.com/clue/mac")!
    static let windowsDownload = URL(string: "https://example.com/clue/windows")!
    /// The phone apps, offered from the desktop apps.
    static let iPhone = share
    static let android = URL(string: "https://play.google.com/store/apps/details?id=com.forgottenthings.forgotten_things")!
}

struct MenuScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @Environment(\.openURL) private var openURL
    @AppStorage("developerToolsUnlocked") private var devToolsUnlocked = false
    @State private var versionTaps = 0
    @State private var versionTapReset: Task<Void, Never>?

    @State private var pending: Int?
    @State private var showingSignIn = false
    @State private var showingSupport = false
    @State private var signOutPending: Int?
    @State private var removeLocalData = false
    /// The scroll view's height, so the desktop links sit at the bottom when
    /// everything fits and simply follow the rest when it doesn't.
    @State private var viewport: CGFloat = 0

    private var dark: Bool { scheme == .dark }
    private var text: Color { dark ? .white : Palette.charcoal900 }
    private var muted: Color { dark ? .white(0.5) : Palette.charcoal400 }
    private var secondary: Color { dark ? .white(0.58) : Palette.charcoal500 }

    /// GlassPage's own padding above and below the content.
    #if os(iOS)
    private let chrome: CGFloat = 16 + 32
    #else
    private let chrome: CGFloat = 84 + 32 + 28
    #endif
    private let bottomReach: CGFloat = 24

    var body: some View {
        GlassPage(title: "Menu", headerTop: 8, headerBottom: 12, contentTop: 84) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 12) {
                    accountCard
                    navCard(icon: "archive", title: "archive.pageTitle") { model.path.append(.archive) }
                    navCard(icon: "gear", title: "Settings") { model.path.append(.settings) }
                    desktopSection
                    supportSection
                }
                Spacer(minLength: 32)
                versionLine
            }
            // Reaches 24pt into GlassPage's bottom padding, so the version
            // line sits just above the home indicator, as in the design.
            .frame(minHeight: max(0, viewport - chrome + bottomReach), alignment: .top)
            .padding(.bottom, -bottomReach)
            .background(alignment: .top) {
                Color.clear
                    .containerRelativeFrame(.vertical)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { viewport = $0 }
                    .allowsHitTesting(false)
            }
        }
        .task(id: model.userId) { await observePending() }
        .clueBottomSheet(isPresented: $showingSignIn) {
            SignInSheet(onClose: { showingSignIn = false })
        }
        .clueBottomSheet(isPresented: Binding(get: { signOutPending != nil }, set: { if !$0 { signOutPending = nil } })) {
            signOutSheet
        }
        .clueBottomSheet(isPresented: $showingSupport, backdrop: AnyView(SupportSky())) {
            SupportSheet(onClose: { showingSupport = false })
        }
    }

    // MARK: Account

    @ViewBuilder
    private var accountCard: some View {
        if let userId = model.userId {
            SettingsCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        badge(ClueIcon.item("person-check").icon(24, Palette.green), tint: Palette.green)
                        VStack(alignment: .leading, spacing: 0) {
                            // The email is the account's own; only the fallback is ours.
                            (model.accountEmail.map { Text(verbatim: $0) } ?? Text("No email"))
                                .font(.nunito(16, 600)).foregroundStyle(text).lineLimit(1)
                            Text(verbatim: model.accountProviderLabel)
                                .font(.nunito(16)).foregroundStyle(secondary).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    HStack(spacing: 8) {
                        ClueIcon.item("cloud").icon(20, Palette.primaryOcean)
                        Text(verbatim: model.syncStatus(userId, pending: pending))
                            .font(.nunito(14, 500)).foregroundStyle(secondary).lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        SecondaryButton(action: { Task { await confirmSignOut(userId) } }) {
                            // The app's plain secondary button, like Cancel, in red.
                            Text("Sign out").font(.nunito(16, 700)).foregroundStyle(dark ? Palette.coral : Palette.coral600)
                                .padding(.horizontal, 16)
                        }
                        .fixedSize(horizontal: true, vertical: false)
                        .frame(height: 40)
                    }
                }
            }
        } else {
            SettingsCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top, spacing: 12) {
                        badge(ClueIcon.item("cloud").icon(24, Palette.primaryOcean))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Sync across your devices").font(.nunito(16, 700)).foregroundStyle(text)
                            Text("Create a free account to back up your clues and use them anywhere.")
                                .font(.nunito(14)).foregroundStyle(secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    PrimaryButton(action: { showingSignIn = true }) {
                        Text("Sign up or sign in").font(.nunito(16, 700)).foregroundStyle(Palette.charcoal50)
                    }
                    .frame(height: 44)
                }
            }
        }
    }

    /// The tinted square behind the account icon.
    private func badge(_ icon: some View, tint: Color = Palette.primaryOcean) -> some View {
        icon
            .frame(width: 40, height: 40)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tint.opacity(dark ? 0.18 : 0.15)))
    }

    // MARK: Pieces

    private func navCard(icon: String, title: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        SettingsCard(height: 50) {
            Button(action: action) {
                HStack(spacing: 12) {
                    ClueIcon.line(icon).icon(24, muted)
                    Text(title).font(.nunito(16, 600)).foregroundStyle(text).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
        }
    }

    private var supportSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Support Clue").font(.nunito(16, 700)).foregroundStyle(muted)
            SettingsCard {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top, spacing: 12) {
                        ClueIcon.line("hand-heart").icon(24, muted)
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Enjoying Clue?").font(.nunito(16, 600)).foregroundStyle(text)
                            Text("Share it with a friend or leave a tip.").font(.nunito(14)).foregroundStyle(secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    PrimaryButton(action: { showingSupport = true }) {
                        HStack(spacing: 8) {
                            ClueIcon.line("heart").icon(20, Palette.charcoal50)
                            Text("Support Clue").font(.nunito(16, 700)).foregroundStyle(Palette.charcoal50)
                        }
                    }
                    .frame(height: 44)
                }
            }
        }
    }

    /// The other apps: the desktop ones on a phone, the phone ones on the Mac.
    private var desktopSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            #if os(iOS)
            Text("Clue on your computer").font(.nunito(16, 700)).foregroundStyle(muted)
            HStack(spacing: 8) {
                appButton("Mac OS", url: AppLinks.macDownload) {
                    // Drawn in the same box as the Windows logo beside it.
                    Image("apple_logo").resizable().frame(width: 20, height: 20).foregroundStyle(text)
                }
                appButton("Windows", url: AppLinks.windowsDownload) {
                    ClueIcon.item("logo-windows").icon(20, text)
                }
            }
            #else
            Text("Clue on your phone").font(.nunito(16, 700)).foregroundStyle(muted)
            HStack(spacing: 8) {
                appButton("iPhone", url: AppLinks.iPhone) {
                    Image(systemName: "apple.logo").font(.system(size: 18, weight: .medium)).foregroundStyle(text)
                }
                appButton("Android", url: AppLinks.android) {
                    ClueIcon.item("logo-google-play").icon(20, text)
                }
            }
            #endif
        }
    }

    private func appButton(_ title: LocalizedStringKey, url: URL, @ViewBuilder icon: () -> some View) -> some View {
        SecondaryButton(action: { openURL(url) }) {
            HStack(spacing: 8) {
                icon()
                Text(title).font(.nunito(16, 700)).foregroundStyle(text)
            }
        }
        .frame(height: 44)
    }

    @ViewBuilder
    private var versionLine: some View {
        if let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String {
            Text("Ahmed Nageeb · v\(version)")
                .font(.nunito(12, 600))
                .foregroundStyle(dark ? .white(0.38) : Palette.ocean900.opacity(0.45))
                .frame(maxWidth: .infinity)
                .padding(.top, 4)
                .padding(.bottom, 8)
                .contentShape(Rectangle())
                // Seven taps show or hide Developer Tools in Settings.
                .onTapGesture { tapVersion() }
        }
    }

    /// Counts quick taps on the version; the seventh shows or hides Developer
    /// Tools. A pause of over a second starts the count again.
    private func tapVersion() {
        versionTaps += 1
        versionTapReset?.cancel()
        versionTapReset = Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { versionTaps = 0 }
        }
        guard versionTaps >= 7 else { return }
        versionTaps = 0
        withAnimation(.snappy) { devToolsUnlocked.toggle() }
        model.toasts.show(devToolsUnlocked ? String(localized: "Developer Tools unlocked.") : String(localized: "Developer Tools hidden."))
    }

    // MARK: Sign out

    private func confirmSignOut(_ userId: String) async {
        removeLocalData = false
        signOutPending = (try? await model.store.pendingCount(userId: userId)) ?? 0
    }

    private var signOutSheet: some View {
        let count = signOutPending ?? 0
        return VStack(alignment: .leading, spacing: 16) {
            Text("Sign out").font(.nunito(20, 700)).foregroundStyle(dark ? .white : Palette.ocean900)
            Button {
                removeLocalData.toggle()
            } label: {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: removeLocalData ? "checkmark.square.fill" : "square")
                        .font(.system(size: 20))
                        .foregroundStyle(removeLocalData ? Palette.primaryOcean : muted)
                    Text("Remove this account’s notes from this device")
                        .font(.nunito(16, 500))
                        .foregroundStyle(text)
                        .multilineTextAlignment(.leading)
                }
            }
            .buttonStyle(PressStyle())
            if removeLocalData {
                // One plural-ready key: English one reads "One note has unsynced changes. …"
                (count == 0 ? Text("You can download your synced notes again after signing in.")
                     : Text("\(count) notes have unsynced changes. Removing local data permanently discards those changes."))
                    .font(.nunito(14))
                    .foregroundStyle(count == 0 ? secondary : dark ? Palette.coral : Palette.coral600)
            }
            HStack(spacing: 12) {
                SecondaryButton(action: { signOutPending = nil }) {
                    Text("Cancel").font(.nunito(16, 700)).foregroundStyle(dark ? .white : Palette.ocean900)
                }
                .frame(height: 48)
                PrimaryButton(color: removeLocalData ? Palette.coral : Palette.ocean300, action: {
                    let remove = removeLocalData
                    signOutPending = nil
                    Task { await model.signOut(removeLocalData: remove, approvedPending: count) }
                }) {
                    Text(removeLocalData ? "Sign out and remove" : "Sign out")
                        .font(.nunito(16, 700)).foregroundStyle(Palette.charcoal50)
                }
                .frame(height: 48)
            }
            .padding(.top, 8)
        }
        .padding(4)
        .animation(.easeOut(duration: 0.2), value: removeLocalData)
    }

    // MARK: Data

    private func observePending() async {
        guard let userId = model.userId else { pending = 0; return }
        do {
            for try await count in model.store.observe({ db in
                try Item.pendingCount(db, userId: userId)
            }) {
                pending = count
            }
        } catch {}
    }
}

extension AppModel {
    /// The sync line under the account, also used by Settings' Cloud sync row.
    func syncStatus(_ userId: String, pending: Int?) -> String {
        // One plural-ready key: English one reads "1 note to sync".
        let pendingLabel: String? = switch pending {
        case let count? where count > 0: String(localized: "\(count) notes to sync")
        default: nil
        }
        switch syncState {
        case .syncing: return String(localized: "Syncing...")
        case .offline: return pendingLabel.map { String(localized: "Offline · \($0)") } ?? String(localized: "Offline")
        case .error: return pendingLabel.map { String(localized: "Sync failed · \($0)") } ?? String(localized: "Sync failed")
        case .pending: return pendingLabel ?? String(localized: "Sync pending")
        case .idle, .synced:
            if let pendingLabel { return pendingLabel }
            if pending == nil { return String(localized: "Checking sync status...") }
            if let last = lastSyncedAt(userId) {
                // English keeps its lowercase "3:45 pm"; other languages
                // get their own time format (Arabic shows "٣:٤٥ م").
                let formatter = DateFormatter()
                formatter.locale = .current
                formatter.setLocalizedDateFormatFromTemplate("h:mm a")
                let time = formatter.string(from: last).lowercased()
                return String(localized: "Last synced \(time)")
            }
            return String(localized: "Waiting for first sync")
        }
    }
}
