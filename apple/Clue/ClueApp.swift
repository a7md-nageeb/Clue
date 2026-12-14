import ClueSupabase
import SwiftUI

@main
struct ClueApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase
    #if os(macOS)
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var appDelegate
    #endif

    init() {
        Nunito.register()
        #if os(iOS)
        // No pull-to-refresh spinner on Home: the logo winds back while
        // pulling and breathes while it loads.
        UIRefreshControl.appearance().tintColor = .clear
        #endif
    }

    var body: some Scene {
        #if os(macOS)
        // One window: 380 × 680, never narrower than
        // 380 × 400. Closing it leaves Clue in the menu bar.
        Window("Clue", id: "main") {
            root
                .frame(minWidth: 380, minHeight: 400)
                .modifier(MainWindowOpener())
        }
        // Content runs under the title bar; the window buttons stay.
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 380, height: 680)
        .windowResizability(.contentMinSize)
        #else
        WindowGroup { root }
        #endif
    }

    private var root: some View {
        RootView()
            .overlay { MoreMenuOverlay() }
            .overlay { DeleteSheetOverlay() }
            .overlay { ToastOverlay(fromBottom: model.toastFromBottom) }
            // Every field draws its own background; the Mac's default style adds a box.
            .textFieldStyle(.plain)
            .environment(model)
            .environment(model.toasts)
            .preferredColorScheme(model.themeMode == 1 ? .light : model.themeMode == 2 ? .dark : nil)
            .task {
                Sounds.preload()
                await model.launch()
            }
            .onOpenURL { url in
                #if canImport(UIKit)
                if ClueAuth.handleGoogleURL(url) { return }
                #endif
                model.handle(url: url)
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active { model.didBecomeActive() }
            }
    }
}

#if os(macOS)
/// Lets the menu bar and Dock reopen the window after it was closed.
private struct MainWindowOpener: ViewModifier {
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.onAppear {
            AppAppearanceController.openWindow = { [openWindow] in openWindow(id: "main") }
        }
    }
}
#endif
