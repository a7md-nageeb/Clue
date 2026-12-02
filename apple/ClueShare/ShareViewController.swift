import UIKit
import UniformTypeIdentifiers

/// Takes shared text or a link, leaves it in the App Group and opens Clue,
/// which shows the new-note screen filled in with it. If Clue can't be
/// opened from here, it picks the text up the next time it comes forward.
final class ShareViewController: UIViewController {
    static let appGroup = "group.com.forgottenthings.forgottenThings"
    static let pendingShareKey = "clue.pendingShare"

    override func viewDidLoad() {
        super.viewDidLoad()
        Task { await handle() }
    }

    private func handle() async {
        guard let text = await sharedText(), !text.isEmpty else { return finish() }
        let defaults = UserDefaults(suiteName: Self.appGroup)
        defaults?.set(text, forKey: Self.pendingShareKey)
        openClue()
        finish()
    }

    private func sharedText() async -> String? {
        let attachments = (extensionContext?.inputItems as? [NSExtensionItem])?
            .flatMap { $0.attachments ?? [] } ?? []
        // Prefer a link: Safari shares both the page URL and its title.
        for type in [UTType.url, UTType.plainText, UTType.text] {
            guard let attachment = attachments.first(where: { $0.hasItemConformingToTypeIdentifier(type.identifier) }),
                  let item = try? await attachment.loadItem(forTypeIdentifier: type.identifier)
            else { continue }
            if let url = item as? URL { return url.absoluteString }
            if let text = item as? String { return text.trimmingCharacters(in: .whitespacesAndNewlines) }
            if let data = item as? Data, let text = String(data: data, encoding: .utf8) { return text }
        }
        return nil
    }

    /// Extensions can't call `UIApplication.open`, so find the app in the
    /// responder chain and send it `openURL:options:completionHandler:`.
    private func openClue() {
        guard let url = URL(string: "forgotten-things://share") else { return }
        let selector = NSSelectorFromString("openURL:options:completionHandler:")
        var responder: UIResponder? = self
        while let current = responder {
            if current.isKind(of: NSClassFromString("UIApplication")!), current.responds(to: selector),
               let method = class_getInstanceMethod(type(of: current), selector) {
                typealias Open = @convention(c) (AnyObject, Selector, URL, [String: Any], ((Bool) -> Void)?) -> Void
                let open = unsafeBitCast(method_getImplementation(method), to: Open.self)
                open(current, selector, url, [:], nil)
                return
            }
            responder = current.next
        }
    }

    private func finish() {
        extensionContext?.completeRequest(returningItems: [], completionHandler: nil)
    }
}
