// Shared surfaces copied from the Flutter widgets in lib/core/widgets/.
import SwiftUI
import UIKit

// MARK: Icons (lib/core/constants/icon_assets.dart)

enum ClueIcon {
    private static let aliases: [String: [String]] = [
        "hotel": ["hotel", "bed"],
        "parking": ["parking", "car"],
        "wifi": ["wifi", "radioWaves"],
        "lock": ["lock", "lock-locked"],
        "seat": ["seat", "ticket"],
        "code": ["code", "qr-code"],
        "note": ["note", "stickyNote"],
    ]

    /// A note's icon, with the Flutter app's aliases and its fallback to
    /// `note`.
    static func item(_ name: String?) -> Image {
        let candidates = aliases[name ?? "note"] ?? [name ?? "note"]
        for candidate in candidates + ["note", "stickyNote"] where UIImage(named: "item/\(candidate)") != nil {
            return Image("item/\(candidate)")
        }
        return Image("item/note")
    }

    static func line(_ name: String) -> Image { Image("line/\(name)") }
    static func solid(_ name: String) -> Image { Image("solid/\(name)") }
}

extension Image {
    /// A tinted icon at a fixed square size, like `SvgPicture` with a
    /// `srcIn` colour filter.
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

// MARK: Liquid Glass surfaces

/// A Liquid Glass panel, used behind cards, fields and sheets.
struct GlassCard: View {
    var radius: CGFloat = 16
    var tint: Color?
    var interactive = false

    var body: some View {
        Color.clear.glassEffect(.clue(tint: tint, interactive: interactive),
                                in: RoundedRectangle(cornerRadius: radius, style: .continuous))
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
    /// Liquid Glass in a capsule, tinted when `tint` is set.
    func glassCapsule(tint: Color? = nil, interactive: Bool = true) -> some View {
        glassEffect(.clue(tint: tint, interactive: interactive), in: Capsule())
    }

    func glassRect(_ radius: CGFloat, tint: Color? = nil, interactive: Bool = false) -> some View {
        glassEffect(.clue(tint: tint, interactive: interactive),
                    in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

// MARK: Buttons (app_buttons.dart, now Liquid Glass)

/// Ocean-tinted glass behind selected segments and switches.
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

/// The main action: system prominent glass, tinted ocean by default.
struct PrimaryButton<Label: View>: View {
    var color: Color = Palette.ocean300
    var shape: ButtonBorderShape = .capsule
    var action: () -> Void
    @ViewBuilder var label: Label

    var body: some View {
        Button(action: action) {
            label.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(shape)
        .tint(color)
    }
}

/// Clear glass behind header and secondary actions.
struct SecondarySurface: View {
    var cornerRadius: CGFloat = 200

    var body: some View {
        GlassCard(radius: cornerRadius, interactive: true)
    }
}

struct SecondaryButton<Label: View>: View {
    var shape: ButtonBorderShape = .capsule
    var action: () -> Void
    @ViewBuilder var label: Label

    var body: some View {
        Button(action: action) {
            label.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(shape)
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
            .padding(.horizontal, 16)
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
