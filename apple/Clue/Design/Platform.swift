// The few things iOS and macOS do differently, so the screens stay shared.
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

extension EnvironmentValues {
    /// Closes the current page in the Mac's own page stack (HomeView). Nil on
    /// iOS, where the NavigationStack's dismiss does it.
    @Entry var popPage: (() -> Void)? = nil
}

extension DismissAction {
    /// Leaves the page: the Mac page stack when there is one, else the system dismiss.
    func page(_ popPage: (() -> Void)?) {
        if let popPage { popPage() } else { self() }
    }
}

enum Clipboard {
    static func copy(_ text: String) {
        #if canImport(UIKit)
        UIPasteboard.general.string = text
        #else
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        #endif
    }
}

enum PlatformAssets {
    /// Whether the asset catalogs have an image called `name`.
    static func hasImage(_ name: String) -> Bool {
        #if canImport(UIKit)
        UIImage(named: name) != nil
        #else
        NSImage(named: name) != nil
        #endif
    }
}

extension Nunito {
    /// The font's natural line height, as `UIFont.lineHeight`.
    static func lineHeight(_ name: String, size: CGFloat) -> CGFloat {
        #if canImport(UIKit)
        UIFont(name: name, size: size)?.lineHeight ?? size * 1.364
        #else
        NSFont(name: name, size: size).map { $0.ascender - $0.descender + $0.leading } ?? size * 1.364
        #endif
    }
}

enum TextCapitalization { case never, sentences }

extension View {
    /// Hides the navigation bar on home, which draws its own header. Pushed
    /// pages show the system bar on iOS, with its back button and swipe.
    @ViewBuilder func hiddenNavigationBar() -> some View {
        #if os(iOS)
        toolbar(.hidden, for: .navigationBar)
        #else
        // The window's title bar is already hidden (ClueApp); hiding the
        // window toolbar too would remove the close and minimise buttons.
        // The screens have their own back arrow, so drop the toolbar's one.
        navigationBarBackButtonHidden(true)
        #endif
    }

    @ViewBuilder func capitalization(_ kind: TextCapitalization) -> some View {
        #if os(iOS)
        textInputAutocapitalization(kind == .never ? .never : .sentences)
        #else
        self
        #endif
    }

    @ViewBuilder func emailKeyboard() -> some View {
        #if os(iOS)
        keyboardType(.emailAddress)
        #else
        self
        #endif
    }

    @ViewBuilder func inlineNavigationTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }
}

/// The system share sheet for `item`.
func presentShareSheet(_ item: Any) {
    #if canImport(UIKit)
    guard let scene = UIApplication.shared.connectedScenes.first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene,
          var top = scene.keyWindow?.rootViewController
    else { return }
    while let presented = top.presentedViewController { top = presented }
    let sheet = UIActivityViewController(activityItems: [item], applicationActivities: nil)
    sheet.popoverPresentationController?.sourceView = top.view
    top.present(sheet, animated: true)
    #else
    guard let view = NSApp.keyWindow?.contentView else { return }
    let anchor = NSRect(x: view.bounds.midX, y: view.bounds.midY, width: 1, height: 1)
    NSSharingServicePicker(items: [item]).show(relativeTo: anchor, of: view, preferredEdge: .minY)
    #endif
}

#if canImport(UIKit)
/// A pan that only starts when the finger moves more sideways than up or
/// down. A vertical drag fails it straight away, so the scroll view gets the
/// touch, the way UIKit lists handle swipe actions. A SwiftUI DragGesture
/// would claim any movement and stop light scrolls.
struct HorizontalPan: UIGestureRecognizerRepresentable {
    /// The horizontal translation since the pan started.
    var onChanged: (CGFloat) -> Void
    /// The final translation and horizontal velocity, in points per second.
    var onEnded: (CGFloat, CGFloat) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        return pan
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        let translation = recognizer.translation(in: recognizer.view).x
        switch recognizer.state {
        case .began, .changed: onChanged(translation)
        case .ended, .cancelled, .failed: onEnded(translation, recognizer.velocity(in: recognizer.view).x)
        default: break
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            guard let pan = recognizer as? UIPanGestureRecognizer else { return true }
            let velocity = pan.velocity(in: pan.view)
            return abs(velocity.x) > abs(velocity.y)
        }
    }
}

/// A downward swipe. It only starts when the finger moves mostly down, so a
/// sideways swipe still scrolls the scroll view it sits in.
struct DownSwipe: UIGestureRecognizerRepresentable {
    var isEnabled: () -> Bool
    var onSwipe: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator(isEnabled: isEnabled) }

    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer {
        let pan = UIPanGestureRecognizer()
        pan.delegate = context.coordinator
        return pan
    }

    func updateUIGestureRecognizer(_ recognizer: UIPanGestureRecognizer, context: Context) {
        context.coordinator.isEnabled = isEnabled
    }

    func handleUIGestureRecognizerAction(_ recognizer: UIPanGestureRecognizer, context: Context) {
        guard recognizer.state == .changed, !context.coordinator.fired else { return }
        let t = recognizer.translation(in: recognizer.view)
        if t.y > 24, abs(t.x) < t.y {
            context.coordinator.fired = true
            onSwipe()
        }
        if recognizer.state == .ended || recognizer.state == .cancelled { context.coordinator.fired = false }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var isEnabled: () -> Bool
        var fired = false
        init(isEnabled: @escaping () -> Bool) { self.isEnabled = isEnabled }

        func gestureRecognizerShouldBegin(_ recognizer: UIGestureRecognizer) -> Bool {
            fired = false
            guard isEnabled(), let pan = recognizer as? UIPanGestureRecognizer else { return false }
            let v = pan.velocity(in: pan.view)
            return v.y > 0 && v.y > abs(v.x)
        }
    }
}

/// Hold, then drag, as UIKit's long press. It fails as soon as the finger
/// moves before the hold is up, so the scroll view around it scrolls instead;
/// SwiftUI's own long press and drag inside a ScrollView keep it from
/// scrolling at all. Reports how far the finger has moved sideways on screen.
struct HoldDrag: UIGestureRecognizerRepresentable {
    var hold: TimeInterval
    var onBegan: () -> Void
    var onChanged: (CGFloat) -> Void
    var onEnded: () -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let press = UILongPressGestureRecognizer()
        press.minimumPressDuration = max(0.01, hold)
        press.allowableMovement = 10
        return press
    }

    func updateUIGestureRecognizer(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        recognizer.minimumPressDuration = max(0.01, hold)
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        let x = recognizer.location(in: nil).x
        switch recognizer.state {
        case .began:
            context.coordinator.startX = x
            onBegan()
        case .changed:
            onChanged(x - context.coordinator.startX)
        case .ended, .cancelled, .failed:
            onEnded()
        default:
            break
        }
    }

    final class Coordinator {
        var startX: CGFloat = 0
    }
}
#endif

