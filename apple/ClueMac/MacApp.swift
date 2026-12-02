// Mac-only app behaviour, from macos/Runner: the Dock icon policy, launch
// at login, and keeping Clue running when its window closes.
import AppKit
import ServiceManagement

/// "Menu bar only" hides Clue from the Dock, from AppAppearanceController.swift.
enum AppAppearanceController {
    static let preferencesKey = "clue.menuBarOnly"
    /// The Flutter app's copy of the setting, read once on the first launch.
    static let flutterKey = "flutter.menuBarOnlyPrefsKey"

    /// Opens the SwiftUI window when it has been closed. Set by the window.
    static var openWindow: (() -> Void)?

    static func isMenuBarOnlyEnabled() -> Bool {
        UserDefaults.standard.bool(forKey: preferencesKey)
    }

    /// Carries the Flutter setting over before it is cleared with the other
    /// Flutter preferences.
    static func adoptFlutterSetting() {
        let defaults = UserDefaults.standard
        guard defaults.object(forKey: preferencesKey) == nil,
              let value = defaults.object(forKey: flutterKey) as? Bool
        else { return }
        defaults.set(value, forKey: preferencesKey)
    }

    /// Apply the stored Dock policy before windows exist. Switching to
    /// accessory while the app is already frontmost is what fails at runtime.
    static func applyStoredPolicyBeforeWindows() {
        guard isMenuBarOnlyEnabled() else { return }
        _ = applyActivationPolicy(.accessory)
    }

    static func setMenuBarOnly(_ enabled: Bool, completion: @escaping (Bool) -> Void) {
        let policy: NSApplication.ActivationPolicy = enabled ? .accessory : .regular
        attemptActivationPolicy(policy) { success in
            if success { UserDefaults.standard.set(enabled, forKey: preferencesKey) }
            showMainWindow()
            MenuBarController.shared.recreateStatusItem()
            completion(success)
        }
    }

    /// Always put the window on screen. Login items start hidden; accessory
    /// policy can also autohide. The Dock policy is applied after the window
    /// is visible, then the window is restored.
    static func presentOnLaunch() {
        NSApp.unhide(nil)
        showMainWindow()
        guard isMenuBarOnlyEnabled() else { return }
        DispatchQueue.main.async {
            attemptActivationPolicy(.accessory) { _ in
                showMainWindow()
                MenuBarController.shared.recreateStatusItem()
            }
        }
    }

    static func showMainWindow() {
        NSApp.unhide(nil)
        if let window = NSApp.windows.first(where: { $0.canBecomeMain && ($0.isVisible || $0.isMiniaturized) }) {
            window.deminiaturize(nil)
            window.makeKeyAndOrderFront(nil)
            window.orderFrontRegardless()
        } else {
            openWindow?()
        }
        NSApp.activate()
    }

    private static func attemptActivationPolicy(_ policy: NSApplication.ActivationPolicy,
                                                completion: @escaping (Bool) -> Void) {
        if applyActivationPolicy(policy) { return completion(true) }

        // Accessory policy is rejected while Clue is the active app.
        NSApp.hide(nil)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            if applyActivationPolicy(policy) { return completion(true) }
            NSWorkspace.shared.runningApplications
                .first { $0.bundleIdentifier == "com.apple.finder" }?
                .activate()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                completion(applyActivationPolicy(policy))
            }
        }
    }

    @discardableResult
    private static func applyActivationPolicy(_ policy: NSApplication.ActivationPolicy) -> Bool {
        if NSApp.activationPolicy() == policy { return true }
        _ = NSApp.setActivationPolicy(policy)
        return NSApp.activationPolicy() == policy
    }
}

/// "Start at startup", from MainFlutterWindow.swift.
enum LaunchAtLogin {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// Returns whether the change took.
    static func set(_ enabled: Bool) -> Bool {
        do {
            if enabled, SMAppService.mainApp.status != .enabled {
                try SMAppService.mainApp.register()
            } else if !enabled, SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            return false
        }
        return isEnabled == enabled
    }
}

/// From macos/Runner/AppDelegate.swift.
final class MacAppDelegate: NSObject, NSApplicationDelegate {
    func applicationWillFinishLaunching(_ notification: Notification) {
        AppAppearanceController.adoptFlutterSetting()
        AppAppearanceController.applyStoredPolicyBeforeWindows()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        MenuBarController.shared.setup()
        AppAppearanceController.presentOnLaunch()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { AppAppearanceController.showMainWindow() }
        NSApp.activate()
        return false
    }

    /// Closing the window leaves Clue in the menu bar.
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { false }
}
