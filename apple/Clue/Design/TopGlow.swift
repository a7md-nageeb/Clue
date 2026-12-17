// The glow along the top of Home: a lighter colour at the top edge deepening
// into the main colour, then fading out a little below the logo row, with the
// bottom edge curving down towards the middle. Light and dark each have their own look,
// tuned in Settings › Developer Tools and kept in UserDefaults.
// TopGlow.kt on Android uses the same values and defaults.
import SwiftUI

struct GlowStyle: Equatable {
    /// The colour at the very top: 0 is ocean50, 9 is ocean900.
    var topShade: Double
    /// The main colour, strongest at `fade`: 0 is ocean50, 9 is ocean900.
    var shade: Double
    /// Opacity of the top colour at the top edge.
    var top: Double
    /// Opacity of the main colour at its strongest.
    var middle: Double
    /// Where the main colour is strongest, 0 (top) to 1 (bottom of the glow).
    var fade: Double
    /// How far below the status bar the glow reaches in the middle, in points.
    var depth: Double
    /// How wide the deeper middle is, as a share of the width. The sides end
    /// sooner, so the bottom edge curves down towards the middle.
    var width: Double

    static let light = GlowStyle(topShade: 2, shade: 1, top: 0.4, middle: 0.4, fade: 0.45, depth: 130, width: 0.9)
    static let dark = GlowStyle(topShade: 6, shade: 5, top: 0.32, middle: 0.32, fade: 0.35, depth: 128, width: 0.9)

    static let shades = [
        Palette.ocean50, Palette.ocean100, Palette.ocean200, Palette.ocean300, Palette.ocean400,
        Palette.ocean500, Palette.ocean600, Palette.ocean700, Palette.ocean800, Palette.ocean900,
    ]
    static let shadeNames = ["50", "100", "200", "300", "400", "500", "600", "700", "800", "900"]

    var color: Color { Self.shades[Self.index(shade)] }
    var topColor: Color { Self.shades[Self.index(topShade)] }
    var shadeName: String { Self.shadeNames[Self.index(shade)] }
    var topShadeName: String { Self.shadeNames[Self.index(topShade)] }

    private static func index(_ value: Double) -> Int { min(max(Int(value.rounded()), 0), 9) }
}

@MainActor @Observable
final class TopGlowTuning {
    static let shared = TopGlowTuning()

    var light: GlowStyle { didSet { save(light, "light") } }
    var dark: GlowStyle { didSet { save(dark, "dark") } }

    func style(dark isDark: Bool) -> GlowStyle { isDark ? dark : light }

    func reset(dark isDark: Bool) {
        if isDark { dark = .dark } else { light = .light }
    }

    private init() {
        light = Self.load("light", GlowStyle.light)
        dark = Self.load("dark", GlowStyle.dark)
    }

    private static let fields: [(String, WritableKeyPath<GlowStyle, Double>)] = [
        ("topShade", \.topShade), ("shade", \.shade), ("top", \.top), ("middle", \.middle),
        ("fade", \.fade), ("depth", \.depth), ("width", \.width),
    ]

    private static func load(_ mode: String, _ fallback: GlowStyle) -> GlowStyle {
        var style = fallback
        for (name, path) in fields {
            if let value = UserDefaults.standard.object(forKey: "topGlow.\(mode).\(name)") as? Double {
                style[keyPath: path] = value
            }
        }
        return style
    }

    private func save(_ style: GlowStyle, _ mode: String) {
        for (name, path) in Self.fields {
            UserDefaults.standard.set(style[keyPath: path], forKey: "topGlow.\(mode).\(name)")
        }
    }
}

/// The glow itself, `reach` tall in the middle and `width` wide: the top
/// colour at the edge deepening into the main colour, then fading out, with
/// the bottom edge curving down towards the middle.
struct TopGlow: View {
    var style: GlowStyle
    var reach: CGFloat
    var width: CGFloat

    var body: some View {
        let reach = max(reach, 1)
        let fade = min(max(style.fade, 0.02), 0.9)
        let main = style.color
        let fraction: CGFloat = 0.5
        let across = max(width * style.width, 1)
        // The main colour as one shape, so the middle isn't drawn twice: an
        // ellipse from the top centre reaching the full depth, plus a band
        // across the whole width that ends sooner at the sides.
        let shape = ZStack(alignment: .top) {
            EllipticalGradient(stops: [
                .init(color: .black, location: 0),
                .init(color: .black, location: fade),
                .init(color: .clear, location: 1),
            ], center: .top, startRadiusFraction: 0, endRadiusFraction: fraction)
            .frame(width: across / fraction, height: reach / fraction)
            .frame(width: width, height: reach, alignment: .top)
            .clipped()
            LinearGradient(stops: [
                .init(color: .black, location: fade),
                .init(color: .clear, location: 1),
            ], startPoint: .top, endPoint: .bottom)
            .frame(width: width, height: reach * 0.7)
        }
        .frame(width: width, height: reach, alignment: .top)
        ZStack(alignment: .top) {
            main.opacity(style.middle).mask(shape)
            // The lighter top colour, fading into the main one.
            LinearGradient(stops: [
                .init(color: style.topColor.opacity(style.top), location: 0),
                .init(color: style.topColor.opacity(0), location: fade),
            ], startPoint: .top, endPoint: .bottom)
            .frame(width: width, height: reach * 0.7)
        }
        .frame(width: width, height: reach, alignment: .top)
        .allowsHitTesting(false)
    }
}
