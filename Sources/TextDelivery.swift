import AppKit
import ApplicationServices
import Carbon

/// Never query the contents of the field. Only retain references to the original
/// window and focused control for as long as this dictation is on screen.
@MainActor
struct TextTarget {
    private let app: NSRunningApplication
    private let initial: Focus?

    var name: String { app.localizedName ?? L("Application") }
    var icon: NSImage? { app.icon }
    var isSecure: Bool { initial?.isSecure == true }

    init?() {
        guard let app = NSWorkspace.shared.frontmostApplication,
            app.processIdentifier != ProcessInfo.processInfo.processIdentifier
        else { return nil }
        self.app = app
        initial = AXIsProcessTrusted() ? Focus(app.processIdentifier) : nil
    }

    private struct Focus {
        let window: AXUIElement?
        let field: AXUIElement?
        let isSecure: Bool

        init(_ pid: pid_t) {
            let application = AXUIElementCreateApplication(pid)
            AXUIElementSetMessagingTimeout(application, 0.18)
            window = Self.element(application, kAXFocusedWindowAttribute)
            field = Self.element(application, kAXFocusedUIElementAttribute)
            if let field {
                AXUIElementSetMessagingTimeout(field, 0.18)
                isSecure = Self.value(field, kAXSubroleAttribute) as? String == kAXSecureTextFieldSubrole
            } else {
                isSecure = false
            }
        }

        private static func value(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
            var result: CFTypeRef?
            guard AXUIElementCopyAttributeValue(element, name as CFString, &result) == .success else {
                return nil
            }
            return result
        }

        private static func element(_ parent: AXUIElement, _ name: String) -> AXUIElement? {
            guard let raw = value(parent, name), CFGetTypeID(raw) == AXUIElementGetTypeID() else {
                return nil
            }
            return (raw as! AXUIElement)
        }

        func matches(_ current: Focus) -> Bool {
            if let window, current.window != window { return false }
            if let field, current.field != field { return false }
            return true
        }
    }

    enum Delivery {
        case inserted
        case pasteRequested
        case review(String)
    }

    private var isFrontmost: Bool {
        !app.isTerminated && NSWorkspace.shared.frontmostApplication == app
    }

    static func canInsert(shortcutHeld: Bool, flags: CGEventFlags) -> Bool {
        let modifiers: CGEventFlags = [.maskCommand, .maskAlternate, .maskShift, .maskControl]
        return !shortcutHeld && flags.intersection(modifiers).isEmpty
    }

    // Chrome can accept AXSelectedText without going through the page's paste
    // handler. Use the same editing path as a manual paste in all Chrome channels.
    static func prefersPaste(bundleID: String?) -> Bool {
        guard let bundleID else { return false }
        return bundleID == "com.google.Chrome" || bundleID.hasPrefix("com.google.Chrome.")
            || bundleID == "org.chromium.Chromium"
    }

    func insert(_ text: String) -> Delivery {
        let moved = Delivery.review(L("Focus changed. Copy the text into the intended field."))
        guard isFrontmost else { return moved }
        guard AXIsProcessTrusted() else {
            return .review(L("Allow Accessibility access for Voxlet Air to paste."))
        }
        let current = Focus(app.processIdentifier)
        guard !isSecure, !current.isSecure else {
            return .review(L("Pasting into password fields is disabled."))
        }
        guard initial?.matches(current) != false, isFrontmost else { return moved }

        // Native text views can replace just the selection, without touching the clipboard.
        if !Self.prefersPaste(bundleID: app.bundleIdentifier), let field = current.field {
            let attribute = kAXSelectedTextAttribute as CFString
            var writable = DarwinBoolean(false)
            if AXUIElementIsAttributeSettable(field, attribute, &writable) == .success,
                writable.boolValue
            {
                guard isFrontmost else { return moved }
                let result = AXUIElementSetAttributeValue(field, attribute, text as CFString)
                if result == .success { return .inserted }
                if result == .cannotComplete {
                    // A timed-out write may already have succeeded. Never paste twice.
                    return .review(L("Check the field. The app did not confirm the paste."))
                }
            }
        }

        // Web views and custom editors may only handle a normal paste. Address the
        // original process directly. Never synthesize Return or any send action.
        guard isFrontmost else { return moved }
        guard CGPreflightPostEventAccess(), let events = Self.pasteEvents() else {
            return .review(L("Paste was blocked. Copy the text manually."))
        }
        guard Self.copy(text, localOnly: true) else { return .review(L("The clipboard is unavailable.")) }
        guard isFrontmost else { return moved }
        let pid = app.processIdentifier
        for event in events { event.postToPid(pid) }
        return .pasteRequested
    }

    /// Build the complete chord before posting any of it. The last event
    /// explicitly releases Command, even if the target handles V as a shortcut.
    static func pasteEvents() -> [CGEvent]? {
        guard let source = CGEventSource(stateID: .privateState) else { return nil }
        source.localEventsSuppressionInterval = 0
        let command = CGKeyCode(kVK_Command)
        let v = CGKeyCode(kVK_ANSI_V)
        guard let press = CGEvent(keyboardEventSource: source, virtualKey: command, keyDown: true),
            let down = CGEvent(keyboardEventSource: source, virtualKey: v, keyDown: true),
            let up = CGEvent(keyboardEventSource: source, virtualKey: v, keyDown: false),
            let release = CGEvent(keyboardEventSource: source, virtualKey: command, keyDown: false)
        else { return nil }
        press.type = .flagsChanged
        press.flags = .maskCommand
        down.flags = .maskCommand
        up.flags = .maskCommand
        release.type = .flagsChanged
        release.flags = []
        return [press, down, up, release]
    }

    /// Do not read the user's clipboard. For a simulated paste leave the new
    /// text there so that Cmd+V also works if a custom editor ignores the event.
    static func copy(
        _ text: String, localOnly: Bool = false, to board: NSPasteboard = .general
    ) -> Bool {
        board.prepareForNewContents(with: localOnly ? [.currentHostOnly] : [])
        return board.setString(text, forType: .string)
    }
}
