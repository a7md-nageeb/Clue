import AuthenticationServices
import SwiftUI
import UIKit

/// The AutoFill → Clue sheet: pick a clue and its text is typed into the
/// field the user was editing. iOS 18+ only; the Mac has no text insertion.
final class AutoFillViewController: ASCredentialProviderViewController {
    private let model = AutoFillModel()

    override func prepareInterfaceForUserChoosingTextToInsert() {
        let picker = AutoFillPicker(
            model: model,
            onPick: { [weak self] text in
                self?.extensionContext.completeRequest(withTextToInsert: text)
            },
            onCancel: { [weak self] in
                self?.extensionContext.cancelRequest(withError: ASExtensionError(.userCanceled))
            }
        )
        let host = UIHostingController(rootView: picker)
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
        Task { await model.load() }
    }
}
