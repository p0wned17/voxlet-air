import SwiftUI

/// Keep the editor in the original app focused while the user is speaking.
final class DictationPanel: NSPanel {
    private var acceptsEditing = false
    override var canBecomeKey: Bool { acceptsEditing }
    override var canBecomeMain: Bool { false }
    private var centerPoint = NSPoint.zero

    init(view: CapsuleView) {
        super.init(
            contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered, defer: false
        )
        title = L("Voxlet Air dictation")
        let host = NSHostingView(rootView: view)
        host.sizingOptions = []
        contentView = host
        backgroundColor = .clear
        isOpaque = false
        hasShadow = true
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        animationBehavior = .none
    }

    func show(_ state: CapsuleState) {
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        acceptsEditing = state.phase == .review
        if !isVisible {
            let pointer = NSEvent.mouseLocation
            let screen = NSScreen.screens.first { $0.frame.contains(pointer) } ?? NSScreen.main
            guard let area = screen?.visibleFrame else { return }
            centerPoint = NSPoint(x: area.midX, y: area.midY)
        }
        let rect = NSRect(
            x: round(centerPoint.x - 258), y: round(centerPoint.y - state.height / 2),
            width: 516, height: state.height
        )
        setFrame(rect, display: true)
        if !isVisible {
            alphaValue = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 1 : 0
            orderFrontRegardless()
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.13
                animator().alphaValue = 1
            }
        }
        invalidateShadow()
    }

    // An accessory app has no Edit menu to route the standard shortcuts.
    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if acceptsEditing, event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command,
            let editor = firstResponder as? NSTextView
        {
            switch event.keyCode {
            case 0: editor.selectAll(nil)
            case 8: editor.copy(nil)
            case 9: editor.pasteAsPlainText(nil)
            case 7: editor.cut(nil)
            case 6: editor.undoManager?.undo()
            default: return super.performKeyEquivalent(with: event)
            }
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    private var window: NSWindow?

    func present(_ preferences: Preferences) {
        preferences.refresh()
        if window == nil {
            let content = SettingsView(preferences: preferences) { [weak self] in
                self?.window?.close()
            }
            let host = NSHostingView(rootView: content)
            let window = NSWindow(
                contentRect: NSRect(origin: .zero, size: host.fittingSize),
                styleMask: [.titled, .closable, .fullSizeContentView],
                backing: .buffered, defer: false
            )
            window.isReleasedWhenClosed = false
            window.title = "Voxlet Air"
            window.titlebarAppearsTransparent = true
            window.titleVisibility = .hidden
            window.isMovableByWindowBackground = true
            window.contentView = host
            window.delegate = self
            window.center()
            self.window = window
        }
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        window = nil
        if NSApp.isActive { NSApp.hide(nil) }
    }
}
