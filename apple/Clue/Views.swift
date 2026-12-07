// The root: launch splash, app lock and the switch between sign-in and
// home, matching lib/main.dart and lib/core/widgets/brand_splash.dart.
import ClueKit
import LocalAuthentication
import SwiftUI
#if os(macOS)
import AppKit
#endif

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            switch model.phase {
            case .loading:
                Palette.primaryOcean.ignoresSafeArea()
            case .failed(let message):
                ContentUnavailableView("Something went wrong", systemImage: "exclamationmark.triangle", description: Text(message))
            case .ready:
                if model.userId != nil || model.guestMode {
                    HomeView()
                } else {
                    AuthScreen()
                }
            }
        }
        .modifier(AppLockGate())
        .overlay { BrandSplash() }
    }
}

/// The ocean splash with the logo, held 900 ms and faded over 420 ms.
struct BrandSplash: View {
    @State private var visible = true
    @State private var opacity = 1.0

    var body: some View {
        if visible {
            ZStack {
                Palette.primaryOcean
                Image("clue_logo").resizable().scaledToFit().frame(height: 72).padding(.horizontal, 48)
            }
            .ignoresSafeArea()
            .opacity(opacity)
            .allowsHitTesting(false)
            .task {
                try? await Task.sleep(for: .milliseconds(900))
                withAnimation(.easeInOut(duration: 0.42)) { opacity = 0 } completion: { visible = false }
            }
        }
    }
}

/// Hides the app behind a lock screen while biometric lock is on and the
/// app hasn't been unlocked since it last went to the background.
///
/// Like other apps with a lock: the cover is the plain page background and
/// stays still while the system's Face ID or Touch ID prompt is up (the prompt
/// makes the scene inactive, which is not leaving the app). The lock text and
/// button only appear once a prompt was cancelled or failed, and the app
/// fades in when the unlock succeeds.
struct AppLockGate: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var scheme
    @State private var unlocked = false
    @State private var authenticating = false
    /// Set from the start of a prompt until the app is active again after it,
    /// so the prompt coming and going doesn't flash the privacy cover.
    @State private var prompting = false
    /// A prompt was cancelled or failed: show the lock text and button.
    @State private var failed = false
    /// Bumped on every trip to the background, so a Face ID result that
    /// finishes late can't unlock a newer session.
    @State private var generation = 0
    #if os(macOS)
    @State private var appActive = NSApplication.shared.isActive
    #endif

    func body(content: Content) -> some View {
        #if os(macOS)
        let foreground = appActive
        #else
        let foreground = scenePhase == .active
        #endif
        let blocked = model.biometricsEnabled && (!unlocked || (!foreground && !prompting))
        ZStack {
            content
                .opacity(blocked ? 0 : 1)
                .allowsHitTesting(!blocked)
                .accessibilityHidden(blocked)
            if blocked {
                Palette.background(scheme == .dark)
                    .ignoresSafeArea()
                    .overlay {
                        if showsLockScreen { lockScreen.transition(.opacity) }
                    }
                    .transition(.opacity)
            }
        }
        #if os(macOS)
        // Like main.dart on desktop: lock as soon as Clue loses focus, and
        // unlock from the button rather than prompting on every return.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            appActive = false
            guard !authenticating, !prompting else { return }
            generation += 1
            unlocked = false
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            appActive = true
            if !authenticating { prompting = false }
        }
        #else
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background:
                generation += 1
                unlocked = false
                failed = false
                prompting = false
            case .active:
                if !authenticating { prompting = false }
                if model.biometricsEnabled, !unlocked, !failed { authenticate() }
            default:
                break
            }
        }
        #endif
        .onChange(of: model.biometricsEnabled) { _, enabled in
            // Turning the lock on in Settings already checked the user.
            unlocked = enabled && foreground
        }
        .task {
            if model.biometricsEnabled { authenticate() }
        }
    }

    private var showsLockScreen: Bool {
        #if os(macOS)
        // The Mac doesn't prompt on its own, so the button is always there.
        true
        #else
        failed && !authenticating
        #endif
    }

    private var lockScreen: some View {
        VStack(spacing: 0) {
            Image(systemName: "lock.fill")
                .font(.system(size: 54))
                .frame(width: 64, height: 64)
                .foregroundStyle(scheme == .dark ? Palette.charcoal50 : Palette.charcoal900)
            Text("Clue is locked")
                .font(.nunito(22, 500))
                .foregroundStyle(scheme == .dark ? Palette.charcoal50 : Palette.charcoal900)
                .padding(.top, 16)
            PrimaryButton(action: authenticate) {
                Text("Unlock Clue")
                    .font(.nunito(16, 700))
                    .foregroundStyle(Palette.charcoal50)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 14)
            }
            .fixedSize()
            .padding(.top, 24)
        }
        .padding(24)
    }

    private func authenticate() {
        guard !authenticating else { return }
        authenticating = true
        prompting = true
        let started = generation
        let context = LAContext()
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Please authenticate to access your micro-reminders.") { success, _ in
            Task { @MainActor in
                authenticating = false
                let ok = success && started == generation
                #if os(macOS)
                if NSApplication.shared.isActive { prompting = false }
                #else
                if scenePhase == .active { prompting = false }
                #endif
                withAnimation(.easeOut(duration: ok ? 0.25 : 0.15)) {
                    unlocked = ok
                    failed = !ok
                }
            }
        }
    }
}
