import AVFoundation
import AppKit

@MainActor
final class Dictation {
    let preferences = Preferences()
    let state = CapsuleState()
    private let engine = SpeechEngine()
    private let settings = SettingsWindow()
    private var token = UUID()
    private var lastText = ""
    private lazy var panel = DictationPanel(
        view: CapsuleView(state: state, preferences: preferences) { [weak self] action in
            self?.handle(action)
        }
    )
    var changed: (() -> Void)?

    var canCopyLast: Bool { !lastText.isEmpty }
    var isRecording: Bool { state.phase == .listening || state.phase == .preparing }

    func prepare() {
        preferences.keys.onToggle = { [weak self] in self?.toggle() }
        preferences.keys.onCancel = { [weak self] in self?.cancel() }
        preferences.registerShortcut()
        preferences.refresh()
        engine.prepare()
        let firstLaunch = !UserDefaults.standard.bool(forKey: "setupPresented")
        if firstLaunch || preferences.microphone != .authorized || preferences.warning != nil {
            showSettings()
            UserDefaults.standard.set(true, forKey: "setupPresented")
        }
    }

    func showSettings() {
        guard !state.phase.canCancel, state.phase != .inserting else { return }
        if state.phase == .notice { hide() }
        settings.present(preferences)
    }

    func toggle() {
        switch state.phase {
        case .idle, .notice: start()
        case .preparing: cancel()
        case .listening: finish()
        case .review:
            preferences.refresh()
            if state.target != nil && preferences.accessibility {
                insert()
            } else {
                copy(state.text)
            }
        case .finishing, .inserting: break
        }
    }

    func cancel() {
        guard state.phase.canCancel else { return }
        if isRecording { engine.stop(discard: true) }
        hide()
    }

    func copyLast() {
        if canCopyLast { copy(lastText) }
    }

    private func start() {
        preferences.refresh()
        guard preferences.microphone == .authorized else {
            showSettings()
            return
        }
        token = UUID()
        state.clear()
        state.target = TextTarget()
        if state.target?.isSecure == true {
            notify(L("Dictation is disabled in password fields."), icon: "lock.fill")
            return
        }
        state.language = preferences.language
        present(.preparing)
        let current = token
        engine.start(language: state.language.rawValue) { [weak self] event in
            guard let self, self.token == current else { return }
            self.receive(event)
        }
    }

    private func receive(_ event: SpeechEngine.Event) {
        switch event {
        case .listening:
            guard state.phase == .preparing else { return }
            state.started = Date()
            present(.listening)
        case let .update(level, text):
            guard state.phase == .listening else { return }
            state.signal.append(level)
            if let text { state.text = text }
        case let .finished(text):
            guard state.phase == .finishing else { return }
            guard !text.isEmpty else {
                notify(L("No speech detected. Please try again."), icon: "waveform.slash")
                return
            }
            state.text = text
            preferences.refresh()
            if !preferences.accessibility {
                review(L("Enable Accessibility to paste, or copy the text."))
            } else if state.target == nil {
                review(L("No app was active when dictation began. Copy the text."))
            } else if preferences.autoInsert {
                insert()
            } else {
                review()
            }
        case let .failed(message):
            notify(message, icon: "exclamationmark.triangle.fill", duration: 4)
        }
    }

    private func handle(_ action: CapsuleView.Action) {
        switch action {
        case .cancel: cancel()
        case .finish: finish()
        case .copy: copy(state.text)
        case .insert: insert()
        case .allowInsertion: preferences.allowInsertion()
        }
    }

    private func finish() {
        guard state.phase == .listening else { return }
        state.duration = max(0, Int(-(state.started ?? Date()).timeIntervalSinceNow))
        present(.finishing)
        engine.stop()
    }

    private func review(_ hint: String? = nil) {
        state.hint = hint
        present(.review)
    }

    private func insert() {
        guard state.phase == .review || state.phase == .finishing,
            let target = state.target, !state.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        else { return }
        let text = state.text
        present(.inserting)
        let current = token
        // Let the nonactivating review panel give the caret back and let the user
        // release the shortcut. Do not mix held modifiers into a paste.
        Task { @MainActor in
            for _ in 0..<24 {
                try? await Task.sleep(for: .milliseconds(50))
                guard token == current, state.phase == .inserting else { return }
                guard TextTarget.canInsert(
                    shortcutHeld: preferences.keys.isToggleHeld,
                    flags: CGEventSource.flagsState(.combinedSessionState)
                ) else { continue }
                switch target.insert(text) {
                case .inserted, .pasteRequested:
                    lastText = text
                    hide()
                case let .review(message):
                    preferences.refresh()
                    review(message)
                }
                return
            }
            review(L("Release the shortcut and click Paste."))
        }
    }

    private func copy(_ text: String) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        if TextTarget.copy(text) {
            lastText = text
            notify(L("Copied to clipboard"), icon: "checkmark.circle.fill")
        } else if state.phase == .review {
            review(L("Copy failed. Please try again."))
        } else {
            notify(L("The clipboard is unavailable."), icon: "exclamationmark.triangle")
        }
    }

    private func present(_ phase: CapsuleState.Phase) {
        state.phase = phase
        preferences.keys.listenForEscape(phase.canCancel)
        if state.height > 0 {
            panel.show(state)
        } else {
            panel.orderOut(nil)
        }
        changed?()
    }

    private func notify(_ text: String, icon: String, duration: Double = 1.8) {
        token = UUID()
        let current = token
        state.clear()
        state.notice = text
        state.noticeIcon = icon
        present(.notice)
        DispatchQueue.main.asyncAfter(deadline: .now() + duration) { [weak self] in
            guard self?.token == current else { return }
            self?.hide()
        }
    }

    private func hide() {
        token = UUID()
        state.clear()
        present(.idle)
    }

    func suspend() {
        if isRecording { engine.stop(discard: true) }
        lastText = ""
        hide()
    }
}
