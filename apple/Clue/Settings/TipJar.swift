// Optional tips: three StoreKit 2 consumables, set up in App Store Connect.
// Clue stays free; a tip unlocks nothing. Where the App Store can't serve
// the products (the Mac app outside the Mac App Store, products not yet
// approved), the Support sheet still shows the tip buttons, at placeholder
// prices, and a tap says why tips can't be paid yet.
import ClueKit
import StoreKit
import SwiftUI

@MainActor
@Observable
final class TipJar {
    static let productIDs = [
        "com.forgottenthings.clue.tip.small",
        "com.forgottenthings.clue.tip.medium",
        "com.forgottenthings.clue.tip.large",
    ]

    private(set) var products: [Product] = []
    /// The App Store has answered, with products or without.
    private(set) var loaded = false
    private(set) var purchasing: String?
    private var updates: Task<Void, Never>?

    func load() async {
        if updates == nil {
            // Finish tips that complete later (Ask to Buy, interrupted purchases).
            updates = Task {
                for await result in Transaction.updates {
                    if case .verified(let transaction) = result { await transaction.finish() }
                }
            }
        }
        guard products.isEmpty else { return }
        let loaded = (try? await Product.products(for: Self.productIDs)) ?? []
        products = loaded.sorted { $0.price < $1.price }
        self.loaded = true
    }

    /// True when the tip went through; nil when cancelled or pending.
    func buy(_ product: Product) async -> Bool? {
        purchasing = product.id
        defer { purchasing = nil }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                return true
            case .success(.unverified):
                return false
            case .userCancelled, .pending:
                return nil
            @unknown default:
                return nil
            }
        } catch {
            return false
        }
    }
}

/// The Support Clue sheet, from the menu: share Clue, or leave a tip. When
/// the App Store can't offer the tips, their buttons still show and say why.
struct SupportSheet: View {
    var onClose: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme
    @State private var jar = TipJar()

    var body: some View {
        let dark = scheme == .dark
        let text = dark ? Color.white : Palette.charcoal900
        let muted = dark ? Color.white(0.5) : Palette.charcoal400
        let secondary = dark ? Color.white(0.58) : Palette.charcoal500
        VStack(alignment: .leading, spacing: 16) {
            header(dark: dark)
            ShareLink(item: AppLinks.share, message: Text("Clue keeps the little things you need one tap away.")) {
                HStack(spacing: 12) {
                    ClueIcon.line("share-network").icon(24, muted)
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Share Clue").font(.nunito(16, 600)).foregroundStyle(text)
                        Text("Tell a friend. It’s free and helps the most.").font(.nunito(14)).foregroundStyle(secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(12)
                .background(GlassCard(radius: 16))
                .contentShape(Rectangle())
            }
            .buttonStyle(PressStyle())
            // Shown with the sheet; the store's prices fill in when it answers.
            VStack(alignment: .leading, spacing: 8) {
                    Text("Or leave a tip").font(.nunito(16, 700)).foregroundStyle(muted)
                    HStack(spacing: 8) {
                        if jar.products.isEmpty {
                            // Until the store answers: the usual prices, quiet on tap.
                            // With no tips from it: the same buttons, explaining why on tap.
                            ForEach(Self.placeholderPrices, id: \.self) { price in
                                SecondaryButton(action: { if jar.loaded { tipsUnavailable() } }) {
                                    Text(verbatim: price).font(.nunito(16, 700)).foregroundStyle(text).lineLimit(1)
                                }
                                .frame(height: 48)
                                .accessibilityLabel(Text("Tip \(price)"))
                            }
                        }
                        ForEach(jar.products, id: \.id) { product in
                            SecondaryButton(action: { tip(product) }) {
                                Text(verbatim: product.displayPrice)
                                    .font(.nunito(16, 700)).foregroundStyle(text)
                                    .lineLimit(1)
                                    .opacity(jar.purchasing == product.id ? 0.4 : 1)
                            }
                            .frame(height: 48)
                            .disabled(jar.purchasing != nil)
                            .accessibilityLabel(Text("Tip \(product.displayPrice)"))
                        }
                    }
                    Text("A tip unlocks nothing extra. Paid through the App Store.")
                        .font(.nunito(13)).foregroundStyle(secondary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(4)
        .task { await jar.load() }
    }

    /// A big centered illustration (the Clue logo mark with a heart; the note
    /// drawing, `support_illustration`, is the other option) over a
    /// centered title and message, with the close button in its corner.
    private func header(dark: Bool) -> some View {
        let textColor = dark ? Color.white : Palette.ocean900
        return VStack(spacing: 0) {
            FloatingIllustration()
                .padding(.top, 8)
            Text("Support Clue")
                .font(.nunito(26, 800))
                .tracking(-0.25)
                .foregroundStyle(textColor)
                .multilineTextAlignment(.center)
                .padding(.top, 16)
            Text("Clue is free and always will be. If it helps you, here are two ways to give back.")
                .font(.nunito(17, 500))
                .lineHeight(24 / 17, size: 17)
                .foregroundStyle(dark ? Color.white(0.7) : Palette.ocean900.opacity(0.7))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
    }

    /// Shown until the App Store serves the real tips.
    static let placeholderPrices = ["$0.99", "$2.99", "$4.99"]

    private func tipsUnavailable() {
        #if os(macOS)
        let reason = String(localized: "Tips aren’t available yet. They’ll work in the Mac App Store version of Clue.")
        #else
        let reason = String(localized: "Tips aren’t available yet. They’re waiting for App Store approval.")
        #endif
        model.toasts.show(reason, isSuccess: false, duration: .seconds(4))
    }

    private func tip(_ product: Product) {
        Task {
            switch await jar.buy(product) {
            case true?:
                onClose()
                model.toasts.show(String(localized: "Thank you for supporting Clue!"))
            case false?: model.toasts.show(String(localized: "The tip didn’t go through."), isSuccess: false)
            case nil: break
            }
        }
    }
}

/// One slow, smooth wave: rests at 0 and reaches `amp` half a `period`
/// after `phase`. Every period divides `SupportMotion.loop`, so the whole
/// scene repeats without a jump (as in Figma's 6 s timeline).
enum SupportMotion {
    static let loop: Double = 6

    static func wave(_ t: Double, amp: Double, period: Double, phase: Double) -> Double {
        amp * (1 - cos(2 * .pi * (t - phase) / period)) / 2
    }

    /// 0 at rest, rising to 1 at 40% of a twinkle and back by its end.
    static func twinkle(_ t: Double, starts: [Double], length: Double) -> Double {
        for start in starts where t >= start && t <= start + length {
            let u = (t - start) / length
            let x = u < 0.4 ? u / 0.4 : (1 - u) / 0.6
            return x * x * (3 - 2 * x)
        }
        return 0
    }
}

/// The Support drawing in layers that each float on their own: the drawing
/// slowest, the big heart twice as quick and out of step, and the small
/// hearts at their own pace, drifting a little sideways. Still with Reduce
/// Motion.
private struct FloatingIllustration: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let t = reduceMotion ? 0 : context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: SupportMotion.loop)
            let w: (Double, Double, Double, Double) -> Double = { SupportMotion.wave($0, amp: $1, period: $2, phase: $3) }
            ZStack {
                layer("support_heart_small_2", x: w(t, -3, 6, 4), y: w(t, -6, 3, 2.1))
                layer("support_heart_small_1", x: w(t, 3, 6, 1), y: w(t, -5, 2, 0.3))
                layer("support_drawing", y: w(t, -8, 6, 0), rotation: w(t, 2.4, 6, 1.5) - 1.2,
                      pivot: UnitPoint(x: 80.5 / 160, y: 65 / 140))
                layer("support_heart", y: w(t, -6, 3, 0.8), rotation: w(t, 10, 6, 2.5) - 5,
                      pivot: UnitPoint(x: 115 / 160, y: 102 / 140))
            }
        }
        .frame(width: 160, height: 140)
        .accessibilityHidden(true)
    }

    /// Each layer is drawn on the full 160×140 canvas, so they stack in place.
    private func layer(_ name: String, x: Double = 0, y: Double, rotation: Double = 0, pivot: UnitPoint = .center) -> some View {
        Image(name)
            .resizable()
            .frame(width: 160, height: 140)
            .rotationEffect(.degrees(rotation), anchor: pivot)
            .offset(x: x, y: y)
    }
}

/// The Support sheet's sky: strongest blue at the top, fading evenly to
/// white by about two thirds down, with softly glowing white stars near the
/// top that each twinkle at their own moment.
struct SupportSky: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let dark = scheme == .dark
        LinearGradient(
            stops: dark
                ? [
                    .init(color: Color(argb: 0xFF3FA2F0), location: 0),
                    .init(color: Color(argb: 0xFF2A7FDB), location: 0.2),
                    .init(color: Color(argb: 0xFF1D5DB0), location: 0.38),
                    .init(color: Color(argb: 0xFF173B6E), location: 0.52),
                    .init(color: Palette.darkSurface, location: 0.66),
                ]
                : [
                    .init(color: Color(argb: 0xFF6FC6FF), location: 0),
                    .init(color: Color(argb: 0xFF86D2FF), location: 0.16),
                    .init(color: Color(argb: 0xFFA6DEFF), location: 0.32),
                    .init(color: Color(argb: 0xFFCDEDFF), location: 0.46),
                    .init(color: Color(argb: 0xFFEEF8FF), location: 0.58),
                    .init(color: .white, location: 0.68),
                ],
            startPoint: .top, endPoint: .bottom
        )
        .overlay(alignment: .top) {
            TimelineView(.animation(paused: reduceMotion)) { timeline in
                let t = reduceMotion ? -1 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: SupportMotion.loop)
                Canvas { context, size in
                    for s in SupportSky.stars + SupportSky.dots {
                        let lit = SupportMotion.twinkle(t, starts: s.twinkles, length: s.isStar ? 1.6 : 1.2)
                        let c = CGPoint(x: s.x * size.width + s.dx, y: s.y)
                        let r = s.r * (1 + lit * (s.isStar ? 0.35 : 0.6))
                        let alpha = s.alpha * ((s.isStar ? 0.8 : 0.55) + lit * (s.isStar ? 0.2 : 0.45))
                        // The glow: a soft white haze around it.
                        let g = r * (s.isStar ? 1.8 : 3.5)
                        context.fill(
                            Path(ellipseIn: CGRect(x: c.x - g, y: c.y - g, width: g * 2, height: g * 2)),
                            with: .radialGradient(Gradient(colors: [.white.opacity(alpha * 0.55), .white.opacity(0)]), center: c, startRadius: 0, endRadius: g)
                        )
                        let shape = s.isStar ? SupportSky.star(c, r) : Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
                        context.fill(shape, with: .color(.white.opacity(alpha)))
                    }
                }
            }
            .frame(height: 220)
        }
        .allowsHitTesting(false)
    }

    /// x is a fraction of the width plus `dx` points; y and r are points.
    /// `twinkles` are the moments (s) in each loop it brightens.
    struct Spot {
        var x: CGFloat; var dx: CGFloat = 0; var y: CGFloat; var r: CGFloat; var alpha: Double
        var isStar = true; var twinkles: [Double]
    }

    static let stars = [
        Spot(x: 0.12, y: 44, r: 6, alpha: 0.9, twinkles: [0.27, 3.1]),
        Spot(x: 0.24, y: 100, r: 4, alpha: 0.7, twinkles: [0.79, 3.47]),
        Spot(x: 0.84, y: 30, r: 5, alpha: 0.8, twinkles: [1.59]),
        Spot(x: 0.91, y: 82, r: 3.5, alpha: 0.6, twinkles: [0.51, 3.91]),
        Spot(x: 0.8, y: 158, r: 4.5, alpha: 0.75, twinkles: [2.65]),
        Spot(x: 0.09, y: 160, r: 3.5, alpha: 0.6, twinkles: [1.44]),
        Spot(x: 0.32, y: 24, r: 2.5, alpha: 0.5, twinkles: [0.42, 3.5]),
        // Beside the drawing (it sits centered, 36 pt down).
        Spot(x: 0.5, dx: 60, y: 93, r: 7, alpha: 0.9, twinkles: [1.1]),
        Spot(x: 0.5, dx: -58, y: 133, r: 5, alpha: 0.8, twinkles: [3.8]),
    ]
    static let dots = [
        Spot(x: 0.18, y: 72, r: 1.5, alpha: 0.6, isStar: false, twinkles: [3.26]),
        Spot(x: 0.7, y: 58, r: 1.2, alpha: 0.5, isStar: false, twinkles: [0.25]),
        Spot(x: 0.94, y: 124, r: 1.5, alpha: 0.5, isStar: false, twinkles: [2.6]),
        Spot(x: 0.05, y: 112, r: 1.2, alpha: 0.5, isStar: false, twinkles: [1.89]),
        Spot(x: 0.62, y: 18, r: 1, alpha: 0.5, isStar: false, twinkles: [4.26]),
        Spot(x: 0.42, y: 42, r: 1, alpha: 0.4, isStar: false, twinkles: [1.74]),
        Spot(x: 0.87, y: 196, r: 1.2, alpha: 0.5, isStar: false, twinkles: [3.05]),
        Spot(x: 0.16, y: 204, r: 1.2, alpha: 0.4, isStar: false, twinkles: [2.19]),
    ]

    /// A four-point sparkle with gently pinched sides.
    static func star(_ c: CGPoint, _ r: CGFloat) -> Path {
        var p = Path()
        let k = r * 0.18
        p.move(to: CGPoint(x: c.x, y: c.y - r))
        p.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: CGPoint(x: c.x + k, y: c.y - k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: CGPoint(x: c.x + k, y: c.y + k))
        p.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: CGPoint(x: c.x - k, y: c.y + k))
        p.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: CGPoint(x: c.x - k, y: c.y - k))
        p.closeSubpath()
        return p
    }
}
