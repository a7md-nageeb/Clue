// The root: launch splash, app lock and the switch between sign-in and
// home.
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
        // Settles from 103% as the splash lifts, so it feels like moving into
        // the app. Larger, not smaller, so the screen edges never show
        // through. A transform only: nothing lays out again.
        .scaleEffect(1 + 0.03 * (1 - SplashState.shared.exit))
        .overlay { BrandSplash() }
    }
}

/// Whether the launch splash has started to lift. The splash plays the logo's
/// intro, so the intro screen behind it starts with the logo finished.
@MainActor @Observable
final class SplashState {
    static let shared = SplashState()
    var lifted = false
    /// iOS restored the window and the splash didn't play: its screenshot
    /// of the list was just on screen, so the list shows without a stagger.
    var skipped = false
    /// How far the splash's exit has gone, 0 to 1; 1 when there's no splash.
    var exit = 1.0
}

/// The ocean splash: the logo plays its intro, holds a beat, then zooms
/// through: the logo grows, blurs and fades, and 60 ms later the blue fades
/// while the app behind settles from 103%. About 480 ms in all. Only the small
/// logo is blurred (blurring the solid blue would show nothing), so it stays
/// cheap. With Reduce Motion it's the plain 420 ms fade.
///
/// Not when iOS restores the window: after stopping Clue in the background
/// (for memory, or a relaunch from Xcode), iOS shows its last screenshot of
/// the app while it starts again, and a splash on top of that would flash
/// home → splash → home. Scene storage comes back in exactly that case and is
/// cleared when the app is swiped away, so it remembers that the splash played.
struct BrandSplash: View {
    @SceneStorage("brandSplashPlayed") private var played = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = true
    @State private var opacity = 1.0
    @State private var logoOut = false

    var body: some View {
        ZStack {
            if visible && !played {
                ZStack {
                    Palette.primaryOcean
                    AnimatedClueLogo(height: 72).padding(.horizontal, 48)
                        .scaleEffect(logoOut ? 1.14 : 1)
                        .blur(radius: logoOut ? 10 : 0)
                        .opacity(logoOut ? 0 : 1)
                }
                .ignoresSafeArea()
                .opacity(opacity)
                .allowsHitTesting(false)
                .task {
                    let splash = SplashState.shared
                    if !reduceMotion { splash.exit = 0 }
                    try? await Task.sleep(for: AnimatedClueLogo.duration + .milliseconds(300))
                    splash.lifted = true
                    let done = {
                        visible = false
                        played = true
                    }
                    if reduceMotion {
                        withAnimation(.easeInOut(duration: 0.42)) { opacity = 0 } completion: { done() }
                        return
                    }
                    withAnimation(.easeIn(duration: 0.38)) { logoOut = true }
                    withAnimation(.easeInOut(duration: 0.42).delay(0.06)) {
                        opacity = 0
                        splash.exit = 1
                    } completion: { done() }
                }
            }
        }
        // A restored window skips the splash; let the intro screen go on.
        .onAppear {
            guard played else { return }
            SplashState.shared.skipped = true
            SplashState.shared.lifted = true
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
        // On the Mac: lock as soon as Clue loses focus, and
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
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: String(localized: "Please authenticate to access your micro-reminders.")) { success, error in
            let cancelled = [LAError.userCancel, .systemCancel, .appCancel].contains((error as? LAError)?.code)
            Task { @MainActor in
                authenticating = false
                let ok = success && started == generation
                #if os(macOS)
                if NSApplication.shared.isActive { prompting = false }
                #else
                if scenePhase == .active { prompting = false }
                #endif
                if !ok, !cancelled { Haptics.error() }
                withAnimation(.easeOut(duration: ok ? 0.25 : 0.15)) {
                    unlocked = ok
                    failed = !ok
                }
            }
        }
    }
}
