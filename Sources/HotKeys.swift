import Carbon

enum Shortcut: String, CaseIterable, Identifiable {
    case controlOptionSpace, optionSpace, controlShiftSpace, controlOptionD, optionShiftD

    var id: String { rawValue }
    var title: String {
        switch self {
        case .controlOptionSpace: return L("⌃⌥ Space")
        case .optionSpace: return L("⌥ Space")
        case .controlShiftSpace: return L("⌃⇧ Space")
        case .controlOptionD: return "⌃⌥ D"
        case .optionShiftD: return "⌥⇧ D"
        }
    }

    var keyCode: Int {
        switch self {
        case .controlOptionD, .optionShiftD: return kVK_ANSI_D
        default: return kVK_Space
        }
    }

    var modifiers: Int {
        switch self {
        case .controlOptionSpace, .controlOptionD: return controlKey | optionKey
        case .optionSpace: return optionKey
        case .controlShiftSpace: return controlKey | shiftKey
        case .optionShiftD: return optionKey | shiftKey
        }
    }
}

/// Register only these keys. No keyboard monitoring or input-monitoring access.
final class HotKeys {
    private static let signature: OSType = 0x4156_4345 // AVCE
    private var handler: EventHandlerRef?
    private var main: EventHotKeyRef?
    private var escape: EventHotKeyRef?
    private var down = Set<UInt32>()
    private(set) var shortcut: Shortcut?
    var isToggleHeld: Bool { down.contains(1) }
    var onToggle: (() -> Void)?
    var onCancel: (() -> Void)?

    init() {
        var types = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, context -> OSStatus in
                guard let event, let context else { return OSStatus(eventNotHandledErr) }
                var key = EventHotKeyID()
                let result = GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                    nil, MemoryLayout<EventHotKeyID>.size, nil, &key
                )
                guard result == noErr, key.signature == HotKeys.signature else {
                    return OSStatus(eventNotHandledErr)
                }
                let keys = Unmanaged<HotKeys>.fromOpaque(context).takeUnretainedValue()
                if GetEventKind(event) == UInt32(kEventHotKeyReleased) {
                    keys.down.remove(key.id)
                } else if keys.down.insert(key.id).inserted {
                    if key.id == 1 { keys.onToggle?() } else { keys.onCancel?() }
                }
                return noErr
            }, types.count, &types, Unmanaged.passUnretained(self).toOpaque(), &handler
        )
    }

    @discardableResult
    func select(_ value: Shortcut) -> Bool {
        if shortcut == value { return true }
        // Keep the old binding alive until we know the new one is free.
        guard let next = register(code: value.keyCode, modifiers: value.modifiers, id: 1) else {
            return false
        }
        if let main { UnregisterEventHotKey(main) }
        main = next
        shortcut = value
        down.remove(1)
        return true
    }

    func listenForEscape(_ enabled: Bool) {
        if enabled, escape == nil {
            escape = register(code: kVK_Escape, modifiers: 0, id: 2)
        } else if !enabled, let escape {
            UnregisterEventHotKey(escape)
            self.escape = nil
            down.remove(2)
        }
    }

    private func register(code: Int, modifiers: Int, id: UInt32) -> EventHotKeyRef? {
        guard handler != nil else { return nil }
        var ref: EventHotKeyRef?
        let error = RegisterEventHotKey(
            UInt32(code), UInt32(modifiers), EventHotKeyID(signature: Self.signature, id: id),
            GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &ref
        )
        return error == noErr ? ref : nil
    }

    deinit {
        if let main { UnregisterEventHotKey(main) }
        if let escape { UnregisterEventHotKey(escape) }
        if let handler { RemoveEventHandler(handler) }
    }
}
