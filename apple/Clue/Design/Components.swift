// Shared surfaces copied from the Flutter widgets in lib/core/widgets/.
import ClueKit
import SwiftUI

// MARK: Icons (lib/core/constants/icon_assets.dart)

enum ClueIcon {
    private static let aliases: [String: [String]] = [
        "hotel": ["hotel", "bed"],
        "parking": ["parking", "car"],
        "wifi": ["wifi", "radio-waves"],
        "lock": ["lock", "lock-locked"],
        "seat": ["seat", "ticket"],
        "code": ["code", "qr-code"],
        "note": ["note", "sticky-note"],
    ]

    /// A note's icon, with the Flutter app's aliases, the icon pack's
    /// renames (IconRenames) and its fallback to `note`.
    static func item(_ name: String?) -> Image { Image(itemAssetName(name)) }

    /// The asset catalog name `item(_:)` draws.
    static func itemAssetName(_ name: String?) -> String {
        let key = name ?? "note"
        let candidates = (aliases[key] ?? [key]).map(IconRenames.current)
        for candidate in candidates + ["note"] where PlatformAssets.hasImage("item/\(candidate)") {
            return "item/\(candidate)"
        }
        return "item/note"
    }

    static func line(_ name: String) -> Image { Image("line/\(name)") }
    static func solid(_ name: String) -> Image { Image("solid/\(name)") }
}

extension Image {
    /// A tinted icon at a fixed square size, like `SvgPicture` with a
    /// `srcIn` color filter.
    func icon(_ size: CGFloat, _ color: Color) -> some View {
        renderingMode(.template)
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .foregroundStyle(color)
    }
}

// MARK: Shadows

extension View {
    /// Flutter `BoxShadow(color: 0x0A000000, blurRadius: 2, spreadRadius: 1)`,
    /// the hairline lift used on every button.
    func hairlineShadow() -> some View {
        shadow(color: .black(0.04), radius: 1.5, x: 0, y: 0)
    }

    /// The hairline plus `BoxShadow(0x0A000000, blur 12, spread 2, offset 0,4)`
    /// used under the search bar.
    func searchShadow() -> some View {
        hairlineShadow().shadow(color: .black(0.04), radius: 7, x: 0, y: 4)
    }
}

// MARK: Liquid Glass surfaces, with the Flutter app's depth

/// The finish Flutter painted on its surfaces, drawn over Liquid Glass so the
/// glass keeps its refraction but gains the old fill, sheen and rim.
/// `tint` gives the glossy ocean pill of `PrimaryButtonSurface`; without it
/// the frosted look of `SecondaryButton` and `GlassCardDecoration`.
struct ClueSheen<S: InsettableShape>: View {
    @Environment(\.colorScheme) private var scheme
    var shape: S
    var tint: Color?

    var body: some View {
        let dark = scheme == .dark
        ZStack {
            if let tint {
                shape.fill(tint.opacity(0.7))
                // _PrimaryButtonEffectPainter: gloss on top, darker base,
                // a lift at the bottom and a soft double rim.
                shape.fill(LinearGradient(
                    stops: [.init(color: .white(0.2), location: 0), .init(color: .white(0), location: 0.5)],
                    startPoint: .top, endPoint: .bottom))
                shape.fill(LinearGradient(
                    stops: [.init(color: .black(0.08), location: 0), .init(color: .black(0), location: 0.25)],
                    startPoint: .bottom, endPoint: .top))
                shape.fill(LinearGradient(
                    stops: [.init(color: .white(0.125), location: 0), .init(color: .white(0), location: 0.42)],
                    startPoint: .bottom, endPoint: .top))
                shape.stroke(Color.white(0.4), lineWidth: 1).offset(x: -1, y: -1).blur(radius: 0.8)
                shape.stroke(Color.white(0.4), lineWidth: 1).offset(x: 1, y: 1).blur(radius: 0.8)
            } else {
                // GlassCardDecoration's fill, lighter so the glass shows,
                // and SecondaryButton's bright top fading out by 30%.
                shape.fill(dark ? Color.white(0.05) : .white(0.5))
                // 30% of a 48 pt button: tall panels keep the same short sheen.
                LinearGradient(colors: [.white(dark ? 0.08 : 0.6), .white(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 14)
                    .frame(maxHeight: .infinity, alignment: .top)
                shape.strokeBorder(dark ? Color.white(0.12) : .white(0.96), lineWidth: 1)
            }
        }
        .clipShape(shape)
        .allowsHitTesting(false)
    }
}

extension Glass {
    static func clue(tint: Color? = nil, interactive: Bool = false) -> Glass {
        var glass = Glass.regular
        if let tint { glass = glass.tint(tint) }
        return interactive ? glass.interactive() : glass
    }
}

extension View {
    /// Liquid Glass in `shape` with the Flutter finish on top.
    func clueGlass<S: InsettableShape>(_ shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        background(ClueSheen(shape: shape, tint: tint))
            .glassEffect(.clue(tint: tint, interactive: interactive), in: shape)
    }

    func glassCapsule(tint: Color? = nil, interactive: Bool = true) -> some View {
        clueGlass(Capsule(), tint: tint, interactive: interactive)
    }

    func glassRect(_ radius: CGFloat, tint: Color? = nil, interactive: Bool = false) -> some View {
        clueGlass(RoundedRectangle(cornerRadius: radius, style: .continuous), tint: tint, interactive: interactive)
    }
}

/// A glass panel, used behind cards, fields and sheets.
struct GlassCard: View {
    var radius: CGFloat = 16
    var tint: Color?
    var interactive = false

    var body: some View {
        Color.clear.glassRect(radius, tint: tint, interactive: interactive)
    }
}

// MARK: Buttons (app_buttons.dart, on Liquid Glass)

/// Glossy ocean glass behind selected segments and switches.
struct PrimaryButtonSurface: View {
    var color: Color = Palette.ocean300
    var cornerRadius: CGFloat? = nil

    var body: some View {
        if let cornerRadius {
            GlassCard(radius: cornerRadius, tint: color)
        } else {
            Color.clear.glassCapsule(tint: color, interactive: false)
        }
    }
}

/// The main action: tinted glass with the Flutter gloss. `radius` nil is a
/// capsule.
struct PrimaryButton<Label: View>: View {
    var color: Color = Palette.ocean300
    var radius: CGFloat? = nil
    var action: () -> Void
    @ViewBuilder var label: Label
    @State private var wide = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius ?? 200, style: .continuous)
        Button(action: action) {
            label.frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(shape)
                .clueGlass(shape, tint: color, interactive: !wide)
        }
        .buttonStyle(GlassPressStyle(soft: wide, shape: shape))
        .onGeometryChange(for: Bool.self) { $0.size.width > glassPressWideWidth } action: { wide = $0 }
    }
}

/// Frosted glass behind header and secondary actions.
struct SecondarySurface: View {
    var cornerRadius: CGFloat = 200

    var body: some View {
        GlassCard(radius: cornerRadius, interactive: true)
    }
}

struct SecondaryButton<Label: View>: View {
    var radius: CGFloat? = nil
    var action: () -> Void
    @ViewBuilder var label: Label
    @State private var wide = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius ?? 200, style: .continuous)
        Button(action: action) {
            label.frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(shape)
                .clueGlass(shape, interactive: !wide)
        }
        .buttonStyle(GlassPressStyle(soft: wide, shape: shape))
        .onGeometryChange(for: Bool.self) { $0.size.width > glassPressWideWidth } action: { wide = $0 }
    }
}

/// Wider than this, a glass button uses the soft press.
let glassPressWideWidth: CGFloat = 160

/// How glass buttons react to a press. Small buttons keep Liquid Glass's own
/// interactive effect. On wide ones that effect stretches into a flare and
/// grows the button past its neighbours, so they dim and shrink a little instead.
struct GlassPressStyle<S: Shape>: ButtonStyle {
    var soft: Bool
    var shape: S

    func makeBody(configuration: Configuration) -> some View {
        let pressed = soft && configuration.isPressed
        configuration.label
            .overlay { shape.fill(.white.opacity(pressed ? 0.14 : 0)).allowsHitTesting(false) }
            .scaleEffect(pressed ? 0.98 : 1)
            .animation(.easeOut(duration: pressed ? 0.1 : 0.22), value: pressed)
    }
}

/// Flutter's GestureDetector buttons have no press highlight.
struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View { configuration.label }
}

/// Material `Icons.add_rounded`, drawn so it matches at any size.
nonisolated struct AddRoundedGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let unit = rect.width / 24
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + 6 * unit, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.minX + 18 * unit, y: rect.midY))
        path.move(to: CGPoint(x: rect.midX, y: rect.minY + 6 * unit))
        path.addLine(to: CGPoint(x: rect.midX, y: rect.minY + 18 * unit))
        return path.strokedPath(StrokeStyle(lineWidth: 2 * unit, lineCap: .round))
    }
}

// MARK: Toast (custom_toast.dart)

@Observable
final class ToastCenter {
    struct Toast: Identifiable, Equatable {
        let id = UUID()
        var message: String
        var isSuccess: Bool
        var actionLabel: String?
        var action: (() -> Void)?
        static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
    }

    private(set) var current: Toast?
    private var hideTask: Task<Void, Never>?

    func show(_ message: String, isSuccess: Bool = true, actionLabel: String? = nil,
              duration: Duration = .seconds(2), action: (() -> Void)? = nil) {
        let toast = Toast(message: message, isSuccess: isSuccess, actionLabel: actionLabel, action: action)
        current = toast
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: duration + .milliseconds(350))
            guard !Task.isCancelled, self?.current?.id == toast.id else { return }
            self?.current = nil
        }
    }

    func dismiss() {
        hideTask?.cancel()
        current = nil
    }
}

struct ToastOverlay: View {
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.colorScheme) private var scheme
    var fromBottom = true
    /// The toast sits above the search bar: 20 + 64 + 12.
    static let bottomClearance: CGFloat = 96

    var body: some View {
        GeometryReader { geo in
            VStack {
                if !fromBottom { toast }
                Spacer(minLength: 0)
                if fromBottom { toast }
            }
            // No wider than the home search bar and + button, which sit
            // barInset in from each side.
            .padding(.horizontal, HomeView.barInset)
            .padding(.top, fromBottom ? 0 : geo.safeAreaInsets.top + 16)
            .padding(.bottom, fromBottom ? geo.safeAreaInsets.bottom + Self.bottomClearance : 0)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .ignoresSafeArea()
            .animation(.timingCurve(0.22, 1, 0.36, 1, duration: 0.35), value: toasts.current)
        }
    }

    @ViewBuilder private var toast: some View {
        if let current = toasts.current {
            HStack(spacing: 0) {
                Image(systemName: current.isSuccess ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.system(size: 17))
                    .frame(width: 20, height: 20)
                    .foregroundStyle(current.isSuccess ? Palette.green : Palette.deleteRed)
                Text(current.message)
                    .font(.nunito(16))
                    .foregroundStyle(current.isSuccess ? (scheme == .dark ? .white : Palette.ocean900) : Palette.deleteRed)
                    .lineLimit(1)
                    .frame(height: 24)
                    .padding(.leading, 8)
                if let label = current.actionLabel {
                    Button(label) {
                        current.action?()
                        toasts.dismiss()
                    }
                    .buttonStyle(PressStyle())
                    .font(.nunito(16, 700))
                    .foregroundStyle(Palette.primaryOcean)
                    .padding(.leading, 12)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .glassCapsule(interactive: current.actionLabel != nil)
            .allowsHitTesting(current.actionLabel != nil)
            .id(current.id)
            .transition(.asymmetric(
                insertion: .offset(y: fromBottom ? 16 : -16).combined(with: .opacity).combined(with: .scale(scale: 0.97)),
                removal: .offset(y: fromBottom ? 16 : -16).combined(with: .opacity).combined(with: .scale(scale: 0.97))
            ))
        }
    }
}
