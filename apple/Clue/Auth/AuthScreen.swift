// auth_screen.dart: the brand logo on ocean, then a glass sheet that slides
// up with Google, Apple, email and guest options. Email slides in sideways.
import AuthenticationServices
import ClueSupabase
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

private let signInCoral = Color(argb: 0xFF992929)
private let buttonHeight: CGFloat = 56
private let motion = Animation.timingCurve(0.33, 1, 0.68, 1, duration: 1.0)

struct AuthScreen: View {
    @Environment(AppModel.self) private var model

    @State private var revealed = false
    @State private var showingEmail = false
    @State private var googleLoading = false
    @State private var appleLoading = false
    @State private var appleNonce = ClueAuth.makeNonce()
    @State private var appleCoordinator: AppleSignInCoordinator?

    var body: some View {
        GeometryReader { geo in
            let bottom = geo.safeAreaInsets.bottom
            let body = geo.size.height
            let signInHeight = min(340, body * 0.7)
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
        .task {
            try? await Task.sleep(for: .milliseconds(700))
            withAnimation(motion) { revealed = true }
        }
    }

    private var branding: some View {
        VStack(spacing: 12) {
            Image("clue_logo").resizable().scaledToFit().frame(height: 96)
            Text("Fast access to every clue you need")
                .font(.nunito(18, 500))
                .tracking(-0.25)
                .foregroundStyle(Palette.charcoal50)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
    }

    private func sheet(width: CGFloat, height: CGFloat, bottom: CGFloat) -> some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32)
        return ZStack(alignment: .top) {
            signInContent
                .frame(width: width - 32)
                .offset(x: showingEmail ? -width : 0)
                .allowsHitTesting(!showingEmail)
            EmailAuthContent(onBack: { withAnimation(motion) { showingEmail = false } })
                .frame(width: width - 32)
                .offset(x: showingEmail ? 0 : width)
                .allowsHitTesting(showingEmail)
        }
        .frame(width: width - 32, height: height, alignment: .top)
        .clipped()
        .padding(EdgeInsets(top: 16, leading: 16, bottom: bottom + 16, trailing: 16))
        .clueGlass(shape)
        .environment(\.colorScheme, .light)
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
            socialButton("Continue with Apple", icon: ClueIcon.item("apple"), loading: appleLoading) {
                #if os(macOS)
                Task { await signInInBrowser(.apple) }
                #else
                if Self.appleSignInEnabled {
                    signInWithApple()
                } else {
                    model.toasts.show("Apple Sign-In is not available yet.", isSuccess: false)
                }
                #endif
            }
            SecondaryButton(action: { withAnimation(motion) { showingEmail = true } }) {
                HStack(spacing: 12) {
                    ClueIcon.item("envelope-simple").icon(24, signInCoral)
                    Text("Continue with email").font(.nunito(16, 700)).foregroundStyle(signInCoral)
                }
            }
            .frame(height: buttonHeight)
            HStack(spacing: 8) {
                Rectangle().fill(Palette.ocean100).frame(height: 2)
                Text("OR").font(.nunito(16, 700)).foregroundStyle(Palette.primaryOcean)
                Rectangle().fill(Palette.ocean100).frame(height: 2)
            }
            SecondaryButton(action: { model.guestMode = true }) {
                Text("Continue as Guest").font(.nunito(16, 700)).foregroundStyle(signInCoral)
            }
            .frame(height: buttonHeight)
        }
    }

    private func socialButton(_ label: String, icon: Image, loading: Bool, action: @escaping () -> Void) -> some View {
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
    /// The Mac signs in through the browser, like the Flutter app.
    private func signInInBrowser(_ provider: ClueAuth.BrowserProvider) async {
        let name = provider == .google ? "Google" : "Apple"
        if provider == .google { googleLoading = true } else { appleLoading = true }
        defer { googleLoading = false; appleLoading = false }
        do {
            try await model.signInInBrowser(provider)
            model.toasts.show("Signed in with \(name)!")
        } catch ClueAuth.BrowserSignInFailure.timedOut {
            model.toasts.show("\(name) Sign-In timed out. Complete sign-in in your browser and try again.", isSuccess: false)
        } catch ClueAuth.BrowserSignInFailure.couldNotListen {
            model.toasts.show("Couldn’t start \(name) Sign-In. Quit other copies of Clue and try again.", isSuccess: false)
        } catch {
            model.toasts.show("\(name) Sign-In failed. Please try again.", isSuccess: false)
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
            model.toasts.show("Signed in with Google!")
        } catch ClueAuth.GoogleSignInFailure.notConfigured {
            model.toasts.show("Google Sign-In isn’t configured for this build.", isSuccess: false)
        } catch ClueAuth.GoogleSignInFailure.canceled {
            model.toasts.show("Google Sign-In was cancelled.", isSuccess: false)
        } catch {
            model.toasts.show("Google Sign-In failed. Please try again.", isSuccess: false)
        }
        #endif
    }

    /// Off until the app is signed by a paid developer team: personal teams
    /// can't have the Sign in with Apple capability. Same as Flutter's
    /// `_appleSignInEnabled`. Turning it on also needs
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
            model.toasts.show("Signed in with Apple!")
        } catch let error as ASAuthorizationError where error.code == .canceled {
            model.toasts.show("Apple Sign-In was cancelled", isSuccess: false)
        } catch {
            model.toasts.show("Apple Sign-In failed. Please try again.", isSuccess: false)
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
                    ClueIcon.line("arrow-left").icon(24, Palette.charcoal900)
                }
                .frame(width: 48, height: 48)
                Text("Sign in with email")
                    .font(.nunito(24, 700))
                    .tracking(-0.06)
                    .foregroundStyle(Palette.charcoal900)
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
    private func field(icon: String, placeholder: String, text: Binding<String>, error: String?, secure: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ClueIcon.item(icon).icon(24, signInCoral)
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
                .foregroundStyle(Palette.charcoal900)
                .tint(Palette.charcoal900)
            }
            .padding(.horizontal, 16)
            .frame(height: 56)
            .glassCapsule(interactive: false)
            if let error {
                Text(error).font(.nunito(12)).foregroundStyle(Palette.coral600).padding(.leading, 16)
            }
        }
    }

    private func prompt(_ text: String) -> Text {
        Text(text).font(.nunito(16, 500)).foregroundStyle(Palette.charcoal400)
    }

    private func submit() async {
        guard !loading else { return }
        let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
        emailError = address.isEmpty ? "Please enter your email"
            : address.wholeMatch(of: /[\w\-.]+@([\w-]+\.)+[\w-]{2,4}/) == nil ? "Please enter a valid email address" : nil
        passwordError = password.isEmpty ? "Please enter your password"
            : password.count < 6 ? "Password must be at least 6 characters" : nil
        guard emailError == nil, passwordError == nil else { return }

        loading = true
        defer { loading = false }
        do {
            if isSignUp {
                try await model.signUp(email: address, password: password)
                model.toasts.show("Account created! Check your email for verification.")
                withAnimation(.timingCurve(0.33, 1, 0.68, 1, duration: 0.25)) { isSignUp = false }
            } else {
                try await model.signIn(email: address, password: password)
                model.toasts.show("Welcome back!")
            }
        } catch {
            model.toasts.show(error.localizedDescription, isSuccess: false)
        }
    }
}

/// The Sign in / Create Account pill switch.
private struct ModeToggle: View {
    @Binding var isSignUp: Bool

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

    private func label(_ text: String, active: Bool, action: @escaping () -> Void) -> some View {
        Text(text)
            .font(.nunito(16, 700))
            .foregroundStyle(active ? Palette.charcoal50 : Palette.ocean900)
            .lineLimit(1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .onTapGesture(perform: action)
    }
}
