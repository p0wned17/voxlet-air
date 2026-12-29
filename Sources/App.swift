import AppKit

@main
@MainActor
final class VoxletAir: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let dictation = Dictation()
    private lazy var item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    private let menu = NSMenu()

    static func main() {
        let app = NSApplication.shared
        let delegate = VoxletAir()
        app.setActivationPolicy(.accessory)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        dictation.changed = { [weak self] in self?.updateIcon() }
        dictation.prepare()
        updateIcon()
        let center = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] {
            center.addObserver(self, selector: #selector(suspend), name: name, object: nil)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { dictation.showSettings() }
        return true
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        dictation.preferences.refresh()
    }

    private func updateIcon() {
        let active = dictation.isRecording
        let symbol = active ? "record.circle.fill" : "waveform"
        let icon = NSImage(systemSymbolName: symbol, accessibilityDescription: "Voxlet Air")
        item.button?.image = icon
        item.button?.contentTintColor = active ? .systemRed : nil
        item.button?.toolTip = active ? L("Stop dictation") : "Voxlet Air · " + dictation.preferences.shortcutName
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        let preferences = dictation.preferences
        let phase = dictation.state.phase
        let ready = phase == .idle || phase == .notice
        menu.removeAllItems()
        if ready || phase == .listening {
            let title = ready ? L("Start dictation") : L("Finish dictation")
            add(title + "    " + preferences.shortcutName, #selector(toggle))
        }
        if phase.canCancel { add(L("Cancel dictation    Esc"), #selector(cancel)) }
        if ready, dictation.canCopyLast { add(L("Copy last transcript"), #selector(copyLast)) }
        menu.addItem(.separator())
        let automatic = add(L("Auto-paste"), #selector(changeMode))
        automatic.state = preferences.autoInsert ? .on : .off
        let languages = NSMenu()
        for language in Language.allCases {
            let option = NSMenuItem(title: language.name, action: #selector(setLanguage), keyEquivalent: "")
            option.target = self
            option.state = preferences.language == language ? .on : .off
            option.representedObject = language.rawValue
            languages.addItem(option)
        }
        let languageItem = add(L("Language · ") + preferences.language.name, nil)
        languageItem.submenu = languages
        languageItem.isEnabled = ready
        menu.addItem(.separator())
        add(L("Settings…"), #selector(settings), key: ",").isEnabled = ready
        add(L("Quit Voxlet Air"), #selector(quit), key: "q")
        updateIcon()
    }

    @discardableResult
    private func add(_ title: String, _ action: Selector?, key: String = "") -> NSMenuItem {
        let option = NSMenuItem(title: title, action: action, keyEquivalent: key)
        option.target = self
        menu.addItem(option)
        return option
    }

    @objc private func toggle() { dictation.toggle() }
    @objc private func cancel() { dictation.cancel() }
    @objc private func suspend() { dictation.suspend() }
    @objc private func copyLast() { dictation.copyLast() }
    @objc private func changeMode() { dictation.preferences.autoInsert.toggle() }
    @objc private func settings() { dictation.showSettings() }
    @objc private func quit() { NSApp.terminate(nil) }

    @objc private func setLanguage(_ sender: NSMenuItem) {
        if let code = sender.representedObject as? String, let language = Language(rawValue: code) {
            dictation.preferences.language = language
        }
    }
}
