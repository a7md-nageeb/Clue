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
                    if !ClueAuth.handleGoogleURL(url) { model.handle(url: url) }
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { model.didBecomeActive() }
                }
        }
    }
}
