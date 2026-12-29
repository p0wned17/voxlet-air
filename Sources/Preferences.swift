import AVFoundation
import AppKit
import ApplicationServices
import ServiceManagement

enum Language: String, CaseIterable, Identifiable {
    case en, ru
    var id: String { rawValue }
    static var systemDefault: Language {
        Locale.preferredLanguages.first?.hasPrefix("ru") == true ? .ru : .en
    }
    var name: String {
        switch self {
        case .ru: return "Русский"
        case .en: return "English"
        }
    }
}

@MainActor
final class Preferences: ObservableObject {
    let keys = HotKeys()
    @Published var language: Language {
        didSet { defaults.set(language.rawValue, forKey: "language") }
    }
    @Published var autoInsert: Bool {
        didSet { defaults.set(autoInsert, forKey: "autoInsert") }
    }
    @Published private(set) var shortcut: Shortcut?
    @Published private(set) var microphone: AVAuthorizationStatus = .notDetermined
    @Published private(set) var accessibility = false
    @Published private(set) var loginStatus: SMAppService.Status = .notRegistered
    @Published var warning: String?
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        language = Language(rawValue: defaults.string(forKey: "language") ?? "") ?? .systemDefault
        autoInsert = defaults.object(forKey: "autoInsert") as? Bool ?? true
    }

    var shortcutName: String { shortcut?.title ?? L("Menu only") }

    func registerShortcut() {
        let saved = Shortcut(rawValue: defaults.string(forKey: "shortcut") ?? "") ?? .controlOptionSpace
        if !select(saved) {
            let fallback = Shortcut.allCases.first { $0 != saved && select($0) }
            if let fallback {
                warning = L("%@ is in use. Switched to %@.", saved.title, fallback.title)
            } else {
                warning = L("All shortcuts are taken. Start dictation from the menu bar.")
            }
        }
    }

    @discardableResult
    func select(_ candidate: Shortcut) -> Bool {
        guard keys.select(candidate) else {
            warning = L("%@ is in use. Try another shortcut.", candidate.title)
            return false
        }
        shortcut = candidate
        defaults.set(candidate.rawValue, forKey: "shortcut")
        warning = nil
        return true
    }

    func refresh() {
        let microphone = AVCaptureDevice.authorizationStatus(for: .audio)
        let accessibility = AXIsProcessTrusted()
        let login = SMAppService.mainApp.status
        if self.microphone != microphone { self.microphone = microphone }
        if self.accessibility != accessibility { self.accessibility = accessibility }
        if loginStatus != login { loginStatus = login }
    }

    func allowMicrophone() {
        if AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { [weak self] _ in
                DispatchQueue.main.async { self?.refresh() }
            }
        } else {
            openPrivacy("Microphone")
        }
    }

    func allowInsertion() {
        if defaults.bool(forKey: "requestedAccessibility") {
            openPrivacy("Accessibility")
        } else {
            let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
            _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
            defaults.set(true, forKey: "requestedAccessibility")
        }
        refresh()
    }

    private func openPrivacy(_ section: String) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_\(section)") {
            NSWorkspace.shared.open(url)
        }
    }

    func setLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            warning = nil
        } catch {
            warning = L("Could not change startup options. Check Login Items in macOS.")
        }
        refresh()
        if loginStatus == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
    }
}
