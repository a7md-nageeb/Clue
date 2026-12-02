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

// MARK: Glass card (glass_card_decoration.dart)

struct GlassCard: View {
    var dark: Bool
    var radius: CGFloat = 16
    var fill: Color?
    var edge: Color?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .circular)
        shape
            .fill(fill ?? .white(dark ? 0.08 : 0.72))
            .overlay(
                shape.inset(by: 0.6)
                    .stroke(edge ?? .white(dark ? 0.16 : 0.9), lineWidth: 1)
            )
    }
}

// MARK: Buttons (app_buttons.dart)

/// The ocean pill with the glossy top, darker base and soft rim.
struct PrimaryButtonSurface: View {
    var color: Color = Palette.ocean300
    var cornerRadius: CGFloat? = nil

    var body: some View {
        GeometryReader { geo in
            let radius = cornerRadius ?? min(geo.size.width, geo.size.height) / 2
            let shape = RoundedRectangle(cornerRadius: radius, style: .circular)
            ZStack {
                shape.fill(color)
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
            }
            .clipShape(shape)
        }
        .hairlineShadow()
    }
}

struct PrimaryButton<Label: View>: View {
    var color: Color = Palette.ocean300
    var action: () -> Void
    @ViewBuilder var label: Label

    var body: some View {
        Button(action: action) {
            label.frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(PrimaryButtonSurface(color: color))
                .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
    }
}

/// Frosted pill used for header and secondary actions.
struct SecondarySurface: View {
    @Environment(\.colorScheme) private var scheme
    var cornerRadius: CGFloat = 200

    var body: some View {
        let dark = scheme == .dark
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .circular)
        // Color.lerp(0xCCF5F5F7, white, 0.6) and Color.lerp(darkCard, white, 0.08).
        let top = dark ? Color(argb: 0xFF3A3A3A) : Color(argb: 0xEBFBFBFC)
        let base = dark ? Palette.darkCard : Color(argb: 0xCCF5F5F7)
        shape
            .fill(LinearGradient(stops: [.init(color: top, location: 0), .init(color: base, location: 0.3)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay(shape.strokeBorder(dark ? Color.white(0.08) : .white(0.96), lineWidth: 1))
            .hairlineShadow()
    }
}

struct SecondaryButton<Label: View>: View {
    var action: () -> Void
    @ViewBuilder var label: Label

    var body: some View {
        Button(action: action) {
            label.frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(SecondarySurface())
                .contentShape(Capsule())
        }
        .buttonStyle(PressStyle())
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
                    .foregroundStyle(current.isSuccess ? Palette.ocean900 : Palette.deleteRed)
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
            .background {
                let shape = Capsule()
                ZStack {
                    shape.fill(.ultraThinMaterial)
                    shape.fill(Color.white(scheme == .dark ? 0.52 : 0.4))
                    shape.fill(LinearGradient(stops: [.init(color: .white(0.75), location: 0), .init(color: .white(0), location: 0.5)],
                                              startPoint: .top, endPoint: .bottom))
                    shape.fill(LinearGradient(stops: [.init(color: .black(0.08), location: 0), .init(color: .black(0), location: 0.5)],
                                              startPoint: .bottom, endPoint: .top))
                    shape.stroke(Color.white(0.96), lineWidth: 1).blur(radius: 1)
                }
                .clipShape(shape)
                .shadow(color: .black(0.04), radius: 1.5)
                .shadow(color: .black(0.04), radius: 3.5, y: 4)
            }
            .allowsHitTesting(current.actionLabel != nil)
            .id(current.id)
            .transition(.asymmetric(
                insertion: .offset(y: fromBottom ? 16 : -16).combined(with: .opacity).combined(with: .scale(scale: 0.97)),
                removal: .offset(y: fromBottom ? 16 : -16).combined(with: .opacity).combined(with: .scale(scale: 0.97))
            ))
        }
    }
}
