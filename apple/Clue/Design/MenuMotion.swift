// How menus and popovers (the more menu, the color filter) open and close:
// they grow from where they were opened while coming into focus. The values
// are tuned in Settings › Developer Tools and kept in UserDefaults.
// MenuMotion.kt on Android uses the same values and defaults.
import SwiftUI

@MainActor @Observable
final class MenuMotion {
    static let shared = MenuMotion()

    static let defaultScale = 0.66
    static let defaultBlur = 14.0
    static let defaultDuration = 0.4
    static let defaultBounce = 0.2
    static let defaultLongPress = 0.24
    static let defaultPageBlur = 5.0
    static let defaultPageDim = 0.06
    static let defaultJiggleAngle = 1.6
    static let defaultJiggleRock = 0.14
    static let defaultJiggleBob = 0.6
    static let defaultJiggleBounce = 0.18
    static let defaultJiggleVariance = 0.025
    static let defaultJiggleHold = 0.15

    /// The size a menu starts at, from 0.5 (half) to 1 (no scaling).
    var scale: Double { didSet { save(scale, "scale") } }
    /// The blur a menu starts with, in points.
    var blur: Double { didSet { save(blur, "blur") } }
    /// The spring's length in seconds.
    var duration: Double { didSet { save(duration, "duration") } }
    /// 0 settles without overshoot; higher values overshoot more.
    var bounce: Double { didSet { save(bounce, "bounce") } }
    /// How long a press must be held to open a menu (cards and chips), in seconds.
    var longPress: Double { didSet { save(longPress, "longPress") } }
    /// How much the page behind an open menu is blurred, 0 to 24. SwiftUI
    /// can only blur what's behind with a material, so iOS and the Mac fade
    /// the thinnest material in by this much (24 is fully frosted); Android
    /// blurs by exactly this many dp.
    var pageBlur: Double { didSet { save(pageBlur, "backdropBlur") } }
    /// How dark the page behind an open menu gets, 0 to 0.4 (black's opacity).
    var pageDim: Double { didSet { save(pageDim, "pageDim") } }
    /// The tabs' jiggle while arranging (see Jiggle in HomeView.swift): how far
    /// each tab rocks either way, in degrees.
    var jiggleAngle: Double { didSet { save(jiggleAngle, "jiggleAngle") } }
    /// Seconds for one rock from one side to the other.
    var jiggleRock: Double { didSet { save(jiggleRock, "jiggleRock") } }
    /// How far each tab bobs up and down, in points.
    var jiggleBob: Double { didSet { save(jiggleBob, "jiggleBob") } }
    /// Seconds for one bob from top to bottom.
    var jiggleBounce: Double { didSet { save(jiggleBounce, "jiggleBounce") } }
    /// How much each tab's timing differs from the others, ± seconds.
    var jiggleVariance: Double { didSet { save(jiggleVariance, "jiggleVariance") } }
    /// While arranging, how long a tab is held before it can be dragged; a
    /// quicker swipe scrolls the row instead. Seconds.
    var jiggleHold: Double { didSet { save(jiggleHold, "jiggleHold") } }
    /// Swiping down on a filter chip opens its color filter, like a long press.
    var swipeForColorFilter: Bool {
        didSet { UserDefaults.standard.set(swipeForColorFilter, forKey: Self.key("swipeForColorFilter")) }
    }

    var animation: Animation { .spring(duration: duration, bounce: bounce) }

    private init() {
        let d = UserDefaults.standard
        scale = d.object(forKey: Self.key("scale")) as? Double ?? Self.defaultScale
        blur = d.object(forKey: Self.key("blur")) as? Double ?? Self.defaultBlur
        duration = d.object(forKey: Self.key("duration")) as? Double ?? Self.defaultDuration
        bounce = d.object(forKey: Self.key("bounce")) as? Double ?? Self.defaultBounce
        longPress = d.object(forKey: Self.key("longPress")) as? Double ?? Self.defaultLongPress
        pageBlur = d.object(forKey: Self.key("backdropBlur")) as? Double ?? Self.defaultPageBlur
        pageDim = d.object(forKey: Self.key("pageDim")) as? Double ?? Self.defaultPageDim
        swipeForColorFilter = d.object(forKey: Self.key("swipeForColorFilter")) as? Bool ?? true
        jiggleAngle = d.object(forKey: Self.key("jiggleAngle")) as? Double ?? Self.defaultJiggleAngle
        jiggleRock = d.object(forKey: Self.key("jiggleRock")) as? Double ?? Self.defaultJiggleRock
        jiggleBob = d.object(forKey: Self.key("jiggleBob")) as? Double ?? Self.defaultJiggleBob
        jiggleBounce = d.object(forKey: Self.key("jiggleBounce")) as? Double ?? Self.defaultJiggleBounce
        jiggleVariance = d.object(forKey: Self.key("jiggleVariance")) as? Double ?? Self.defaultJiggleVariance
        jiggleHold = d.object(forKey: Self.key("jiggleHold")) as? Double ?? Self.defaultJiggleHold
    }

    func resetJiggle() {
        jiggleAngle = Self.defaultJiggleAngle
        jiggleRock = Self.defaultJiggleRock
        jiggleBob = Self.defaultJiggleBob
        jiggleBounce = Self.defaultJiggleBounce
        jiggleVariance = Self.defaultJiggleVariance
        jiggleHold = Self.defaultJiggleHold
    }

    func reset() {
        scale = Self.defaultScale
        blur = Self.defaultBlur
        duration = Self.defaultDuration
        bounce = Self.defaultBounce
        longPress = Self.defaultLongPress
        pageBlur = Self.defaultPageBlur
        pageDim = Self.defaultPageDim
    }

    private static func key(_ name: String) -> String { "clue.dev.menu.\(name)" }
    private func save(_ value: Double, _ name: String) { UserDefaults.standard.set(value, forKey: Self.key(name)) }
}

/// A long press that opens a menu: while held, the view lifts (grows a
/// little and casts a soft shadow) over the press's length, so it's clear
/// the menu is coming; it settles back when let go or when the menu opens.
struct LongPressLift: ViewModifier {
    var scale: CGFloat = 1.03
    var perform: () -> Void
    @State private var lifted = false

    func body(content: Content) -> some View {
        let duration = MenuMotion.shared.longPress
        content
            .scaleEffect(lifted ? scale : 1)
            .shadow(color: .black.opacity(lifted ? 0.12 : 0), radius: lifted ? 14 : 0, y: lifted ? 6 : 0)
            .onLongPressGesture(minimumDuration: duration) {
                settle()
                perform()
            } onPressingChanged: { pressing in
                if pressing {
                    withAnimation(.easeIn(duration: duration)) { lifted = true }
                } else {
                    settle()
                }
            }
    }

    private func settle() {
        guard lifted else { return }
        withAnimation(.spring(duration: 0.35, bounce: 0.3)) { lifted = false }
    }
}

extension View {
    /// A long press (held for Developer Tools' Long press time) with the lift effect.
    func longPressLift(scale: CGFloat = 1.03, perform: @escaping () -> Void) -> some View {
        modifier(LongPressLift(scale: scale, perform: perform))
    }
}

/// Scale, blur and fade together; `shown` 0 is closed, 1 is open.
private struct MenuMotionEffect: ViewModifier, Animatable {
    var shown: Double
    var scale: Double
    var blur: Double
    var anchor: UnitPoint

    var animatableData: Double {
        get { shown }
        set { shown = newValue }
    }

    func body(content: Content) -> some View {
        let s = scale + (1 - scale) * shown
        content
            .scaleEffect(s, anchor: anchor)
            .blur(radius: blur * max(0, 1 - shown))
            .opacity(min(max(shown, 0), 1))
    }
}

extension AnyTransition {
    /// A menu growing out of `anchor`, with the current Developer Tools values.
    @MainActor static func menuMotion(anchor: UnitPoint) -> AnyTransition {
        let motion = MenuMotion.shared
        return .modifier(
            active: MenuMotionEffect(shown: 0, scale: motion.scale, blur: motion.blur, anchor: anchor),
            identity: MenuMotionEffect(shown: 1, scale: motion.scale, blur: motion.blur, anchor: anchor)
        )
    }
}

/// Behind an open menu: the page blurred and slightly dimmed, with a hole
/// where the pressed card, chip or button is, so it and the menu stand out.
/// `hole` is in global coordinates.
struct FocusBackdrop: View {
    var hole: CGRect?
    var cornerRadius: CGFloat = 16

    var body: some View {
        GeometryReader { geo in
            let origin = geo.frame(in: .global).origin
            let motion = MenuMotion.shared
            ZStack {
                // A light frost: the thinnest material, faded by Page blur.
                if motion.pageBlur > 0.1 {
                    Rectangle().fill(.ultraThinMaterial).opacity(min(motion.pageBlur / 24, 1))
                }
                Color.black.opacity(motion.pageDim)
            }
            .mask {
                Rectangle()
                    .overlay {
                        if let hole {
                            RoundedRectangle(cornerRadius: min(cornerRadius, hole.height / 2), style: .continuous)
                                .frame(width: hole.width, height: hole.height)
                                .position(x: hole.midX - origin.x, y: hole.midY - origin.y)
                                .blendMode(.destinationOut)
                        }
                    }
                    .compositingGroup()
            }
        }
        // The hole is in screen positions, which run left to right even in Arabic.
        .environment(\.layoutDirection, .leftToRight)
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }
}
