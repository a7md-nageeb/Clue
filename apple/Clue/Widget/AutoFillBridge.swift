// Tells the AutoFill extension whose notes it may offer, through the App
// Group. The extension reads the database itself; see ClueAutoFill/.
import Foundation

enum AutoFillBridge {
    /// The signed-in user's id, "guest" in guest mode, or absent when signed out.
    static let ownerKey = "autofill.owner"
    /// True when app lock is on: the extension asks for Face ID first.
    static let lockedKey = "autofill.locked"
    static let guestOwner = "guest"

    static func publish(userId: String?, guestMode: Bool, locked: Bool) {
        let defaults = WidgetBridge.defaults
        if let userId {
            defaults.set(userId, forKey: ownerKey)
        } else if guestMode {
            defaults.set(guestOwner, forKey: ownerKey)
        } else {
            defaults.removeObject(forKey: ownerKey)
        }
        defaults.set(locked, forKey: lockedKey)
    }
}
