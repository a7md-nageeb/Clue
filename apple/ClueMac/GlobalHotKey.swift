// A system-wide keyboard shortcut through Carbon's RegisterEventHotKey,
// which needs no permission (unlike watching all key presses).
import AppKit
import Carbon.HIToolbox

final class GlobalHotKey {
    /// ⌃⌥C: "C" for Clue. Unused by macOS and common apps.
    static let quickPaste = GlobalHotKey(keyCode: UInt32(kVK_ANSI_C), modifiers: UInt32(controlKey | optionKey))
    static let quickPasteLabel = "⌃⌥C"

    private let keyCode: UInt32
    private let modifiers: UInt32
    private var ref: EventHotKeyRef?
    private var action: (() -> Void)?

    private static var handlerInstalled = false
    private static var byId: [UInt32: GlobalHotKey] = [:]
    private static var nextId: UInt32 = 1

    private init(keyCode: UInt32, modifiers: UInt32) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    /// Starts listening; calling again replaces the action.
    func register(_ action: @escaping () -> Void) {
        self.action = action
        guard ref == nil else { return }
        Self.installHandler()
        let id = Self.nextId
        Self.nextId += 1
        let hotKeyId = EventHotKeyID(signature: OSType(0x434C5545) /* "CLUE" */, id: id)
        if RegisterEventHotKey(keyCode, modifiers, hotKeyId, GetApplicationEventTarget(), 0, &ref) == noErr {
            Self.byId[id] = self
        }
    }

    func unregister() {
        if let ref { UnregisterEventHotKey(ref) }
        ref = nil
        Self.byId = Self.byId.filter { $0.value !== self }
    }

    private static func installHandler() {
        guard !handlerInstalled else { return }
        handlerInstalled = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var hotKeyId = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &hotKeyId)
            let id = hotKeyId.id
            MainActor.assumeIsolated { GlobalHotKey.byId[id]?.action?() }
            return noErr
        }, 1, &spec, nil, nil)
    }
}
