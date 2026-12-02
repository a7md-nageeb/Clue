import ClueSupabase
import SwiftUI

@main
struct ClueApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    init() { Nunito.register() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .overlay { MoreMenuOverlay() }
                .overlay { DeleteSheetOverlay() }
                .overlay { ToastOverlay(fromBottom: model.toastFromBottom) }
                .environment(model)
                .environment(model.toasts)
                .preferredColorScheme(model.themeMode == 1 ? .light : model.themeMode == 2 ? .dark : nil)
                .task { await model.launch() }
                .onOpenURL { url in
                    #if canImport(UIKit)
                    if ClueAuth.handleGoogleURL(url) { return }
                    #endif
                    model.handle(url: url)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { model.didBecomeActive() }
                }
                #if os(macOS)
                .frame(minWidth: 380, minHeight: 400)
                #endif
        }
        #if os(macOS)
        // MainFlutterWindow: 380 × 680, never narrower than 380 × 400.
        .defaultSize(width: 380, height: 680)
        .windowResizability(.contentMinSize)
        #endif
    }
}
