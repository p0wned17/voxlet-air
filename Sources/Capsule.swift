import SwiftUI

@MainActor
final class CapsuleState: ObservableObject {
    enum Phase: Equatable {
        case idle, preparing, listening, finishing, review, inserting, notice

        var canCancel: Bool {
            self == .preparing || self == .listening || self == .finishing || self == .review
        }
    }

    @Published var phase: Phase = .idle
    @Published var text = ""
    @Published var signal = SpeechSignal()
    @Published var hint: String?
    @Published var notice = ""
    @Published var noticeIcon = "checkmark.circle.fill"
    var started: Date?
    var duration = 0
    var language: Language = .systemDefault
    var target: TextTarget?

    func clear() {
        phase = .idle
        started = nil
        duration = 0
        text = ""
        hint = nil
        target = nil
        signal = SpeechSignal()
    }

    var height: CGFloat {
        switch phase {
        case .idle, .inserting: return 0
        case .notice: return 72
        case .review: return hint == nil ? 222 : 264
        default: return 172
        }
    }
}

struct CapsuleView: View {
    enum Action { case cancel, finish, copy, insert, allowInsertion }
    @ObservedObject var state: CapsuleState
    @ObservedObject var preferences: Preferences
    let perform: (Action) -> Void
    var body: some View {
        CapsuleContent(
            state: state, autoInsert: $preferences.autoInsert,
            targetName: state.target?.name, targetIcon: state.target?.icon,
            shortcut: preferences.shortcutName, canPaste: preferences.accessibility,
            perform: perform
        )
    }
}

/// Keep presentation separate from the live microphone and permission checks.
struct CapsuleContent: View {
    @ObservedObject var state: CapsuleState
    @Binding var autoInsert: Bool
    let targetName: String?
    let targetIcon: NSImage?
    let shortcut: String
    let canPaste: Bool
    let perform: (CapsuleView.Action) -> Void
    @Environment(\.colorScheme) private var scheme
    @FocusState private var editing: Bool

    private var dark: Bool { scheme == .dark }
    private var bright: Color {
        dark ? Color(red: 0.93, green: 0.96, blue: 1) : Color(red: 0.09, green: 0.13, blue: 0.2)
    }
    private var subdued: Color { bright.opacity(0.71) }
    private var accent: Color {
        dark ? Color(red: 0.52, green: 0.76, blue: 1) : Color(red: 0.03, green: 0.36, blue: 0.77)
    }
    private var statusColor: Color {
        dark ? Color(red: 0.48, green: 0.9, blue: 0.8) : Color(red: 0, green: 0.56, blue: 0.46)
    }
    private var status: String {
        switch state.phase {
        case .preparing: return L("Starting microphone")
        case .finishing: return L("Finishing")
        case .review: return L("Ready to paste")
        default: return L("Listening")
        }
    }

    var body: some View {
        Group {
            switch state.phase {
            case .idle, .inserting:
                Color.clear
            case .notice:
                HStack(spacing: 12) {
                    Image(systemName: state.noticeIcon).font(.system(size: 21)).foregroundStyle(accent)
                    Text(state.notice).font(.system(size: 14, weight: .medium)).lineLimit(3)
                }
                .padding(.horizontal, 22)
            default:
                VStack(spacing: 0) {
                    header
                    Spacer(minLength: 4)
                    if state.phase == .review {
                        editor
                    } else {
                        live
                    }
                    Spacer(minLength: 6)
                    footer
                }
                .padding(.horizontal, 21)
                .padding(.vertical, 16)
            }
        }
        .foregroundStyle(bright)
        .frame(width: 516, height: max(1, state.height))
        .background {
            let base = dark ? Color(red: 0.073, green: 0.091, blue: 0.133) : Color.white
            ZStack {
                Rectangle().fill(.thickMaterial)
                base.opacity(0.94)
                RadialGradient(
                    colors: [Color.cyan.opacity(dark ? 0.14 : 0.08), Color.clear],
                    center: UnitPoint(x: 0.24, y: -0.5), startRadius: 0, endRadius: 310
                )
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(
                    LinearGradient(colors: [statusColor.opacity(0.34), bright.opacity(0.1),
                                            accent.opacity(0.30)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1
                )
                .allowsHitTesting(false)
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            if state.phase == .review {
                Image(systemName: "checkmark").fontWeight(.bold).foregroundStyle(statusColor)
            } else {
                Circle().fill(state.phase == .listening ? statusColor : accent)
                    .frame(width: 8, height: 8)
                    .background(Circle().fill(statusColor.opacity(0.13)).padding(-4))
                    .padding(.horizontal, 3)
            }
            Text(status).font(.system(size: 14, weight: .semibold))
            TimelineView(.periodic(from: .now, by: 1)) { tick in
                let elapsed = state.phase == .listening
                    ? Int(tick.date.timeIntervalSince(state.started ?? tick.date)) : state.duration
                Text(String(format: "%02d:%02d", max(0, elapsed) / 60, max(0, elapsed) % 60))
                    .monospacedDigit().foregroundStyle(subdued)
            }
            Spacer(minLength: 0)
            if state.phase == .listening {
                Waveform(signal: state.signal)
                    .frame(minWidth: 48, maxWidth: 123, maxHeight: 20)
                    .layoutPriority(-1)
                Spacer(minLength: 0)
            }
            if state.phase == .review {
                Button {
                    editing = true
                } label: {
                    Label(L("Edit"), systemImage: "pencil")
                }
                .buttonStyle(.plain)
                .foregroundStyle(subdued)
            } else {
                Toggle(L("Auto-paste"), isOn: $autoInsert)
                    .toggleStyle(OverlaySwitch())
                    .foregroundStyle(subdued)
                    .help(L("Paste the transcript when dictation ends"))
            }
            Button { perform(.cancel) } label: {
                Image(systemName: "xmark").frame(width: 24, height: 24).contentShape(Rectangle())
            }
            .buttonStyle(.plain).foregroundStyle(subdued).accessibilityLabel(L("Cancel dictation"))
            .help(L("Cancel (Esc)"))
        }
        .font(.system(size: 13))
    }

    private var live: some View {
        HStack(spacing: 16) {
            VoiceOrb(signal: state.signal, active: state.phase == .listening)
            if state.text.isEmpty {
                Text(state.phase == .listening ? L("Start speaking…") : L("One moment…"))
                    .foregroundStyle(subdued).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                liveText
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxHeight: 65, alignment: .bottomLeading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .clipped()
            }
            Button { perform(.finish) } label: {
                ZStack {
                    Circle().fill(bright)
                    RoundedRectangle(cornerRadius: 3.5)
                        .fill(dark ? Color(red: 0.08, green: 0.12, blue: 0.19) : .white)
                        .frame(width: 13, height: 13)
                }
                .frame(width: 41, height: 41).contentShape(Circle())
            }
            .buttonStyle(.plain).disabled(state.phase != .listening)
            .accessibilityLabel(L("Stop dictation"))
            .help(autoInsert ? L("Stop and paste") : L("Stop and review"))
        }
        .font(.system(size: 17, weight: .medium))
    }

    private var liveText: Text {
        // Bound layout cost on long recordings. The complete text stays in state.
        let text = String(state.text.suffix(180))
        let split = text.lastIndex(where: { $0.isWhitespace }) ?? text.startIndex
        return Text(String(text[..<split]))
            + Text(String(text[split...])).foregroundColor(accent)
            + Text("▏").foregroundColor(accent)
    }

    private var editor: some View {
        VStack(spacing: 5) {
            TextEditor(text: $state.text)
                .focused($editing)
                .font(.system(size: 17, weight: .medium))
                .lineSpacing(2)
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 4)
                .padding(.vertical, 6)
                .background(bright.opacity(0.04), in: RoundedRectangle(cornerRadius: 11))
                .overlay {
                    RoundedRectangle(cornerRadius: 11)
                        .strokeBorder(editing ? accent.opacity(0.75) : .clear)
                        .allowsHitTesting(false)
                }
                .frame(height: 106)
                .accessibilityLabel(L("Transcript"))
            if let hint = state.hint {
                Text(hint).font(.system(size: 12)).foregroundStyle(subdued)
                    .lineLimit(2).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var footer: some View {
        HStack(spacing: 7) {
            if let icon = targetIcon {
                Image(nsImage: icon).resizable().frame(width: 16, height: 16)
            }
            Text(targetName ?? "Voxlet Air").lineLimit(1).truncationMode(.tail)
            Text("·")
            Text(state.language.rawValue.uppercased())
            Spacer(minLength: 6)
            if state.phase == .review {
                HStack(spacing: 9) {
                    control(L("Copy"), "doc.on.doc", primary: false, action: .copy)
                    if !canPaste {
                        control(L("Allow access"), "lock.open", primary: true, action: .allowInsertion)
                    } else if targetName != nil {
                        control(L("Paste"), "return", primary: true, action: .insert)
                    }
                }
                .fixedSize()
            } else {
                Button { perform(.finish) } label: {
                    HStack(spacing: 7) {
                        Text(shortcut)
                            .font(.system(size: 12, weight: .medium))
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(bright.opacity(0.09), in: RoundedRectangle(cornerRadius: 6))
                        Text(autoInsert && canPaste ? L("Paste") : L("Done"))
                    }
                }
                .buttonStyle(.plain).disabled(state.phase != .listening)
            }
        }
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(subdued)
    }

    private func control(_ label: String, _ symbol: String, primary: Bool, action: CapsuleView.Action) -> some View {
        Button { perform(action) } label: {
            Label(label, systemImage: symbol)
                .font(.system(size: 13, weight: .semibold))
                .padding(.horizontal, 15).frame(height: 36)
                .foregroundStyle(primary ? (dark ? Color.black : Color.white) : bright)
                .background(primary ? bright : bright.opacity(0.1), in: RoundedRectangle(cornerRadius: 11))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(action != .allowInsertion && state.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
}

/// System switches are greyed out in a nonactivating panel, even when enabled.
private struct OverlaySwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(.easeOut(duration: 0.13)) {
                configuration.isOn.toggle()
            }
        } label: {
            HStack(spacing: 8) {
                configuration.label
                Capsule()
                    .fill(configuration.isOn ? Color.blue : Color.secondary.opacity(0.45))
                    .frame(width: 31, height: 18)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(.white).padding(2).frame(width: 18, height: 18)
                    }
            }
            .padding(.vertical, 3)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(configuration.isOn ? L("On") : L("Off"))
    }
}
