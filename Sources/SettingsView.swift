import AVFoundation
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @ObservedObject var preferences: Preferences
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 17) {
                VoiceOrb(signal: SpeechSignal(), active: false)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Voxlet Air").font(.system(size: 24, weight: .bold))
                    Text(L("Offline dictation on this Mac")).font(.system(size: 14)).foregroundStyle(.secondary)
                }
                Spacer()
            }
            Text(L("Click a text field. Press the shortcut to start speaking and again to finish. Press Esc to cancel."))
                .font(.system(size: 14)).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            settingsGroup {
                permission(
                    symbol: "mic.fill", title: L("Microphone"),
                    details: L("Used only while you dictate."),
                    granted: preferences.microphone == .authorized,
                    button: preferences.microphone == .notDetermined ? L("Allow") : L("Open"),
                    request: preferences.allowMicrophone
                )
                Divider()
                permission(
                    symbol: "text.cursor", title: L("Accessibility"),
                    details: L("Required for pasting. You can still copy without it."),
                    granted: preferences.accessibility, button: L("Set up"),
                    request: preferences.allowInsertion
                )
            }
            settingsGroup {
                row(L("Keyboard shortcut"), "keyboard") {
                    Menu(preferences.shortcutName) {
                        ForEach(Shortcut.allCases) { shortcut in
                            Button {
                                preferences.select(shortcut)
                            } label: {
                                if preferences.shortcut == shortcut {
                                    Label(shortcut.title, systemImage: "checkmark")
                                } else {
                                    Text(shortcut.title)
                                }
                            }
                        }
                    }
                    .frame(width: 149)
                }
                Divider()
                row(L("Dictation language"), "globe") {
                    Picker(L("Dictation language"), selection: $preferences.language) {
                        ForEach(Language.allCases) { language in
                            Text(language.name).tag(language)
                        }
                    }
                    .labelsHidden().frame(width: 149)
                }
                Divider()
                row(L("Auto-paste"), "arrow.turn.down.left") {
                    Toggle(L("Auto-paste"), isOn: $preferences.autoInsert)
                        .labelsHidden().toggleStyle(.switch).controlSize(.small)
                }
                Divider()
                row(L("Open at login"), "power") {
                    if preferences.loginStatus == .requiresApproval {
                        Button(L("Allow in macOS")) { SMAppService.openSystemSettingsLoginItems() }
                    } else {
                        Toggle(
                            L("Open at login"),
                            isOn: Binding(
                                get: { preferences.loginStatus == .enabled },
                                set: preferences.setLogin
                            )
                        )
                        .labelsHidden().toggleStyle(.switch).controlSize(.small)
                    }
                }
            }
            if let warning = preferences.warning {
                Text(warning).font(.callout).foregroundStyle(.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                Image(systemName: "lock.fill").foregroundStyle(.secondary)
                Text(L("tinyasr · Audio stays on this Mac")).font(.system(size: 12)).foregroundStyle(.secondary)
                Spacer()
                Button(L("Done"), action: close).keyboardShortcut(.defaultAction)
                    .controlSize(.large).buttonStyle(.borderedProminent)
            }
        }
        .padding(.horizontal, 26).padding(.bottom, 22).padding(.top, 29)
        .frame(width: 474)
        .background {
            ZStack {
                Color(nsColor: .windowBackgroundColor)
                RadialGradient(
                    colors: [.cyan.opacity(0.10), .clear], center: .topLeading, startRadius: 6, endRadius: 360
                )
            }.ignoresSafeArea()
        }
        .onAppear { preferences.refresh() }
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if NSApp.isActive { preferences.refresh() }
            }
        }
    }

    private func settingsGroup<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 10, content: content)
            .padding(.vertical, 12).padding(.horizontal, 15)
            .background(.background.opacity(0.68), in: RoundedRectangle(cornerRadius: 16))
            .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(.primary.opacity(0.07)))
    }

    private func row<Content: View>(
        _ title: String, _ symbol: String, @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).frame(width: 20).foregroundStyle(.secondary)
            Text(title)
            Spacer()
            content()
        }
        .frame(minHeight: 25)
    }

    private func permission(
        symbol: String, title: String, details: String, granted: Bool, button: String,
        request: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium)).foregroundStyle(Color.accentColor)
                .frame(width: 32, height: 32)
                .background(Color.accentColor.opacity(0.11), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 3) {
                Text(title).fontWeight(.semibold)
                Text(details).font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if granted {
                Image(systemName: "checkmark.circle.fill").font(.system(size: 18))
                    .foregroundStyle(.green).accessibilityLabel(L("Allowed"))
            } else {
                Button(button, action: request).frame(minWidth: 90)
            }
        }
    }
}
