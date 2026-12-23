// Developer Tools, opened from Settings: tune how menus and popovers animate
// and how the home tabs jiggle (MenuMotion) with live previews, and choose
// where toasts appear, and switch the app between English and Arabic.
import SwiftUI

struct DeveloperToolsScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @State private var motion = MenuMotion.shared
    @State private var glow = TopGlowTuning.shared
    /// Which mode's glow is being tuned; starts as the current one.
    @State private var glowDark: Bool?
    @State private var previewShown = true
    @State private var replay: Task<Void, Never>?
    /// The app's own language: "" follows the system, else "en" or "ar".
    @State private var language = DeveloperToolsScreen.savedLanguage
    /// The language picked here differs from the one the app opened in.
    @State private var languageChanged = false

    /// Sections start closed; the ones opened stay open until the app quits.
    @State private var openSections: Set<String> = DeveloperToolsScreen.lastOpen {
        didSet { DeveloperToolsScreen.lastOpen = openSections }
    }
    @MainActor private static var lastOpen: Set<String> = []

    private var dark: Bool { scheme == .dark }
    private var text: Color { dark ? .white : Palette.charcoal900 }
    private var muted: Color { dark ? .white(0.5) : Palette.charcoal400 }
    private var secondary: Color { dark ? .white(0.58) : Palette.charcoal500 }

    var body: some View {
        GlassPage(title: "Developer Tools", headerTop: 8, headerBottom: 12, contentTop: 84) {
            VStack(alignment: .leading, spacing: 20) {
                section("Language") {
                    SettingsCard {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(alignment: .top, spacing: 12) {
                                ClueIcon.line("translate").icon(24, muted)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(verbatim: "App language").font(.nunito(16, 600)).foregroundStyle(text)
                                    Text(verbatim: "Switch between English and Arabic. Applies when Clue opens again.").font(.nunito(16)).foregroundStyle(secondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            HStack(spacing: 8) {
                                languageChip("System", tag: "")
                                languageChip("English", tag: "en")
                                languageChip("العربية", tag: "ar")
                            }
                            if languageChanged {
                                Button {
                                    // iOS reads the language only at launch.
                                    exit(0)
                                } label: {
                                    Text(verbatim: "Close Clue to apply")
                                        .font(.nunito(14, 700))
                                        .foregroundStyle(Palette.primaryOcean)
                                }
                                .buttonStyle(PressStyle())
                            }
                        }
                    }
                }

                section("Menu animation") {
                    VStack(spacing: 12) {
                        preview
                        SettingsCard {
                            VStack(spacing: 14) {
                                slider("Start size", value: $motion.scale, in: 0.5...1, step: 0.01) { "\(Int(($0 * 100).rounded()))%" }
                                slider("Blur", value: $motion.blur, in: 0...24, step: 0.5) { String(format: "%.1f pt", $0) }
                                slider("Duration", value: $motion.duration, in: 0.1...0.8, step: 0.01) { String(format: "%.2f s", $0) }
                                slider("Bounce", value: $motion.bounce, in: 0...0.5, step: 0.01) { String(format: "%.2f", $0) }
                                slider("Page blur", value: $motion.pageBlur, in: 0...24, step: 0.5) { String(format: "%.1f", $0) }
                                slider("Page dim", value: $motion.pageDim, in: 0...0.4, step: 0.01) { "\(Int(($0 * 100).rounded()))%" }
                                slider("Long press", value: $motion.longPress, in: 0.1...0.8, step: 0.01) { String(format: "%.2f s", $0) }
                                HStack {
                                    Text("Used by every dropdown menu and the color filter. Long press is how long cards and chips are held to open them.")
                                        .font(.nunito(13, 500))
                                        .foregroundStyle(secondary)
                                    Spacer()
                                    Button("Reset") {
                                        motion.reset()
                                        play()
                                    }
                                    .font(.nunito(14, 700))
                                    .foregroundStyle(Palette.primaryOcean)
                                    .buttonStyle(PressStyle())
                                }
                            }
                        }
                    }
                }

                section("Tab jiggle") {
                    VStack(spacing: 12) {
                        jigglePreview
                        SettingsCard {
                            VStack(spacing: 14) {
                                slider("Rock angle", value: $motion.jiggleAngle, in: 0...4, step: 0.1, replays: false) { String(format: "±%.1f°", $0) }
                                slider("Rock time", value: $motion.jiggleRock, in: 0.06...0.8, step: 0.01, replays: false) { String(format: "%.2f s", $0) }
                                slider("Bob height", value: $motion.jiggleBob, in: 0...3, step: 0.1, replays: false) { String(format: "±%.1f pt", $0) }
                                slider("Bob time", value: $motion.jiggleBounce, in: 0.06...0.8, step: 0.01, replays: false) { String(format: "%.2f s", $0) }
                                slider("Variation", value: $motion.jiggleVariance, in: 0...0.1, step: 0.005, replays: false) { String(format: "±%.3f s", $0) }
                                slider("Grab hold", value: $motion.jiggleHold, in: 0...0.5, step: 0.01, replays: false) { String(format: "%.2f s", $0) }
                                HStack {
                                    Text("How the home tabs move while you arrange them. Times are one swing, side to side or up and down. Variation keeps the tabs out of step. Grab hold is how long a tab is held before it moves; a quicker swipe scrolls.")
                                        .font(.nunito(13, 500))
                                        .foregroundStyle(secondary)
                                    Spacer()
                                    Button("Reset") { motion.resetJiggle() }
                                        .font(.nunito(14, 700))
                                        .foregroundStyle(Palette.primaryOcean)
                                        .buttonStyle(PressStyle())
                                }
                            }
                        }
                    }
                }

                section("Home glow") {
                    VStack(spacing: 12) {
                        glowPreview
                        SettingsCard {
                            VStack(spacing: 14) {
                                HStack(spacing: 6) {
                                    Text("Tuning").font(.nunito(16, 600)).foregroundStyle(text)
                                    Spacer()
                                    modeChip("Light", isDark: false)
                                    modeChip("Dark", isDark: true)
                                }
                                let path: ReferenceWritableKeyPath<TopGlowTuning, GlowStyle> = editingDark ? \.dark : \.light
                                slider("Top shade", value: $glow[dynamicMember: path].topShade, in: 0...9, step: 1, replays: false) { _ in "ocean " + glow[keyPath: path].topShadeName }
                                slider("Main shade", value: $glow[dynamicMember: path].shade, in: 0...9, step: 1, replays: false) { _ in "ocean " + glow[keyPath: path].shadeName }
                                slider("Top strength", value: $glow[dynamicMember: path].top, in: 0...1, step: 0.01, replays: false) { "\(Int(($0 * 100).rounded()))%" }
                                slider("Main strength", value: $glow[dynamicMember: path].middle, in: 0...1, step: 0.01, replays: false) { "\(Int(($0 * 100).rounded()))%" }
                                slider("Main at", value: $glow[dynamicMember: path].fade, in: 0.05...0.95, step: 0.01, replays: false) { "\(Int(($0 * 100).rounded()))% down" }
                                slider("Depth", value: $glow[dynamicMember: path].depth, in: 40...320, step: 2, replays: false) { "\(Int($0)) pt" }
                                slider("Width", value: $glow[dynamicMember: path].width, in: 0.4...2, step: 0.05, replays: false) { String(format: "%.2f×", $0) }
                                HStack {
                                    Text("The glow at the top of Home. Light and dark are tuned separately; Home follows straight away. Main at is where the main shade is strongest. Depth is how far below the status bar it reaches in the middle; Width is how wide that deeper middle is.")
                                        .font(.nunito(13, 500))
                                        .foregroundStyle(secondary)
                                    Spacer()
                                    Button("Reset") { glow.reset(dark: editingDark) }
                                        .font(.nunito(14, 700))
                                        .foregroundStyle(Palette.primaryOcean)
                                        .buttonStyle(PressStyle())
                                }
                            }
                        }
                    }
                }

                section("Gestures") {
                    SettingsCard {
                        HStack(alignment: .top, spacing: 12) {
                            ClueIcon.line("arrow-down").icon(24, muted)
                            VStack(alignment: .leading, spacing: 0) {
                                Text("Swipe down for colors").font(.nunito(16, 600)).foregroundStyle(text)
                                Text("Swipe down on a filter chip to filter by color").font(.nunito(16)).foregroundStyle(secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            SettingsToggle(isOn: motion.swipeForColorFilter) { motion.swipeForColorFilter = $0 }
                        }
                    }
                    SettingsCard {
                        HStack(alignment: .top, spacing: 12) {
                            ClueIcon.line("arrow-left-right").icon(24, muted)
                            VStack(alignment: .leading, spacing: 0) {
                                Text("Tab order").font(.nunito(16, 600)).foregroundStyle(text)
                                Text("Put the home tabs back in alphabetical order").font(.nunito(16)).foregroundStyle(secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            Button("Reset") {
                                model.resetChipOrder()
                                model.toasts.show("Tab order reset")
                            }
                            .font(.nunito(14, 700))
                            .foregroundStyle(Palette.primaryOcean)
                            .buttonStyle(PressStyle())
                            .disabled(model.chipOrder.order.isEmpty)
                        }
                    }
                }

                section("Toasts") {
                    SettingsCard(height: 72) {
                        HStack(alignment: .top, spacing: 12) {
                            ClueIcon.item("align-layout-bottom").icon(24, muted)
                            VStack(alignment: .leading, spacing: 0) {
                                Text("Toast at bottom").font(.nunito(16, 600)).foregroundStyle(text)
                                Text("Show above the search bar").font(.nunito(16)).foregroundStyle(secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            SettingsToggle(isOn: model.toastFromBottom) { value in
                                model.toastFromBottom = value
                                model.toasts.show(value ? "Toasts at the bottom" : "Toasts at the top")
                            }
                        }
                    }
                }

                section("Sounds") {
                    SettingsCard(height: 72) {
                        HStack(alignment: .top, spacing: 12) {
                            ClueIcon.line("speaker").icon(24, muted)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(verbatim: "Sounds").font(.nunito(16, 600)).foregroundStyle(text)
                                Text(verbatim: "Soft sounds when you copy or delete a note").font(.nunito(16)).foregroundStyle(secondary)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            SettingsToggle(isOn: model.soundsEnabled) { model.soundsEnabled = $0 }
                        }
                    }
                }
            }
        }
    }

    // MARK: Preview

    /// A sample menu that closes and reopens with the current values; tap it,
    /// or let go of a slider, to replay.
    private var preview: some View {
        ZStack(alignment: .topTrailing) {
            if previewShown {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(["Share", "Pin Clue", "Archive"].enumerated()), id: \.offset) { index, label in
                        Text(label)
                            .font(.nunito(16, 600))
                            .foregroundStyle(dark ? .white : Palette.ocean900)
                            .padding(.vertical, 10)
                            .padding(.horizontal, 12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if index < 2 {
                            Rectangle().fill(dark ? Color.white(0.06) : Color(argb: 0x0A0F2343)).frame(height: 1)
                        }
                    }
                }
                .frame(width: 180)
                .glassRect(12)
                .padding(16)
                .transition(.menuMotion(anchor: .topTrailing))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 176, alignment: .topTrailing)
        .background(GlassCard(radius: 16))
        .overlay(alignment: .bottomLeading) {
            Text("Tap to replay")
                .font(.nunito(13, 600))
                .foregroundStyle(secondary)
                .padding(14)
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: play)
    }

    /// Sample tabs jiggling with the current values. Changing a value restarts
    /// them so the new timing shows straight away.
    private var jigglePreview: some View {
        HStack(spacing: 8) {
            ForEach(["wifi", "wallet", "car", "key"], id: \.self) { icon in
                HStack(spacing: 4) {
                    ClueIcon.item(icon).icon(20, dark ? .white(0.7) : Palette.charcoal900)
                    Text("1").font(.nunito(16)).foregroundStyle(dark ? .white(0.38) : Palette.charcoal600)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 4)
                .background(Capsule().fill(.regularMaterial))
                .modifier(Jiggle(active: true, seed: icon))
            }
        }
        .id([motion.jiggleAngle, motion.jiggleRock, motion.jiggleBob, motion.jiggleBounce, motion.jiggleVariance])
        .frame(maxWidth: .infinity, minHeight: 72)
        .background(GlassCard(radius: 16))
    }

    private var editingDark: Bool { glowDark ?? dark }

    /// The language saved for the app, from its own defaults (not launch arguments).
    private static var savedLanguage: String {
        let saved = UserDefaults.standard.persistentDomain(forName: Bundle.main.bundleIdentifier ?? "")?["AppleLanguages"] as? [String]
        return saved?.first.map { String($0.prefix(2)) } ?? ""
    }

    private func languageChip(_ label: String, tag: String) -> some View {
        let on = language == tag
        return Text(verbatim: label)
            .font(.nunito(14, 700))
            .foregroundStyle(on ? .white : text)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(on ? Palette.primaryOcean : (dark ? Color.white(0.06) : Palette.charcoal100)))
            .contentShape(Rectangle())
            .onTapGesture {
                guard language != tag else { return }
                language = tag
                if tag.isEmpty {
                    UserDefaults.standard.removeObject(forKey: "AppleLanguages")
                } else {
                    UserDefaults.standard.set([tag], forKey: "AppleLanguages")
                }
                languageChanged = true
                model.toasts.show("Language changes when Clue opens again")
            }
    }

    private func modeChip(_ label: String, isDark: Bool) -> some View {
        let on = editingDark == isDark
        return Text(label)
            .font(.nunito(14, 700))
            .foregroundStyle(on ? .white : text)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(Capsule().fill(on ? Palette.primaryOcean : (dark ? Color.white(0.06) : Palette.charcoal100)))
            .onTapGesture { glowDark = isDark }
    }

    /// The glow on a small page in the mode being tuned, with a stand-in
    /// for the logo row, drawn as tall as Home's from the status bar down.
    private var glowPreview: some View {
        let isDark = editingDark
        let style = glow.style(dark: isDark)
        let statusBar: CGFloat = 54
        return GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Palette.background(isDark)
                TopGlow(style: style, reach: statusBar + style.depth, width: geo.size.width)
                Image("clue_logo_icon")
                    .resizable().scaledToFit()
                    .frame(height: 40)
                    .padding(.leading, 20)
                    .padding(.top, statusBar + 16)
            }
        }
        .frame(height: 260)
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(dark ? Color.white(0.08) : Color.black.opacity(0.06)))
    }

    private func play() {
        replay?.cancel()
        replay = Task { @MainActor in
            withAnimation(motion.animation) { previewShown = false }
            try? await Task.sleep(for: .seconds(max(motion.duration, 0.2) + 0.1))
            guard !Task.isCancelled else { return }
            withAnimation(motion.animation) { previewShown = true }
        }
    }

    // MARK: Pieces

    private func slider(
        _ title: String, value: Binding<Double>, in range: ClosedRange<Double>, step: Double,
        replays: Bool = true, format: @escaping (Double) -> String
    ) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title).font(.nunito(16, 600)).foregroundStyle(text)
                Spacer()
                Text(format(value.wrappedValue))
                    .font(.nunito(14, 600))
                    .foregroundStyle(secondary)
                    .monospacedDigit()
            }
            Slider(value: value, in: range, step: step) { editing in
                if !editing, replays { play() }
            }
            .tint(Palette.primaryOcean)
        }
    }

    /// A titled group that opens and closes with a tap on its title.
    private func section<Body: View>(_ title: String, @ViewBuilder _ body: () -> Body) -> some View {
        let open = openSections.contains(title)
        return VStack(alignment: .leading, spacing: 8) {
            Button {
                withAnimation(.snappy) {
                    if open { openSections.remove(title) } else { openSections.insert(title) }
                }
            } label: {
                HStack {
                    Text(title).font(.nunito(16, 700)).foregroundStyle(muted)
                    Spacer()
                    ClueIcon.line("chevron-down").icon(20, muted)
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if open {
                body().transition(.opacity.combined(with: .offset(y: -6)))
            }
        }
    }
}
