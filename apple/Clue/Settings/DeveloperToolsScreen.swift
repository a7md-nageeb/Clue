// Developer Tools, opened from Settings: tune how menus and popovers animate
// (MenuMotion) with a live preview, and choose where toasts appear.
import SwiftUI

struct DeveloperToolsScreen: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @State private var motion = MenuMotion.shared
    @State private var previewShown = true
    @State private var replay: Task<Void, Never>?

    private var dark: Bool { scheme == .dark }
    private var text: Color { dark ? .white : Palette.charcoal900 }
    private var muted: Color { dark ? .white(0.5) : Palette.charcoal400 }
    private var secondary: Color { dark ? .white(0.58) : Palette.charcoal500 }

    var body: some View {
        GlassPage(title: "Developer Tools", headerTop: 8, headerBottom: 12, contentTop: 84) {
            VStack(alignment: .leading, spacing: 20) {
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
                    ForEach(Array(["Share", "Move to Top", "Archive"].enumerated()), id: \.offset) { index, label in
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
        format: @escaping (Double) -> String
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
                if !editing { play() }
            }
            .tint(Palette.primaryOcean)
        }
    }

    private func section<Body: View>(_ title: String, @ViewBuilder _ body: () -> Body) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.nunito(16, 700)).foregroundStyle(muted)
            body()
        }
    }
}
