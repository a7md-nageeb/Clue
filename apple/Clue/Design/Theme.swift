// Design tokens copied from the Flutter app: lib/core/theme/app_theme.dart.
import CoreText
import SwiftUI
#if os(iOS)
import UIKit
#endif

extension Color {
    /// `0xAARRGGBB`, the same notation as Flutter's `Color(...)`.
    init(argb: UInt32) {
        self.init(
            .sRGB,
            red: Double((argb >> 16) & 0xFF) / 255,
            green: Double((argb >> 8) & 0xFF) / 255,
            blue: Double(argb & 0xFF) / 255,
            opacity: Double((argb >> 24) & 0xFF) / 255
        )
    }

    /// Flutter `Colors.white.withValues(alpha:)`.
    static func white(_ alpha: Double) -> Color { Color.white.opacity(alpha) }
    static func black(_ alpha: Double) -> Color { Color.black.opacity(alpha) }
}

enum Palette {
    static let white2 = Color(argb: 0xFFF8F8FF)
    static let black = Color(argb: 0xFF141414)

    static let charcoal50 = Color(argb: 0xFFF5F5F7)
    static let charcoal100 = Color(argb: 0xFFE5E5E8)
    static let charcoal200 = Color(argb: 0xFFC2C2C6)
    static let charcoal300 = Color(argb: 0xFFA0A0A2)
    static let charcoal400 = Color(argb: 0xFF7D7D80)
    static let charcoal500 = Color(argb: 0xFF5C5C5E)
    static let charcoal600 = Color(argb: 0xFF404041)
    static let charcoal700 = Color(argb: 0xFF292929)
    static let charcoal800 = Color(argb: 0xFF1A1A1A)
    static let charcoal900 = Color(argb: 0xFF141414)

    static let ocean50 = Color(argb: 0xFFF0F6FF)
    static let ocean100 = Color(argb: 0xFFC4DBFF)
    static let ocean200 = Color(argb: 0xFF98C0FF)
    static let ocean300 = Color(argb: 0xFF669DF2)
    static let ocean400 = Color(argb: 0xFF5286D5)
    static let ocean500 = Color(argb: 0xFF4170B8)
    static let ocean600 = Color(argb: 0xFF315B9B)
    static let ocean700 = Color(argb: 0xFF24477D)
    static let ocean800 = Color(argb: 0xFF183560)
    static let ocean900 = Color(argb: 0xFF0F2343)

    static let green = Color(argb: 0xFF2CC75C)
    static let coral50 = Color(argb: 0xFFFFEFEF)
    static let coral = Color(argb: 0xFFFF6464)
    static let coral600 = Color(argb: 0xFF992929)
    static let orange = Color(argb: 0xFFBA6B27)
    static let teal = Color(argb: 0xFF3BC9BC)
    static let yellow = Color(argb: 0xFFFFDC49)

    static let darkBackground = charcoal900
    static let darkSurface = charcoal800
    static let darkCard = charcoal700
    static let lightBackground = charcoal50
    static let primaryOcean = ocean300
    static let deleteRed = coral

    static func background(_ dark: Bool) -> Color { dark ? darkBackground : lightBackground }
}

// MARK: Nunito

enum Nunito {
    /// Registers the bundled Nunito files (the same ones google_fonts
    /// downloads for the Flutter app). Call once at launch.
    static func register() {
        for name in ["Nunito-Regular", "Nunito-Medium", "Nunito-Bold"] {
            if let url = Bundle.main.url(forResource: name, withExtension: "ttf") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }
}

extension Font {
    /// Nunito at a Flutter `FontWeight`: 400, 500 or 700 are bundled.
    static func nunito(_ size: CGFloat, _ weight: Int = 400) -> Font {
        let name = switch weight {
        case ..<500: "Nunito-Regular"
        case 500..<600: "Nunito-Medium"
        default: "Nunito-Bold"
        }
        return .custom(name, fixedSize: size)
    }
}

extension View {
    /// Flutter `TextStyle(height:)`: line box = size × height.
    func lineHeight(_ height: CGFloat, size: CGFloat) -> some View {
        let font = Nunito.lineHeight("Nunito-Regular", size: size)
        let extra = max(0, size * height - font)
        return padding(.vertical, extra / 2).lineSpacing(extra)
    }
}

// MARK: Note text size

enum NoteTextSizes {
    static let sizes: [CGFloat] = [14, 16, 18, 20, 22]
    static let defaultIndex = 2
    static let stepPx: CGFloat = 2

    static func clamp(_ index: Int) -> Int { min(max(index, 0), sizes.count - 1) }
    static func scaled(from base: CGFloat, _ index: Int) -> CGFloat {
        base + CGFloat(clamp(index) - defaultIndex) * stepPx
    }
}

// MARK: Haptics

enum Haptics {
    /// Two selection ticks 70 ms apart, as `AppHaptics.copySuccess`.
    /// Flutter's haptics do nothing on macOS, so these don't either.
    static func copySuccess() {
        #if os(iOS)
        let tick = UISelectionFeedbackGenerator()
        tick.selectionChanged()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.07) { tick.selectionChanged() }
        #endif
    }

    static func selection() {
        #if os(iOS)
        UISelectionFeedbackGenerator().selectionChanged()
        #endif
    }

    /// A long press that opens a menu: a firm tap the moment it lands.
    static func longPress() {
        #if os(iOS)
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred(intensity: 1)
        #endif
    }

    static func medium() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        #endif
    }

    static func heavy() {
        #if os(iOS)
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        #endif
    }
}
