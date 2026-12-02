// The few things iOS and macOS do differently, so the screens stay shared.
import SwiftUI
#if canImport(UIKit)
import UIKit
#else
import AppKit
#endif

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
    /// Hides the navigation bar; the screens draw their own headers.
    @ViewBuilder func hiddenNavigationBar() -> some View {
        #if os(iOS)
        toolbar(.hidden, for: .navigationBar)
        #else
        toolbar(.hidden, for: .windowToolbar)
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
