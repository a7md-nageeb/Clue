// A new note grows out of the + button that opened it. iPhone uses the
// system zoom transition; the Mac's own page stack uses `.expand`, a page
// clipped to a rounded rect that grows from the button with a smooth ease-out.
import SwiftUI
#if os(iOS)
import UIKit
#endif

enum ExpandTransition {
    /// Ease-out (quint): fast at first, settling gently.
    static let animation = Animation.timingCurve(0.22, 1, 0.36, 1, duration: 0.45)
    // iPhone's zoom runs at the system's own pace. Slowing it by changing the
    // window layer's clock made the screen flash black mid-transition.
}

extension AnyTransition {
    /// Grows from `origin` (in the page stack's space) to a page of `size`,
    /// and shrinks back into it on the way out.
    static func expand(from origin: CGRect, in size: CGSize) -> AnyTransition {
        .modifier(
            active: ExpandModifier(progress: 0, origin: origin, size: size),
            identity: ExpandModifier(progress: 1, origin: origin, size: size)
        )
    }
}

private struct ExpandModifier: ViewModifier, Animatable {
    var progress: CGFloat
    var origin: CGRect
    var size: CGSize

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func body(content: Content) -> some View {
        let full = CGRect(origin: .zero, size: size)
        let rect = CGRect(
            x: origin.minX + (full.minX - origin.minX) * progress,
            y: origin.minY + (full.minY - origin.minY) * progress,
            width: origin.width + (full.width - origin.width) * progress,
            height: origin.height + (full.height - origin.height) * progress
        )
        let radius = min(origin.width, origin.height) / 2 * (1 - progress)
        // The button's own color fades over the first half, so the button seems to grow.
        let cover = max(0, 1 - progress / 0.5)
        content
            .overlay { Palette.ocean300.opacity(cover).allowsHitTesting(false) }
            .clipShape(PlacedRoundedRect(rect: rect, radius: radius))
    }
}

/// A rounded rect at a fixed place, not stretched to the view's bounds.
nonisolated private struct PlacedRoundedRect: Shape {
    var rect: CGRect
    var radius: CGFloat

    func path(in _: CGRect) -> Path {
        Path(roundedRect: rect, cornerRadius: radius, style: .continuous)
    }
}

extension View {
    /// Marks a + button that a new note grows out of: the zoom's source on
    /// iPhone, and its frame in the page stack for the Mac's `.expand`.
    func createSource(
        _ id: String, in namespace: Namespace.ID, frames: Binding<[String: CGRect]>, space: String
    ) -> some View {
        #if os(iOS)
        matchedTransitionSource(id: id, in: namespace) { $0.clipShape(RoundedRectangle(cornerRadius: 200, style: .continuous)) }
        #else
        onGeometryChange(for: CGRect.self) { $0.frame(in: .named(space)) } action: { frames.wrappedValue[id] = $0 }
        #endif
    }
}

#if os(iOS)
extension View {
    /// The zoom opens the page, but going back slides it out like any other
    /// page rather than shrinking it into the button: once the page is in,
    /// its controller drops the zoom, so the pop uses the standard slide.
    func zoomOpenOnly() -> some View {
        background(ZoomOpenOnly().allowsHitTesting(false))
    }
}

private struct ZoomOpenOnly: UIViewControllerRepresentable {
    func makeUIViewController(context _: Context) -> Controller { Controller() }
    func updateUIViewController(_ controller: Controller, context _: Context) {
        // SwiftUI may set the zoom again when the page updates.
        if controller.opened { controller.dropZoom() }
    }

    final class Controller: UIViewController {
        var opened = false

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            opened = true
            dropZoom()
        }

        /// The page in the navigation stack: the ancestor whose parent is the stack.
        func dropZoom() {
            var page: UIViewController? = self
            while let current = page, !(current.parent is UINavigationController) { page = current.parent }
            page?.preferredTransition = nil
        }
    }
}
#endif
