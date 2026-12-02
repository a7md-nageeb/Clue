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
struct AppLockGate: ViewModifier {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var unlocked = false
    @State private var authenticating = false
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
        let blocked = model.biometricsEnabled && (!unlocked || !foreground)
        ZStack {
            content
                .opacity(blocked ? 0 : 1)
                .allowsHitTesting(!blocked)
                .accessibilityHidden(blocked)
            if blocked {
                Palette.lightBackground
                    .ignoresSafeArea()
                    .overlay {
                        if foreground && !authenticating { lockScreen }
                    }
            }
        }
        #if os(macOS)
        // Like main.dart on desktop: lock as soon as Clue loses focus, and
        // unlock from the button rather than prompting on every return.
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            appActive = false
            guard !authenticating else { return }
            generation += 1
            unlocked = false
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            appActive = true
        }
        #else
        .onChange(of: scenePhase) { _, phase in
            if phase == .background {
                generation += 1
                unlocked = false
            } else if phase == .active, model.biometricsEnabled, !unlocked {
                authenticate()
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

    private var lockScreen: some View {
        VStack(spacing: 0) {
            Image(systemName: "lock.fill")
                .font(.system(size: 54))
                .frame(width: 64, height: 64)
                .foregroundStyle(Palette.charcoal900)
            Text("Clue is locked")
                .font(.nunito(22, 500))
                .foregroundStyle(Palette.charcoal900)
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
        let started = generation
        let context = LAContext()
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Please authenticate to access your micro-reminders.") { success, _ in
            Task { @MainActor in
                authenticating = false
                unlocked = success && started == generation
            }
        }
    }
}
