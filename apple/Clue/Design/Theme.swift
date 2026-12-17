// Design tokens: colors, fonts and text metrics.
import CoreText
import SwiftUI
#if os(iOS)
import UIKit
#if os(iOS)
import CoreHaptics
#endif
#endif

extension Color {
    /// `0xAARRGGBB`: alpha first, then red, green, blue.
    init(argb: UInt32) {
        self.init(
            .sRGB,
            red: Double((argb >> 16) & 0xFF) / 255,
            green: Double((argb >> 8) & 0xFF) / 255,
            blue: Double(argb & 0xFF) / 255,
            opacity: Double((argb >> 24) & 0xFF) / 255
        )
    }

    /// White at `alpha` opacity.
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
    /// Registers the bundled Nunito and Rubik files. Call once at launch.
    static func register() {
        for name in ["Nunito-Regular", "Nunito-Medium", "Nunito-Bold", "Rubik-Variable"] {
            if let url = Bundle.main.url(forResource: name, withExtension: "ttf") {
                CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
            }
        }
    }
}

extension Font {
    /// Nunito at a numeric weight: 400, 500 or 700 are bundled.
    /// Arabic letters, which Nunito doesn't have, come from Rubik at the
    /// same weight, so Arabic screens and Arabic notes match the rest.
    static func nunito(_ size: CGFloat, _ weight: Int = 400) -> Font {
        Font(ClueFonts.font(size: size, weight: weight))
    }
}

/// The language the app is showing, which can differ from the phone's.
enum ClueLanguage {
    /// Arabic: the logo is the mirrored icon alone, without the wordmark.
    static let isArabic = Bundle.main.preferredLocalizations.first == "ar"
}

/// Nunito with Rubik behind it for Arabic, cached per size and weight.
enum ClueFonts {
    nonisolated(unsafe) private static var cache: [String: CTFont] = [:]
    private static let lock = NSLock()

    static func font(size: CGFloat, weight: Int) -> CTFont {
        let name = switch weight {
        case ..<500: "Nunito-Regular"
        case 500..<600: "Nunito-Medium"
        default: "Nunito-Bold"
        }
        let key = "\(name)-\(size)"
        lock.lock(); defer { lock.unlock() }
        if let font = cache[key] { return font }
        // Rubik is one variable font: pick its weight on the "wght" axis.
        let wght = 0x7767_6874 // 'wght'
        let rubik = CTFontDescriptorCreateWithAttributes([
            kCTFontFamilyNameAttribute: "Rubik",
            kCTFontVariationAttribute: [wght: Double(min(max(weight, 300), 900))],
        ] as CFDictionary)
        let descriptor = CTFontDescriptorCreateWithAttributes([
            kCTFontNameAttribute: name,
            kCTFontCascadeListAttribute: [rubik],
        ] as CFDictionary)
        let font = CTFontCreateWithFontDescriptor(descriptor, size, nil)
        cache[key] = font
        return font
    }
}

extension View {
    /// A line height as a multiple of the font size: line box = size × height.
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

/// Haptics named by what happened, each played with the feedback iOS itself
/// uses for that moment. Generators are kept and prepared ahead of drags and
/// swipes so the first tick isn't late. The Mac plays none.
@MainActor
enum Haptics {
    #if os(iOS)
    private static let selectionGenerator = UISelectionFeedbackGenerator()
    private static let notificationGenerator = UINotificationFeedbackGenerator()
    private static let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private static let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private static let softImpact = UIImpactFeedbackGenerator(style: .soft)
    private static let rigidImpact = UIImpactFeedbackGenerator(style: .rigid)
    #endif

    /// A value stepped: a slider notch, a picker or filter choice.
    static func selection() {
        #if os(iOS)
        selectionGenerator.selectionChanged()
        selectionGenerator.prepare()
        #endif
    }

    /// A light tap on a control that acts at once.
    static func tap() {
        #if os(iOS)
        lightImpact.impactOccurred()
        #endif
    }

    /// A switch turned on (a crisp tap) or off (a softer one).
    static func toggle(on: Bool) {
        #if os(iOS)
        if on { rigidImpact.impactOccurred(intensity: 0.7) } else { softImpact.impactOccurred(intensity: 0.6) }
        #endif
    }

    /// Something meaningful opened, such as a shared link arriving.
    static func confirm() {
        #if os(iOS)
        mediumImpact.impactOccurred()
        #endif
    }

    /// A long press that opens a menu: a firm tap the moment it lands.
    static func menuOpen() {
        #if os(iOS)
        mediumImpact.impactOccurred(intensity: 1)
        #endif
    }

    /// A row or chip lifted to be dragged; readies the ticks that follow.
    static func dragStart() {
        #if os(iOS)
        mediumImpact.impactOccurred()
        selectionGenerator.prepare()
        softImpact.prepare()
        #endif
    }

    /// The dragged item moved past a neighbor.
    static func dragMove() {
        #if os(iOS)
        selectionGenerator.selectionChanged()
        selectionGenerator.prepare()
        #endif
    }

    /// The dragged item settled into place.
    static func dragDrop() {
        #if os(iOS)
        softImpact.impactOccurred()
        #endif
    }

    /// Call as a swipe begins, so the threshold tick lands on time.
    static func prepareThreshold() {
        #if os(iOS)
        rigidImpact.prepare()
        #endif
    }

    /// A swipe crossed the point where letting go acts.
    static func threshold() {
        #if os(iOS)
        rigidImpact.impactOccurred()
        #endif
    }

    /// Done: copied, archived, restored.
    static func success() {
        #if os(iOS)
        notificationGenerator.notificationOccurred(.success)
        #endif
    }

    /// Done, but worth a second look: a note deleted.
    static func warning() {
        #if os(iOS)
        notificationGenerator.notificationOccurred(.warning)
        #endif
    }

    /// Something failed.
    static func error() {
        #if os(iOS)
        notificationGenerator.notificationOccurred(.error)
        #endif
    }

    /// Copied to the clipboard: Clue's own "snap", a light tick then a firm,
    /// crisp click 55 ms later with a short soft tail. Used for copying only.
    static func copy() {
        #if os(iOS)
        if !SignatureHaptics.shared.play(SignatureHaptics.copy) {
            notificationGenerator.notificationOccurred(.success)
        }
        #endif
    }

    /// The logo replayed by a tap, timed to its animation: a rounded thump as
    /// the icon springs up and swells, then a bright tick and a fading glide
    /// as the wordmark slides out at 0.35 s.
    static func logo() {
        #if os(iOS)
        if !SignatureHaptics.shared.play(SignatureHaptics.logo) {
            softImpact.impactOccurred(intensity: 1)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { lightImpact.impactOccurred(intensity: 0.7) }
        }
        #endif
    }
}

#if os(iOS)
/// The two custom Core Haptics patterns. The engine starts on first use,
/// shuts itself down when idle and restarts after the system resets it.
@MainActor
private final class SignatureHaptics {
    static let shared = SignatureHaptics()
    private var engine: CHHapticEngine?
    private let supported = CHHapticEngine.capabilitiesForHardware().supportsHaptics

    private static func tick(_ time: TimeInterval, _ intensity: Float, _ sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: time)
    }

    private static func hum(_ time: TimeInterval, _ duration: TimeInterval, _ intensity: Float, _ sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: time, duration: duration)
    }

    /// Fades a continuous event's intensity from 1× to 0 over its length.
    private static func fade(_ time: TimeInterval, _ duration: TimeInterval) -> CHHapticParameterCurve {
        CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
            .init(relativeTime: 0, value: 1),
            .init(relativeTime: duration, value: 0),
        ], relativeTime: time)
    }

    static let copy: CHHapticPattern? = try? CHHapticPattern(events: [
        tick(0, 0.5, 1),
        tick(0.055, 1, 0.65),
        hum(0.06, 0.07, 0.3, 0.3),
    ], parameterCurves: [fade(0.06, 0.07)])

    static let logo: CHHapticPattern? = try? CHHapticPattern(events: [
        // The icon springs up out of the blur.
        tick(0, 0.75, 0.25),
        hum(0, 0.3, 0.55, 0.1),
        // The wordmark slides out.
        tick(0.35, 0.5, 0.9),
        hum(0.36, 0.4, 0.35, 0.7),
    ], parameterCurves: [fade(0, 0.3), fade(0.36, 0.4)])

    /// Plays a pattern; false when the device or engine can't, so the caller
    /// falls back to the standard feedback.
    func play(_ pattern: CHHapticPattern?) -> Bool {
        guard supported, let pattern else { return false }
        do {
            let engine = try readyEngine()
            try engine.start()
            try engine.makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate)
            return true
        } catch {
            self.engine = nil
            return false
        }
    }

    private func readyEngine() throws -> CHHapticEngine {
        if let engine { return engine }
        let engine = try CHHapticEngine()
        engine.playsHapticsOnly = true
        engine.isAutoShutdownEnabled = true
        engine.resetHandler = { [weak engine] in try? engine?.start() }
        engine.stoppedHandler = { _ in
            Task { @MainActor in SignatureHaptics.shared.engine = nil }
        }
        self.engine = engine
        return engine
    }
}
#endif

// MARK: Text direction

extension String {
    /// The direction its first letter is written in: right to left for
    /// Arabic or Hebrew, left to right for other letters, nil with no letters.
    var writingDirection: LayoutDirection? {
        for scalar in unicodeScalars {
            let v = scalar.value
            if (0x0590...0x08FF).contains(v) || (0xFB1D...0xFDFF).contains(v) || (0xFE70...0xFEFF).contains(v) {
                return .rightToLeft
            }
            if CharacterSet.letters.contains(scalar) { return .leftToRight }
        }
        return nil
    }
}

/// Lays out a piece of user text in its own direction, so an English note
/// stays left-aligned in the Arabic app and an Arabic note right-aligned in
/// the English one. Text with no letters follows the page.
private struct OwnTextDirection: ViewModifier {
    var text: String
    @Environment(\.layoutDirection) private var page

    func body(content: Content) -> some View {
        content.environment(\.layoutDirection, text.writingDirection ?? page)
    }
}

extension View {
    func textDirection(of text: String) -> some View { modifier(OwnTextDirection(text: text)) }
}

