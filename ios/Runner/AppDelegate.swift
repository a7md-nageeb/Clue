import Flutter
import UIKit
import WidgetKit
import UniformTypeIdentifiers

final class WidgetChannel: NSObject, UIDocumentPickerDelegate {
  static let shared = WidgetChannel()
  var channel: FlutterMethodChannel? {
    didSet { deliverCopyPreview() }
  }
  private var pendingCreate = false
  private var pendingCopyId: String?
  private var pendingCopyPreview: String?
  private var pendingCopyAt: Date?
  var backupChannel: FlutterMethodChannel?
  private var backupResult: FlutterResult?

  func openBackup(_ result: @escaping FlutterResult) {
    guard backupResult == nil,
          let scene = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene }).first(where: { $0.activationState == .foregroundActive }),
          var controller = scene.windows.first(where: { $0.isKeyWindow })?.rootViewController
    else {
      result(FlutterError(code: "unavailable", message: "File picker is unavailable", details: nil))
      return
    }
    while let presented = controller.presentedViewController { controller = presented }
    backupResult = result
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.json, .plainText], asCopy: true)
    picker.delegate = self
    controller.present(picker, animated: true)
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    backupResult?(nil)
    backupResult = nil
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    guard let result = backupResult else { return }
    backupResult = nil
    guard let url = urls.first else { result(nil); return }
    let accessed = url.startAccessingSecurityScopedResource()
    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
    do {
      result(try String(contentsOf: url, encoding: .utf8))
    } catch {
      result(FlutterError(code: "file_error", message: "Could not read the backup", details: nil))
    }
  }

  func handle(url: URL) {
    switch url.host {
    case "create":
      openCreate()
    case "copy":
      prepareCopy(url)
    default:
      break
    }
  }

  func openCreate() {
    if let channel {
      channel.invokeMethod("openCreate", arguments: nil)
    } else {
      pendingCreate = true
    }
  }

  func flushPendingCreate() {
    guard pendingCreate else { return }
    pendingCreate = false
    channel?.invokeMethod("openCreate", arguments: nil)
  }

  func prepareCopy(_ url: URL) {
    guard
      !WidgetDataStore.notesArePrivate,
      let id = URLComponents(url: url, resolvingAgainstBaseURL: false)?
        .queryItems?
        .first(where: { $0.name == "id" })?
        .value,
      !id.isEmpty
    else { return }
    pendingCopyId = id
  }

  func flushPendingCopy(retry: Bool = true) {
    guard UIApplication.shared.applicationState == .active else {
      scheduleCopyRetry(retry)
      return
    }
    guard let id = pendingCopyId else {
      scheduleCopyRetry(retry)
      return
    }
    pendingCopyId = nil
    let text = WidgetDataStore.copyText(for: id)
    guard !text.isEmpty else { return }
    UIPasteboard.general.string = text
    pendingCopyPreview = text.count > 40 ? "\(text.prefix(40))..." : text
    pendingCopyAt = Date()
    deliverCopyPreview()
  }

  private func scheduleCopyRetry(_ retry: Bool) {
    guard retry else { return }
    for delay in [0.35, 1.0] {
      DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
        self?.flushPendingCopy(retry: false)
      }
    }
  }

  func consumePendingCopy() -> String? {
    guard
      !WidgetDataStore.notesArePrivate,
      let pendingCopyPreview,
      let pendingCopyAt,
      Date().timeIntervalSince(pendingCopyAt) < 8
    else {
      self.pendingCopyPreview = nil
      pendingCopyAt = nil
      return nil
    }
    self.pendingCopyPreview = nil
    self.pendingCopyAt = nil
    return pendingCopyPreview
  }

  private func deliverCopyPreview() {
    guard !WidgetDataStore.notesArePrivate, let channel, let pendingCopyPreview else { return }
    channel.invokeMethod("copied", arguments: pendingCopyPreview)
  }

  func setPrivacy(_ enabled: Bool) {
    WidgetDataStore.setPrivacy(enabled)
    if enabled {
      discardPendingCopy()
    }
    if #available(iOS 14.0, *) {
      WidgetCenter.shared.reloadAllTimelines()
    }
  }

  func discardPendingCopy() {
    pendingCopyId = nil
    pendingCopyPreview = nil
    pendingCopyAt = nil
  }
}

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    WidgetDataStore.clearLegacyPendingCopy()
    WidgetChannel.shared.setPrivacy(
      UserDefaults.standard.bool(forKey: "flutter.biometrics_enabled")
    )
    if let url = launchOptions?[.url] as? URL {
      WidgetChannel.shared.handle(url: url)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  override func applicationDidBecomeActive(_ application: UIApplication) {
    super.applicationDidBecomeActive(application)
    WidgetChannel.shared.flushPendingCopy()
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let backup = FlutterMethodChannel(name: "clue/backup", binaryMessenger: engineBridge.applicationRegistrar.messenger())
    WidgetChannel.shared.backupChannel = backup
    backup.setMethodCallHandler { call, result in
      if call.method == "openBackup" {
        WidgetChannel.shared.openBackup(result)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

    let channel = FlutterMethodChannel(
      name: "com.forgottenthings.forgotten_things/widget",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    WidgetChannel.shared.channel = channel
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "setWidgetPrivacy":
        guard let enabled = call.arguments as? Bool else {
          result(FlutterError(code: "INVALID_ARGS", message: "Expected App Lock state", details: nil))
          return
        }
        WidgetChannel.shared.setPrivacy(enabled)
        result(nil)
      case "getWidgetDataDirectory":
        guard let container = FileManager.default.containerURL(
          forSecurityApplicationGroupIdentifier: "group.com.forgottenthings.forgottenThings"
        ) else {
          result(
            FlutterError(
              code: "no_app_group",
              message: "App group container is unavailable",
              details: nil
            )
          )
          return
        }
        let directory = container.appendingPathComponent("widget_data", isDirectory: true)
        do {
          try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
          result(directory.path)
        } catch {
          result(
            FlutterError(
              code: "io_error",
              message: error.localizedDescription,
              details: nil
            )
          )
        }
      case "updateWidget":
        if call.arguments as? Bool == true {
          WidgetChannel.shared.discardPendingCopy()
        }
        if #available(iOS 14.0, *) {
          WidgetCenter.shared.reloadAllTimelines()
        }
        result(nil)
      case "consumePendingCopy":
        result(WidgetChannel.shared.consumePendingCopy())
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    WidgetChannel.shared.flushPendingCreate()
    WidgetChannel.shared.flushPendingCopy()
  }
}
