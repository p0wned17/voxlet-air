import Carbon
import SwiftUI

extension Tests {
    /// Render the actual app views offscreen. No microphone or interaction
    /// with other applications is needed for these checks.
    @MainActor
    static func checkInterface() throws {
        let application = NSApplication.shared
        application.setActivationPolicy(.prohibited)
        try checkShortcutRelease()
        try checkSignal()
        try expect(Language.allCases.map(\.rawValue) == ["en", "ru"], "Unexpected dictation language.")
        try checkResources()
        let domain = "io.github.p0wned17.voxletair.test." + UUID().uuidString
        let defaults = UserDefaults(suiteName: domain)!
        defer { defaults.removePersistentDomain(forName: domain) }
        let preferences = Preferences(defaults: defaults)
        try expect(preferences.language == .systemDefault && preferences.autoInsert, "Неверные начальные настройки.")
        preferences.language = preferences.language == .ru ? .en : .ru
        preferences.autoInsert = false
        let saved = Preferences(defaults: defaults)
        try expect(saved.language == preferences.language && !saved.autoInsert, "Настройки не сохранились.")
        preferences.language = .ru
        preferences.autoInsert = true
        preferences.registerShortcut()
        try expect(preferences.shortcut != nil, "Регистрация сочетания клавиш не удалась.")
        if let current = preferences.shortcut {
            try expect(!saved.keys.select(current), "Обработка занятого сочетания не работает.")
        }
        preferences.keys.listenForEscape(true)
        preferences.keys.listenForEscape(false)
        let board = NSPasteboard.withUniqueName()
        defer { board.releaseGlobally() }
        let message = "Привет! Проверка\nвторой строки 🎤"
        try expect(TextTarget.copy(message, localOnly: true, to: board), "Ошибка копирования.")
        try expect(board.string(forType: .string) == message, "Буфер не сохранил весь текст.")
        try checkPaste()

        let directory = URL(fileURLWithPath: ".build/previews", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let state = CapsuleState()
        let capsule = CapsuleView(state: state, preferences: preferences) { _ in }
        state.phase = .listening
        state.started = Date().addingTimeInterval(-5)
        for i in 0..<SpeechSignal.count {
            state.signal.append(0.4 + 0.34 * sin(Double(i) * 0.9))
        }
        state.text = "Давай в семь у метро. Я захвачу нам кофе."
        try draw(capsule, at: directory, name: "listening")
        try draw(capsule, at: directory, name: "light", scheme: .light)
        state.text = "Раз, два, три."
        try draw(capsule, at: directory, name: "short")
        state.text = String(repeating: "Пример длинного текста. ", count: 40) + "Самая последняя фраза."
        try draw(capsule, at: directory, name: "long")
        state.phase = .review
        state.duration = 7
        state.text = "Привет, как дела? Проверка голосового ввода."
        state.hint = "Для вставки нужен универсальный доступ. Текст можно скопировать."
        try draw(capsule, at: directory, name: "review")
        state.clear()
        try expect(state.text.isEmpty && state.phase == .idle, "Текст не очищен.")
        try draw(SettingsView(preferences: preferences) {}, at: directory, name: "settings")
        print("Настройки, горячие клавиши и отрисовка панелей проверены.")
    }

    static func checkSignal() throws {
        var signal = SpeechSignal()
        for value in [Double.nan, -1, 0.4, 1.6] { signal.append(value) }
        try expect(signal.levels.suffix(4) == [0, 0, 0.4, 1], "Invalid waveform range.")
        for _ in 0..<SpeechSignal.count { signal.append(0) }
        try expect(signal.levels.allSatisfy { $0 == 0 } && signal.peak < 0.001, "Waveform did not settle.")
    }

    static func checkResources() throws {
        let resources = URL(fileURLWithPath: CommandLine.arguments[1]).deletingLastPathComponent()
        func table(_ name: String, _ language: String) throws -> [String: String] {
            let path = resources.appendingPathComponent("\(language).lproj/\(name).strings")
            let data = try Data(contentsOf: path)
            guard let entries = try PropertyListSerialization.propertyList(
                from: data, format: nil
            ) as? [String: String] else { throw VoiceError("Unreadable strings at \(path)") }
            return entries
        }
        for file in ["Localizable", "InfoPlist"] {
            let english = try table(file, "en")
            let russian = try table(file, "ru")
            try expect(english.keys == russian.keys && !english.isEmpty, "Missing translations in \(file).")
            for (key, value) in english {
                let translated = russian[key] ?? ""
                try expect(!translated.isEmpty && translated.components(separatedBy: "%@").count ==
                    value.components(separatedBy: "%@").count, "Invalid translation: \(key)")
            }
        }
    }

    /// Exercise the Carbon callback in this test process only. No system
    /// keystrokes or events addressed to another application are generated.
    @MainActor
    static func checkShortcutRelease() throws {
        let keys = HotKeys()
        var toggles = 0
        keys.onToggle = { toggles += 1 }
        func dispatch(_ kind: Int) throws {
            var raw: EventRef?
            let result = CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kind),
                                     GetCurrentEventTime(), 0, &raw)
            guard result == noErr, let event = raw else { throw VoiceError("Ошибка события Carbon.") }
            defer { ReleaseEvent(event) }
            var id = EventHotKeyID(signature: 0x4156_4345, id: 1) // AVCE, main shortcut
            let status = SetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                MemoryLayout<EventHotKeyID>.size, &id
            )
            try expect(status == noErr, "Не удалось задать сочетание.")
            try expect(SendEventToEventTarget(event, GetApplicationEventTarget()) == noErr,
                       "Обработчик сочетания не получил событие.")
        }
        for expected in 1...2 {
            try dispatch(kEventHotKeyPressed)
            try dispatch(kEventHotKeyPressed)
            try expect(keys.isToggleHeld && toggles == expected, "Автоповтор переключил диктовку.")
            try dispatch(kEventHotKeyReleased)
            try expect(!keys.isToggleHeld && toggles == expected, "Горячая клавиша не отпущена.")
        }
    }

    @MainActor
    static func checkPaste() throws {
        for id in ["com.google.Chrome", "com.google.Chrome.beta", "com.google.Chrome.canary",
                   "org.chromium.Chromium"] {
            try expect(TextTarget.prefersPaste(bundleID: id), "Chrome должен использовать обычную вставку.")
        }
        for id in ["com.apple.TextEdit", "com.google.ChromeOther", nil] {
            try expect(!TextTarget.prefersPaste(bundleID: id), "Изменился способ вставки вне Chrome.")
        }
        try expect(!TextTarget.canInsert(shortcutHeld: true, flags: []), "Клавиша ещё нажата.")
        for flag: CGEventFlags in [.maskCommand, .maskAlternate, .maskControl, .maskShift] {
            try expect(!TextTarget.canInsert(shortcutHeld: false, flags: flag), "Модификатор ещё нажат.")
        }
        try expect(TextTarget.canInsert(shortcutHeld: false, flags: []), "Вставка заблокирована.")
        try expect(TextTarget.canInsert(shortcutHeld: false, flags: .maskAlphaShift), "Мешает Caps Lock.")

        // Inspect locally. These events must never be posted by the test runner.
        guard let events = TextTarget.pasteEvents() else { throw VoiceError("Ошибка создания ⌘V.") }
        try expect(events.map(\.type) == [.flagsChanged, .keyDown, .keyUp, .flagsChanged],
                   "Неверная последовательность для ⌘V.")
        let keys = events.map { Int($0.getIntegerValueField(.keyboardEventKeycode)) }
        try expect(keys == [kVK_Command, kVK_ANSI_V, kVK_ANSI_V, kVK_Command],
                   "Вставка должна использовать только Command и V.")
        try expect(events.map(\.flags) == [.maskCommand, .maskCommand, .maskCommand, []],
                   "Command должен отпускаться после вставки.")
        print("Chrome · отпускание сочетания и полный цикл ⌘V проверены.")
    }

    @MainActor
    static func draw<V: View>(_ view: V, at directory: URL, name: String, scheme: ColorScheme = .dark) throws {
        let host = NSHostingView(rootView: view.environment(\.colorScheme, scheme))
        let size = host.fittingSize
        try expect(size.width > 400 && size.height > 100 && size.height < 750, "Размер окна \(name) — \(size)")
        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: .borderless, backing: .buffered, defer: false
        )
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
        window.contentView = host
        host.layoutSubtreeIfNeeded()
        guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            throw VoiceError("Нет буфера кадра \(name).")
        }
        host.cacheDisplay(in: host.bounds, to: bitmap)
        guard let png = bitmap.representation(using: .png, properties: [:]) else {
            throw VoiceError("Не удалось отрисовать \(name).")
        }
        try png.write(to: directory.appendingPathComponent(name + ".png"))
        window.close()
    }
}
