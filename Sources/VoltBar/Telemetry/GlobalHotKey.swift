import Carbon
import Foundation

/// Global hotkey via Carbon RegisterEventHotKey — requires zero Accessibility permissions.
final class GlobalHotKey {
    private var hotKeyRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?
    private var activeOption: GlobalHotkeyOption = .off
    private let callback: () -> Void
    private static weak var activeInstance: GlobalHotKey?

    init(callback: @escaping () -> Void) {
        self.callback = callback
        Self.activeInstance = self
    }

    deinit {
        unregister()
    }

    func setEnabled(_ enabled: Bool) {
        setOption(enabled ? .optionCmdV : .off)
    }

    func setOption(_ option: GlobalHotkeyOption) {
        guard option != activeOption else { return }
        unregister()
        activeOption = option
        guard option != .off else { return }
        register(option: option)
    }

    private func register(option: GlobalHotkeyOption) {
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let handler: EventHandlerUPP = { _, _, _ -> OSStatus in
            DispatchQueue.main.async {
                GlobalHotKey.activeInstance?.callback()
            }
            return noErr
        }
        InstallEventHandler(GetApplicationEventTarget(), handler, 1, &eventType, nil, &handlerRef)

        let modifiers: UInt32
        switch option {
        case .off: return
        case .optionCmdV: modifiers = UInt32(optionKey | cmdKey)
        case .controlOptionV: modifiers = UInt32(controlKey | optionKey)
        case .optionShiftV: modifiers = UInt32(optionKey | shiftKey)
        }

        let hotKeyID = EventHotKeyID(signature: 0x56424152, id: 1) // 'VBAR'
        RegisterEventHotKey(UInt32(kVK_ANSI_V), modifiers, hotKeyID, GetApplicationEventTarget(), 0, &hotKeyRef)
    }

    private func unregister() {
        if let ref = hotKeyRef {
            UnregisterEventHotKey(ref)
            hotKeyRef = nil
        }
        if let h = handlerRef {
            RemoveEventHandler(h)
            handlerRef = nil
        }
        activeOption = .off
    }
}
