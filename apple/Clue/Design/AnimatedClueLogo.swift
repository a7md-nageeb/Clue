// In Arabic the wordmark reads دليل and the icon is mirrored; the whole logo
// runs right to left, so the wordmark slides out leftward from the icon.
// The logo's intro, from the "text only" frame in the Clue icon colours Figma
// mockup: the icon springs up from 30% out of a blur, then the wordmark slides
// out from behind it, fading in and sharpening. Tapping the logo replays it,
// on the intro screen and in Home's header. Home's pull to refresh scrubs it:
// pulling winds it back toward the first frame and holds wherever the pull
// stops. On release it plays up to the loading pose (icon up, wordmark not yet
// out) and the icon breathes while the refresh loads; when it's done, the
// rest plays and the wordmark slides out.
import SwiftUI

struct AnimatedClueLogo: View {
    /// The logo's height; the Figma timings and offsets are drawn at 96.
    var height: CGFloat
    /// Plays the intro on its own (true) or starts finished and waits.
    var intro: Bool
    /// Holds the intro until true, e.g. while the launch splash covers it.
    var ready: Bool
    /// A refresh is loading: the logo holds its loading pose and breathes.
    var loading: Bool
    /// How far a pull to refresh has gone: 0 at rest, 1 at the first frame.
    var pull: CGFloat
    /// The pull is still held: loading waits for the release.
    var held: Bool

    /// The whole intro, so callers can wait for it.
    static let duration: Duration = .milliseconds(1500)
    fileprivate static let end = 1.5
    /// The loading pose: the icon is up and the wordmark hasn't started.
    private static let loadingPose = 0.35

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Where the logo is on its timeline, in seconds.
    @State private var time: Double
    @State private var run = 0
    @State private var playing = false
    /// After a refresh plays it, pulling is ignored until the list is at rest.
    @State private var pullLocked = false
    /// A refresh started mid-pull: it shows once the finger lifts.
    @State private var pendingLoad = false
    /// The refresh finished while still held: the rest plays on release.
    @State private var pendingPlay = false
    /// The breathing while loading, 0 to 1 and back.
    @State private var breath = 0.0

    init(height: CGFloat = 96, intro: Bool = true, ready: Bool = true, loading: Bool = false, pull: CGFloat = 0, held: Bool = false) {
        self.height = height
        self.intro = intro
        self.ready = ready
        self.loading = loading
        self.pull = pull
        self.held = held
        _time = State(initialValue: intro ? 0 : Self.end)
    }

    var body: some View {
        LogoArt(time: time, breath: breath, arabic: ClueLanguage.isArabic)
            // The artwork is 125×45, or 129×45 with the دليل wordmark. It
            // shrinks to fit narrow widths.
            .aspectRatio(ClueLanguage.isArabic ? LogoArt.arabicWidth / 45 : 125 / 45, contentMode: .fit)
            .frame(maxHeight: height)
            .contentShape(Rectangle())
            .onTapGesture {
                guard !loading else { return }
                if !reduceMotion { Haptics.logo() }
                play()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(ClueLanguage.isArabic ? "دليل" : "Clue")
            .accessibilityAddTraits(.isImage)
            .onAppear { if intro && ready { play() } else if reduceMotion { time = Self.end } }
            .onChange(of: ready) { if intro && ready && run == 0 { play() } }
            .onChange(of: loading) { loading ? startLoading() : finishLoading() }
            .onChange(of: held) {
                guard !held else { return }
                if pendingLoad { pendingLoad = false; startLoading() }
                if pendingPlay { pendingPlay = false; play(fromPull: true) }
            }
            .onChange(of: pull) { scrub(to: pull) }
    }

    private func scrub(to pull: CGFloat) {
        if pull <= 0 { pullLocked = false }
        guard !reduceMotion, !playing, !pullLocked else { return }
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) { time = Self.end * (1 - min(max(pull, 0), 1)) }
    }

    /// Plays up to the loading pose, then breathes until the refresh is done.
    private func startLoading() {
        guard !reduceMotion else { return }
        if held { pendingLoad = true; return }
        run += 1
        let id = run
        playing = true
        pullLocked = true
        let breathe = {
            guard id == run, loading else { return }
            withAnimation(.easeInOut(duration: 0.6).repeatForever(autoreverses: true)) { breath = 1 }
        }
        if time < Self.loadingPose {
            withAnimation(.linear(duration: Self.loadingPose - time)) { time = Self.loadingPose } completion: { breathe() }
        } else {
            breathe()
        }
    }

    /// The refresh is done: the breathing settles and the rest plays.
    private func finishLoading() {
        if pendingLoad {
            // Done before the finger lifted: play straight through on release.
            pendingLoad = false
            pendingPlay = true
            return
        }
        guard !reduceMotion, playing else { return }
        withAnimation(.easeOut(duration: 0.3)) { breath = 0 }
        play(fromPull: true)
    }

    /// Plays to the end: from the start when finished, else from where a pull left it.
    private func play(fromPull: Bool = false) {
        guard !reduceMotion else { time = Self.end; return }
        run += 1
        let id = run
        playing = true
        if fromPull { pullLocked = true }
        if time >= Self.end - 0.001 {
            var reset = Transaction()
            reset.disablesAnimations = true
            withTransaction(reset) { time = 0 }
        }
        // Let a reset land before animating away from it.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(16))
            guard id == run else { return }
            withAnimation(.linear(duration: max(Self.end - time, 0.01))) {
                time = Self.end
            } completion: {
                if id == run { playing = false }
            }
        }
    }
}

/// The icon and wordmark drawn at one moment of the intro.
private struct LogoArt: View, Animatable {
    var time: Double
    /// The loading breath: the icon swells a little and softens.
    var breath: Double
    /// In Arabic: the icon mirrored and the دليل wordmark, laid out right to left.
    var arabic = false
    /// Icon 40.48 + gap 11 + the دليل wordmark (166.3×96 drawn 45 high).
    static let arabicWidth = 40.4824 + 11 + 166.2549 * 45 / 96
    var animatableData: AnimatablePair<Double, Double> {
        get { AnimatablePair(time, breath) }
        set { time = newValue.first; breath = newValue.second }
    }

    var body: some View {
        let f = LogoFrame(time: time)
        GeometryReader { geo in
            // 45 units tall, with 11 units between icon and wordmark. The
            // Figma offsets and blurs are drawn at a 96pt logo; k scales them.
            let unit = geo.size.height / 45
            let k = geo.size.height / 96
            HStack(spacing: 11 * unit) {
                let scale = f.iconScale * (1 + 0.12 * breath)
                Image("clue_logo_icon").resizable().scaledToFit()
                    .scaleEffect(x: arabic ? -scale : scale, y: scale)
                    .blur(radius: (f.iconBlur + 2.5 * breath) * k)
                // Right to left, the HStack puts the icon on the right and
                // the offset flips, so the slide starts behind the icon.
                Image(arabic ? "clue_logo_wordmark_ar" : "clue_logo_wordmark").resizable().scaledToFit()
                    .offset(x: f.wordOffset * k)
                    .opacity(f.wordOpacity)
                    .blur(radius: f.wordBlur * k)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
    }
}

/// The Figma keyframes as curves over time. AnimatedClueLogo.kt matches it.
private struct LogoFrame {
    var iconScale: Double
    var iconBlur: Double
    var wordOffset: Double
    var wordOpacity: Double
    var wordBlur: Double

    private static let easeOut = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0, y: 0), endControlPoint: UnitPoint(x: 0.58, y: 1))
    private static let slide = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.16, y: 1), endControlPoint: UnitPoint(x: 0.3, y: 1))

    init(time t: Double) {
        if t >= AnimatedClueLogo.end {
            iconScale = 1; iconBlur = 0; wordOffset = 0; wordOpacity = 1; wordBlur = 0
            return
        }
        func ease(_ curve: UnitCurve, _ x: Double) -> Double { curve.value(at: min(max(x, 0), 1)) }
        // Icon: a spring from 30% (bounce 0.35 over 1.2s), sharpening over 0.9s.
        iconScale = 0.3 + 0.7 * Self.spring(max(t, 0))
        iconBlur = 8 * (1 - ease(Self.easeOut, t / 0.9))
        // Wordmark, from 0.35s: slides 36pt over 1.15s, fades in over 0.7s,
        // sharpens over 0.9s.
        let w = t - 0.35
        wordOffset = -36 * (1 - ease(Self.slide, w / 1.15))
        wordOpacity = ease(Self.easeOut, w / 0.7)
        wordBlur = 7 * (1 - ease(Self.easeOut, w / 0.9))
    }

    /// An underdamped spring from 0 to 1: damping 1 − bounce, period 1.2s.
    private static func spring(_ t: Double) -> Double {
        let zeta = 0.65, omega = 2 * Double.pi / 1.2
        let damped = omega * (1 - zeta * zeta).squareRoot()
        return 1 - exp(-zeta * omega * t) * (cos(damped * t) + zeta * omega / damped * sin(damped * t))
    }
}
