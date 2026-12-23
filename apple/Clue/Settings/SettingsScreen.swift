// Settings: backup, cloud sync, app lock,
// theme, toast position and text size. The account, sign out, tips and the
// version line live in the menu (MenuScreen.swift).
import AuthenticationServices
import ClueKit
import LocalAuthentication
import SwiftUI
import UniformTypeIdentifiers
#if os(macOS)
import ApplicationServices
#endif

struct SettingsScreen: View {
    /// Set by seven taps on the version line in the menu.
    @AppStorage("developerToolsUnlocked") private var devToolsUnlocked = false
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    #if os(macOS)
    @State private var startAtStartup = LaunchAtLogin.isEnabled
    @State private var menuBarOnly = AppAppearanceController.isMenuBarOnlyEnabled()
    /// Whether macOS lets Clue press ⌘V for quick paste.
    @State private var canPaste = AXIsProcessTrusted()
    #else
    /// Whether Clue is turned on in Settings → AutoFill & Passwords.
    @State private var autoFillOn = false
    #endif

    private var dark: Bool { scheme == .dark }
    private var text: Color { dark ? .white : Palette.charcoal900 }
    private var muted: Color { dark ? .white(0.5) : Palette.charcoal400 }
    private var secondary: Color { dark ? .white(0.58) : Palette.charcoal500 }

    var body: some View {
        @Bindable var model = model
        GlassPage(title: "Settings", headerTop: 8, headerBottom: 12, contentTop: 84) {
            VStack(alignment: .leading, spacing: 0) {
                section("Appearance") {
                    ThemeModeControl(mode: $model.themeMode)
                }

                section("Backup") {
                    SettingsCard(height: 72) {
                        Button { model.path.append(.backup) } label: {
                            settingsRow(icon: ClueIcon.line("history"), title: "Backup & Restore", subtitle: "Export or recover your notes") {
                                ClueIcon.line("arrow-right").icon(24, muted)
                    .flipsForRightToLeftLayoutDirection(true)
                                    .frame(maxHeight: .infinity)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressStyle())
                    }
                }
                .padding(.top, 20)

                #if os(macOS)
                macSection.padding(.top, 20)
                #else
                autoFillSection.padding(.top, 20)
                #endif

                section("Security") {
                    SettingsCard {
                        settingsRow(icon: ClueIcon.line("corners-fingerprint"), title: "Biometric app lock",
                                    subtitle: "Locks Clue and hides notes from widgets and the menu bar") {
                            SettingsToggle(isOn: model.biometricsEnabled) { setBiometrics($0) }
                        }
                    }
                }
                .padding(.top, 20)

                section("Text Size") {
                    SettingsCard(height: 76) {
                        NoteTextSizeControl(index: $model.noteTextSizeIndex, dark: dark, showBackground: false)
                    }
                }
                .padding(.top, 20)

                if devToolsUnlocked {
                section("Developer") {
                    SettingsCard(height: 72) {
                        Button { model.path.append(.developerTools) } label: {
                            settingsRow(icon: ClueIcon.line("code"), title: "Developer Tools", subtitle: "Animations and toast placement") {
                                ClueIcon.line("arrow-right").icon(24, muted)
                    .flipsForRightToLeftLayoutDirection(true)
                                    .frame(maxHeight: .infinity)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(PressStyle())
                    }
                }
                .padding(.top, 20)
                .transition(.opacity)
                }

            }
        }
    }

    // MARK: Pieces

    #if os(iOS)
    /// Clue in the AutoFill menu of any text field (apple/ClueAutoFill).
    private var autoFillSection: some View {
        section("AutoFill") {
            SettingsCard {
                Button {
                    Task { try? await ASSettingsHelper.openCredentialProviderAppSettings() }
                } label: {
                    settingsRow(
                        icon: ClueIcon.line("text-cursor"), title: "Clue in AutoFill",
                        subtitle: autoFillOn
                            ? "On. In any text field, tap AutoFill to insert a clue"
                            : "Turn on to insert clues from any app's AutoFill menu"
                    ) {
                        ClueIcon.line("arrow-right").icon(24, muted)
                    .flipsForRightToLeftLayoutDirection(true)
                            .frame(maxHeight: .infinity)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressStyle())
            }
        }
        .task { await refreshAutoFillState() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            Task { await refreshAutoFillState() }
        }
    }

    private func refreshAutoFillState() async {
        autoFillOn = await ASCredentialIdentityStore.shared.state().isEnabled
    }
    #endif

    #if os(macOS)
    /// The macOS-only settings.
    private var macSection: some View {
        section("macOS") {
            VStack(spacing: 12) {
                SettingsCard(height: 72) {
                    settingsRow(icon: ClueIcon.line("power"), title: "Start at startup", subtitle: "Launch when you log in") {
                        SettingsToggle(isOn: startAtStartup) { value in
                            if LaunchAtLogin.set(value) {
                                startAtStartup = value
                            } else {
                                startAtStartup = LaunchAtLogin.isEnabled
                                model.toasts.show(String(localized: "Failed to update startup setting."), isSuccess: false)
                            }
                        }
                    }
                }
                SettingsCard {
                    settingsRow(
                        icon: ClueIcon.line("command"), title: "Quick paste",
                        subtitle: canPaste
                            ? "Press \(GlobalHotKey.quickPasteLabel) in any app to type a clue"
                            : "Press \(GlobalHotKey.quickPasteLabel) to pick a clue. Allow Accessibility so Clue can type it for you"
                    ) {
                        if !canPaste {
                            SecondaryButton(action: openAccessibilitySettings) {
                                Text("Allow").font(.nunito(16, 700)).foregroundStyle(text)
                                    .padding(.horizontal, 12).padding(.vertical, 8)
                            }
                            .fixedSize()
                        }
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                    canPaste = AXIsProcessTrusted()
                }
                SettingsCard(height: 72) {
                    settingsRow(icon: ClueIcon.line("menu"), title: "Menu bar only", subtitle: "Hide Clue from the dock") {
                        SettingsToggle(isOn: menuBarOnly) { value in
                            menuBarOnly = value
                            AppAppearanceController.setMenuBarOnly(value) { success in
                                if !success {
                                    menuBarOnly = AppAppearanceController.isMenuBarOnlyEnabled()
                                    model.toasts.show(String(localized: "Failed to update menu bar setting."), isSuccess: false)
                                } else if value {
                                    model.toasts.show(String(localized: "Clue is now in the menu bar. Open it from the Clue icon."))
                                }
                            }
                        }
                    }
                }
            }
        }
    }
    #endif

    #if os(macOS)
    /// Asks macOS for the prompt, which also lists Clue under Accessibility,
    /// then opens that page.
    private func openAccessibilitySettings() {
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
    #endif

    private func section<Body: View>(_ title: LocalizedStringKey, @ViewBuilder _ body: () -> Body) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.nunito(16, 700)).foregroundStyle(muted)
            body()
        }
    }

    private func settingsRow<Trailing: View>(
        icon: String, title: LocalizedStringKey, subtitle: LocalizedStringKey, @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        settingsRow(icon: ClueIcon.item(icon), title: Text(title), subtitle: Text(subtitle), trailing: trailing)
    }

    private func settingsRow<Trailing: View>(
        icon: Image, title: LocalizedStringKey, subtitle: LocalizedStringKey, @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        settingsRow(icon: icon, title: Text(title), subtitle: Text(subtitle), trailing: trailing)
    }

    /// Outline-style icons (history, code, power…) come from the line set: the
    /// filled pack draws them much bolder than the solid ones beside them.
    private func settingsRow<Trailing: View>(
        icon: Image, title: Text, subtitle: Text, @ViewBuilder trailing: () -> Trailing
    ) -> some View {
        HStack(alignment: .top, spacing: 12) {
            icon.icon(24, muted)
            VStack(alignment: .leading, spacing: 0) {
                title.font(.nunito(16, 600)).foregroundStyle(text).lineLimit(1)
                subtitle.font(.nunito(16)).foregroundStyle(secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            trailing()
        }
    }

    private func setBiometrics(_ on: Bool) {
        guard on else {
            model.biometricsEnabled = false
            return
        }
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            model.toasts.show(String(localized: "Biometrics setup failed or not supported."), isSuccess: false)
            return
        }
        context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: String(localized: "Lock Clue with Face ID")) { success, _ in
            Task { @MainActor in
                if success {
                    model.biometricsEnabled = true
                } else {
                    model.toasts.show(String(localized: "Biometrics setup failed or not supported."), isSuccess: false)
                }
            }
        }
    }

}

// MARK: Shared pieces

struct SettingsCard<Content: View>: View {
    var height: CGFloat?
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        content
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .frame(height: height)
            .background(GlassCard(radius: 16))
    }
}

/// The ocean pill switch used across Settings.
struct SettingsToggle: View {
    var isOn: Bool
    var onChange: (Bool) -> Void

    var body: some View {
        ZStack(alignment: isOn ? .trailing : .leading) {
            if isOn {
                PrimaryButtonSurface(cornerRadius: 200).transition(.opacity)
            } else {
                Capsule().fill(Palette.charcoal200.opacity(0.8))
                    .overlay(Capsule().stroke(Palette.charcoal200.opacity(0.96), lineWidth: 2).blur(radius: 1).clipShape(Capsule()))
                    .hairlineShadow()
                    .transition(.opacity)
            }
            Circle()
                .fill(Palette.charcoal50)
                .frame(width: 20, height: 20)
                .shadow(color: Color(argb: 0x1A141414), radius: 1, x: -0.5, y: -0.5)
                .shadow(color: Color(argb: 0x26141414), radius: 1, x: 1, y: 1)
                .padding(4)
        }
        .frame(width: 48, height: 28)
        .clipShape(Capsule())
        .contentShape(Capsule())
        .onTapGesture {
            Haptics.toggle(on: !isOn)
            withAnimation(.timingCurve(0.33, 1, 0.68, 1, duration: 0.2)) { onChange(!isOn) }
        }
        .accessibilityElement()
        .accessibilityAddTraits(.isButton)
        .accessibilityValue(isOn ? "On" : "Off")
    }
}

/// The theme picker, a compact segmented control: an inset track
/// with a sliding ocean pill, radii nested 10 → 7 around the 3 pt inset.
struct ThemeModeControl: View {
    @Binding var mode: Int
    @Environment(\.colorScheme) private var scheme
    @Namespace private var selection

    private static var options: [(Int, LocalizedStringKey, String)] {
        [(0, "System", "desktop"), (1, "Light", "sun"), (2, "Dark", "crescent")]
    }

    var body: some View {
        let dark = scheme == .dark
        let text = dark ? Color.white : Palette.charcoal900
        let muted = dark ? Color.white(0.5) : Palette.charcoal400
        SettingsCard {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    ClueIcon.line("palette").icon(24, muted)
                    Text("Theme").font(.nunito(16, 600)).foregroundStyle(text)
                }
                HStack(spacing: 0) {
                    ForEach(Self.options, id: \.0) { option in
                        let selected = mode == option.0
                        HStack(spacing: 6) {
                            ClueIcon.line(option.2).icon(18, selected ? .white : muted)
                            Text(option.1).font(.nunito(14, 700)).foregroundStyle(selected ? .white : text).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 34)
                        .background {
                            if selected {
                                PrimaryButtonSurface(cornerRadius: 7)
                                    .matchedGeometryEffect(id: "selection", in: selection)
                            }
                        }
                        .contentShape(Rectangle())
                        .onTapGesture {
                            withAnimation(.spring(duration: 0.3, bounce: 0.12)) { mode = option.0 }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
                    }
                }
                .padding(3)
                .background {
                    let track = RoundedRectangle(cornerRadius: 10, style: .continuous)
                    track.fill(dark ? Color.white(0.06) : Palette.charcoal50)
                        .overlay(track.strokeBorder(dark ? Color.white(0.08) : Color.black.opacity(0.05), lineWidth: 1))
                }
            }
        }
    }
}
