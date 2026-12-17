// Sign-in: the brand logo on ocean, then a glass sheet that slides
// up with Google, Apple, email and guest options. Email slides in sideways.
import AuthenticationServices
import ClueSupabase
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

private let signInCoral = Color(argb: 0xFF992929)

/// The sign-in colors, light or dark. The first-run screen is always light;
/// Settings' sign-in sheet follows the app.
private struct AuthInk {
    var dark: Bool
    var coral: Color { dark ? Palette.coral : signInCoral }
    var blue: Color { dark ? Palette.ocean300 : Palette.primaryOcean }
    var text: Color { dark ? .white : Palette.charcoal900 }
    var muted: Color { dark ? .white(0.58) : Palette.charcoal500 }
    var placeholder: Color { dark ? .white(0.38) : Palette.charcoal400 }
    var rule: Color { dark ? .white(0.12) : Palette.ocean100 }
    var or: Color { dark ? Palette.ocean300 : Palette.primaryOcean }
    var toggle: Color { dark ? .white : Palette.ocean900 }
}
private let buttonHeight: CGFloat = 56
private let motion = Animation.timingCurve(0.33, 1, 0.68, 1, duration: 1.0)

struct AuthScreen: View {
    @State private var revealed = false
    @State private var showingEmail = false
    private let splash = SplashState.shared
    /// Plays the logo's intro here only without a splash (e.g. after signing
    /// out); at launch the splash has just played it.
    @State private var logoIntro = SplashState.shared.lifted
    /// The tagline waits for the logo, then fades in out of a blur like the wordmark.
    @State private var taglineShown = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let bottom = geo.safeAreaInsets.bottom
            let body = geo.size.height
            // Tall enough for the guest note's two lines.
            let signInHeight = min(372, body * 0.7)
            let emailHeight = min(400, body * 0.7)
            let content = showingEmail ? emailHeight : signInHeight
            let sheetHeight = content + 32 + bottom

            ZStack(alignment: .bottom) {
                Palette.primaryOcean.ignoresSafeArea()

                branding
                    .padding(.horizontal, 48)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .padding(.bottom, revealed ? sheetHeight - bottom : 0)

                sheet(width: geo.size.width, height: content, bottom: bottom)
                    .offset(y: revealed ? 0 : sheetHeight)
                    .allowsHitTesting(revealed)
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .preferredColorScheme(.light)
        .task(id: splash.lifted) {
            // Once the launch splash lifts, the sheet rises: straight away
            // when the splash played the logo, else as the logo settles.
            guard splash.lifted else { return }
            if logoIntro { try? await Task.sleep(for: AnimatedClueLogo.duration - .milliseconds(200)) }
            withAnimation(motion) { revealed = true }
            // The tagline once the logo has finished.
            if logoIntro { try? await Task.sleep(for: .milliseconds(200)) }
            withAnimation(.easeOut(duration: 0.9)) { taglineShown = true }
        }
    }

    private var branding: some View {
        VStack(spacing: 12) {
            AnimatedClueLogo(height: 96, intro: logoIntro, ready: splash.lifted)
            Text("Fast access to every clue you need")
                .font(.nunito(18, 500))
                .tracking(-0.25)
                .foregroundStyle(Palette.charcoal50)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .opacity(taglineShown ? 1 : 0)
                .blur(radius: taglineShown || reduceMotion ? 0 : 7)
        }
    }

    private func sheet(width: CGFloat, height: CGFloat, bottom: CGFloat) -> some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32)
        return SignInOptions(showsGuest: true, showingEmail: $showingEmail, slide: width)
        .frame(width: width - 32, height: height, alignment: .top)
        .clipped()
        .padding(EdgeInsets(top: 16, leading: 16, bottom: bottom + 16, trailing: 16))
        .clueGlass(shape)
        .environment(\.colorScheme, .light)
    }

}

/// Google, Apple and email (which slides in sideways), plus Continue as Guest
/// on the first-run screen. Settings' Sign in shows it in a sheet without the
/// guest option.
struct SignInOptions: View {
    var showsGuest: Bool
    @Binding var showingEmail: Bool
    /// How far the options and the email form slide.
    var slide: CGFloat

    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    private var ink: AuthInk { AuthInk(dark: scheme == .dark) }
    @State private var googleLoading = false
    @State private var appleLoading = false
    @State private var appleNonce = ClueAuth.makeNonce()
    @State private var appleCoordinator: AppleSignInCoordinator?

    var body: some View {
        ZStack(alignment: .top) {
            signInContent
                .offset(x: showingEmail ? -slide : 0)
                .allowsHitTesting(!showingEmail)
            EmailAuthContent(onBack: { withAnimation(motion) { showingEmail = false } })
                .offset(x: showingEmail ? 0 : slide)
                .allowsHitTesting(showingEmail)
        }
    }

    private var signInContent: some View {
        VStack(spacing: 16) {
            socialButton("Continue with Google", icon: Image("google_logo"), loading: googleLoading) {
                #if os(macOS)
                Task { await signInInBrowser(.google) }
                #else
                Task { await signInWithGoogle() }
                #endif
            }
            // Apple's own logo (SF Symbols), as its sign-in guidelines ask.
            socialButton("Continue with Apple", icon: Image(systemName: "apple.logo"), loading: appleLoading) {
                #if os(macOS)
                Task { await signInInBrowser(.apple) }
                #else
                if Self.appleSignInEnabled {
                    signInWithApple()
                } else {
                    model.toasts.show(String(localized: "Apple Sign-In is not available yet."), isSuccess: false)
                }
                #endif
            }
            SecondaryButton(action: { withAnimation(motion) { showingEmail = true } }) {
                HStack(spacing: 12) {
                    ClueIcon.item("envelope-simple").icon(24, ink.blue)
                    Text("Continue with email").font(.nunito(16, 700)).foregroundStyle(ink.blue)
                }
            }
            .frame(height: buttonHeight)
            if showsGuest {
            HStack(spacing: 8) {
                Rectangle().fill(ink.rule).frame(height: 2)
                Text("OR").font(.nunito(16, 700)).foregroundStyle(ink.or)
                Rectangle().fill(ink.rule).frame(height: 2)
            }
            VStack(spacing: 8) {
                SecondaryButton(action: { model.guestMode = true }) {
                    Text("Continue as Guest").font(.nunito(16, 700)).foregroundStyle(ink.coral)
                }
                .frame(height: buttonHeight)
                Text("Your clues stay on this device only and won’t sync with other devices")
                    .font(.nunito(13))
                    .foregroundStyle(ink.muted)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
            }
            }
        }
    }

    private func socialButton(_ label: LocalizedStringKey, icon: Image, loading: Bool, action: @escaping () -> Void) -> some View {
        PrimaryButton(action: { if !googleLoading && !appleLoading { action() } }) {
            HStack(spacing: 8) {
                if loading {
                    ProgressView().tint(Palette.charcoal50)
                } else {
                    icon.icon(24, Palette.charcoal50)
                    Text(label).font(.nunito(16, 700)).foregroundStyle(Palette.charcoal50)
                }
            }
        }
        .frame(height: buttonHeight)
    }

    // MARK: Sign in

    #if os(macOS)
    /// The Mac signs in through the browser.
    private func signInInBrowser(_ provider: ClueAuth.BrowserProvider) async {
        let name = provider == .google ? "Google" : "Apple"
        if provider == .google { googleLoading = true } else { appleLoading = true }
        defer { googleLoading = false; appleLoading = false }
        do {
            try await model.signInInBrowser(provider)
            model.toasts.show(String(localized: "Signed in with \(name)!"))
        } catch ClueAuth.BrowserSignInFailure.timedOut {
            model.toasts.show(String(localized: "\(name) Sign-In timed out. Complete sign-in in your browser and try again."), isSuccess: false)
        } catch ClueAuth.BrowserSignInFailure.couldNotListen {
            model.toasts.show(String(localized: "Couldn’t start \(name) Sign-In. Quit other copies of Clue and try again."), isSuccess: false)
        } catch {
            model.toasts.show(String(localized: "\(name) Sign-In failed. Please try again."), isSuccess: false)
        }
    }
    #endif

    private func signInWithGoogle() async {
        #if !os(macOS)
        guard let controller = topViewController() else { return }
        googleLoading = true
        defer { googleLoading = false }
        do {
            try await model.signInWithGoogle(presenting: controller)
            model.toasts.show(String(localized: "Signed in with Google!"))
        } catch ClueAuth.GoogleSignInFailure.notConfigured {
            model.toasts.show(String(localized: "Google Sign-In isn’t configured for this build."), isSuccess: false)
        } catch ClueAuth.GoogleSignInFailure.canceled {
            model.toasts.show(String(localized: "Google Sign-In was cancelled."), isSuccess: false)
        } catch {
            model.toasts.show(String(localized: "Google Sign-In failed. Please try again."), isSuccess: false)
        }
        #endif
    }

    /// Off until the app is signed by a paid developer team: personal teams
    /// can't have the Sign in with Apple capability. Turning it on also needs
    /// `com.apple.developer.applesignin` back in Config/Clue.entitlements.
    static let appleSignInEnabled = false

    private func signInWithApple() {
        appleNonce = ClueAuth.makeNonce()
        let request = ASAuthorizationAppleIDProvider().createRequest()
        request.requestedScopes = [.email, .fullName]
        request.nonce = appleNonce.hashed
        let coordinator = AppleSignInCoordinator { result in
            Task { await finishAppleSignIn(result) }
        }
        appleCoordinator = coordinator
        appleLoading = true
        let controller = ASAuthorizationController(authorizationRequests: [request])
        controller.delegate = coordinator
        controller.presentationContextProvider = coordinator
        controller.performRequests()
    }

    private func finishAppleSignIn(_ result: Result<ASAuthorization, any Error>) async {
        defer {
            appleLoading = false
            appleCoordinator = nil
        }
        do {
            let authorization = try result.get()
            guard let credential = authorization.credential as? ASAuthorizationAppleIDCredential,
                  let data = credential.identityToken,
                  let token = String(data: data, encoding: .utf8)
            else { throw ClueAuth.GoogleSignInFailure.noToken }
            try await model.signInWithApple(idToken: token, rawNonce: appleNonce.raw)
            model.toasts.show(String(localized: "Signed in with Apple!"))
        } catch let error as ASAuthorizationError where error.code == .canceled {
            model.toasts.show(String(localized: "Apple Sign-In was cancelled"), isSuccess: false)
        } catch {
            model.toasts.show(String(localized: "Apple Sign-In failed. Please try again."), isSuccess: false)
        }
    }
}

/// Settings' Sign in for a guest: the sign-in options in the app's bottom
/// sheet, without the guest option or the first-run splash. It closes itself
/// once signed in.
struct SignInSheet: View {
    var onClose: () -> Void

    @Environment(AppModel.self) private var model
    @State private var showingEmail = false

    var body: some View {
        VStack(spacing: 0) {
            if !showingEmail {
                ClueSheetHeader(
                    icon: "person-plus",
                    title: "Sign in",
                    message: "Sync your clues across your devices."
                )
                .padding(.bottom, 24)
                .transition(.opacity)
            }
            GeometryReader { geo in
                SignInOptions(showsGuest: false, showingEmail: $showingEmail, slide: geo.size.width + 32)
            }
            // The options or the email form, whichever shows.
            .frame(height: showingEmail ? 400 : 3 * buttonHeight + 2 * 16)
        }
        .clipped()
        .animation(motion, value: showingEmail)
        .onChange(of: model.userId) { _, id in
            if id != nil { onClose() }
        }
    }
}

/// Bridges ASAuthorizationController's delegate to a closure.
final class AppleSignInCoordinator: NSObject, ASAuthorizationControllerDelegate,
    ASAuthorizationControllerPresentationContextProviding {
    private let completion: (Result<ASAuthorization, any Error>) -> Void

    init(completion: @escaping (Result<ASAuthorization, any Error>) -> Void) {
        self.completion = completion
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithAuthorization authorization: ASAuthorization) {
        completion(.success(authorization))
    }

    func authorizationController(controller: ASAuthorizationController, didCompleteWithError error: any Error) {
        completion(.failure(error))
    }

    func presentationAnchor(for controller: ASAuthorizationController) -> ASPresentationAnchor {
        #if canImport(UIKit)
        topViewController()?.view.window ?? ASPresentationAnchor()
        #else
        NSApp.keyWindow ?? ASPresentationAnchor()
        #endif
    }
}

#if canImport(UIKit)
func topViewController() -> UIViewController? {
    let scene = UIApplication.shared.connectedScenes.first { $0.activationState == .foregroundActive } as? UIWindowScene
    var top = scene?.keyWindow?.rootViewController
    while let presented = top?.presentedViewController { top = presented }
    return top
}
#endif

// MARK: Email

private struct EmailAuthContent: View {
    var onBack: () -> Void

    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    private var ink: AuthInk { AuthInk(dark: scheme == .dark) }
    @State private var isSignUp = false
    @State private var email = ""
    @State private var password = ""
    @State private var emailError: String?
    @State private var passwordError: String?
    @State private var loading = false
    @FocusState private var focus: Field?

    private enum Field { case email, password }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                SecondaryButton(action: {
                    focus = nil
                    onBack()
                }) {
                    ClueIcon.line("arrow-left").icon(24, ink.text)
                    .flipsForRightToLeftLayoutDirection(true)
                }
                .frame(width: 48, height: 48)
                Text("Sign in with email")
                    .font(.nunito(24, 700))
                    .tracking(-0.06)
                    .foregroundStyle(ink.text)
                    .frame(maxWidth: .infinity)
                Color.clear.frame(width: 48, height: 48)
            }

            ModeToggle(isSignUp: $isSignUp).padding(.top, 16)

            field(icon: "envelope-simple", placeholder: "Email", text: $email, error: emailError, secure: false)
                .focused($focus, equals: .email)
                .textContentType(.emailAddress)
                .emailKeyboard()
                .submitLabel(.next)
                .onSubmit { focus = .password }
                .padding(.top, 32)
            field(icon: "lock-locked", placeholder: "Password", text: $password, error: passwordError, secure: true)
                .focused($focus, equals: .password)
                .textContentType(isSignUp ? .newPassword : .password)
                .submitLabel(.done)
                .onSubmit { Task { await submit() } }
                .padding(.top, 16)

            PrimaryButton(action: { Task { await submit() } }) {
                if loading {
                    ProgressView().tint(Palette.charcoal50)
                } else {
                    Text(isSignUp ? "Create Account" : "Sign in").font(.nunito(16, 700)).foregroundStyle(Palette.charcoal50)
                }
            }
            .frame(height: buttonHeight)
            .padding(.top, 32)
        }
    }

    @ViewBuilder
    private func field(icon: String, placeholder: LocalizedStringKey, text: Binding<String>, error: String?, secure: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ClueIcon.item(icon).icon(24, ink.coral)
                Group {
                    if secure {
                        SecureField("", text: text, prompt: prompt(placeholder))
                    } else {
                        TextField("", text: text, prompt: prompt(placeholder))
                            .capitalization(.never)
                            .autocorrectionDisabled()
                    }
                }
                .font(.nunito(16, 500))
                .foregroundStyle(ink.text)
                .tint(ink.text)
            }
            .padding(.horizontal, 16)
            .frame(height: 56)
            .glassCapsule(interactive: false)
            if let error {
                Text(error).font(.nunito(12)).foregroundStyle(Palette.coral600).padding(.leading, 16)
            }
        }
    }

    private func prompt(_ text: LocalizedStringKey) -> Text {
        Text(text).font(.nunito(16, 500)).foregroundStyle(ink.placeholder)
    }

    private func submit() async {
        guard !loading else { return }
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        emailError = address.isEmpty ? String(localized: "Please enter your email")
            : address.wholeMatch(of: /[\w\-.]+@([\w-]+\.)+[\w-]{2,4}/) == nil ? String(localized: "Please enter a valid email address") : nil
        passwordError = password.isEmpty ? String(localized: "Please enter your password")
            : password.count < 6 ? String(localized: "Password must be at least 6 characters") : nil
        guard emailError == nil, passwordError == nil else { return }

        loading = true
        defer { loading = false }
        do {
            if isSignUp {
                try await model.signUp(email: address, password: password)
                model.toasts.show(String(localized: "Account created! Check your email for verification."))
                withAnimation(.timingCurve(0.33, 1, 0.68, 1, duration: 0.25)) { isSignUp = false }
            } else {
                try await model.signIn(email: address, password: password)
                model.toasts.show(String(localized: "Welcome back!"))
            }
        } catch {
            model.toasts.show(error.localizedDescription, isSuccess: false)
        }
    }
}

/// The Sign in / Create Account pill switch.
private struct ModeToggle: View {
    @Binding var isSignUp: Bool
    @Environment(\.colorScheme) private var scheme
    private var ink: AuthInk { AuthInk(dark: scheme == .dark) }

    var body: some View {
        GeometryReader { geo in
            let segment = (geo.size.width - 8 - 12) / 2
            ZStack(alignment: .leading) {
                Color.clear.glassCapsule(interactive: false)
                PrimaryButtonSurface()
                    .frame(width: segment)
                    .padding(4)
                    .offset(x: isSignUp ? segment + 12 : 0)
                HStack(spacing: 12) {
                    label("Sign in", active: !isSignUp) { isSignUp = false }
                    label("Create Account", active: isSignUp) { isSignUp = true }
                }
                .padding(4)
            }
            .animation(.timingCurve(0.33, 1, 0.68, 1, duration: 0.25), value: isSignUp)
        }
        .frame(height: buttonHeight)
        .hairlineShadow()
    }

    private func label(_ text: LocalizedStringKey, active: Bool, action: @escaping () -> Void) -> some View {
        Text(text)
            .font(.nunito(16, 700))
            .foregroundStyle(active ? Palette.charcoal50 : ink.toggle)
            .lineLimit(1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
    }
}
