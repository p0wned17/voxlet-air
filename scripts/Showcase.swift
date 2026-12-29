import AVFoundation
import SwiftUI

/// Generate a silent, reproducible demo from local synthesized speech. Only
/// the draft, keystrokes and backdrop are illustrated. No microphone, external
/// window or system clipboard is involved.
@main
@MainActor
struct Showcase {
    static let fps = 20

    struct Moment {
        let signal: SpeechSignal
        let text: String
    }

    static func main() throws {
        NSApplication.shared.setActivationPolicy(.prohibited)
        let language = CommandLine.arguments[1]
        let russian = language == "ru"
        let root = "\(CommandLine.arguments[2])/\(language)"
        try FileManager.default.createDirectory(atPath: root, withIntermediateDirectories: true)
        let file = try AVAudioFile(forReading: URL(fileURLWithPath: "\(root).aiff"))
        let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat,
                                      frameCapacity: AVAudioFrameCount(file.length))!
        try file.read(into: buffer)
        let audio = SpeechAudio()
        let samples = try audio.convert(buffer) + audio.finish()
        let dir = URL(fileURLWithPath: "dist/Voxlet Air.app/Contents/Resources/Models")
        let engine = try Recognizer(modelsDirectory: dir)
        try engine.start(language: language)
        var signal = SpeechSignal()
        var live = ""
        var frames: [Moment] = []
        let step = 16_000 / fps
        for offset in stride(from: 0, to: samples.count, by: step) {
            let frame = Array(samples[offset..<min(offset + step, samples.count)])
            signal.append(SpeechAudio.level(frame))
            if let text = try engine.push(frame) { live = text }
            frames.append(Moment(signal: signal, text: live))
        }
        let final = try engine.finish()
        guard !final.isEmpty, !live.isEmpty, L("Listening") == (russian ? "Слушаю" : "Listening") else {
            throw VoiceError("Check the demo voice, localization and bundled model.")
        }
        print("Demo \(language) · \(frames.count) live frames · \(final)")
        let bg = Artboard.backdrop(russian: russian)
        let state = CapsuleState()
        state.language = russian ? .ru : .en
        state.phase = .listening
        let draftName = russian ? "Чат" : "Chat"
        let renderContent = {
            CapsuleContent(state: state, autoInsert: .constant(true),
                           targetName: draftName, targetIcon: nil,
                           shortcut: Shortcut.controlOptionSpace.title, canPaste: true, perform: { _ in })
        }
        let start = 15
        let stop = start + frames.count + 12
        let total = stop + 51
        let poster = frames.indices.reversed().first {
            !frames[$0].text.isEmpty && frames[$0].signal.peak > 0.53
        } ?? frames.count - 1
        let anchor = start + poster
        let short = ProcessInfo.processInfo.environment["STILLS_ONLY"] == "1"
        for frameNumber in 0..<total {
            // Start the loop on a useful live frame even for viewers with animation off.
            let i = (frameNumber + anchor) % total
            if short && ![anchor, stop + 21, start + 1].contains(i) { continue }
            try autoreleasepool {
                let board = Artboard(1280, 640)
                let progress = min(1.0, max(0, Double(i - start + 4) / 5))
                let leaving = min(1.0, max(0, Double(i - stop - 5) / 5))
                let shown = progress * (1 - leaving)
                let snapshot: CGImage?
                if shown > 0 {
                    let ix = min(frames.count - 1, max(0, i - start))
                    state.signal = frames[ix].signal
                    state.text = i >= stop ? final : frames[ix].text
                    state.started = Date().addingTimeInterval(-Double(ix) / Double(fps))
                    state.duration = frames.count / fps
                    state.phase = i >= stop ? .finishing : .listening
                    snapshot = try capture(renderContent())
                } else {
                    snapshot = nil
                }
                board.draw { ctx in
                    Artboard.image(bg, at: board.bounds, in: ctx)
                    if shown < 1 {
                        ctx.saveGState()
                        ctx.setAlpha(1 - shown)
                        let typed = i >= stop + 9 && i < total - 7
                        Artboard.draft(ctx, text: typed ? final : "", russian: russian, caret: i % 20 < 12)
                        ctx.restoreGState()
                    }
                    if let image = snapshot {
                        let amount = 1 - pow(1 - shown, 3)
                        let width = 816 * (0.91 + 0.09 * amount)
                        let rect = CGRect(x: 640 - width / 2, y: 354 - width / 6 + 13 * (1 - amount),
                                          width: width, height: width / 3)
                        ctx.saveGState()
                        ctx.setAlpha(shown)
                        ctx.setShadow(offset: CGSize(width: 0, height: -19), blur: 40,
                                      color: Artboard.color(0x000414, 0.63).cgColor)
                        Artboard.image(image, at: rect, in: ctx)
                        ctx.restoreGState()
                    }
                    let nearest = min(abs(i - (start - 5)), abs(i - stop))
                    let pressed = max(0, min(1, (5.0 - Double(nearest)) / 3.0))
                    Artboard.keys(ctx, russian: russian, pressed: pressed)
                }
                if i == anchor {
                    try board.export("docs/assets/cover-\(language).png")
                }
                try board.export(String(format: "%@/%04d.png", root, frameNumber))
            }
        }
        state.phase = .review
        state.duration = frames.count / fps
        state.text = final
        try NSBitmapImageRep(cgImage: capture(renderContent(), color: .light))
            .representation(using: .png, properties: [:])!.write(to:
                URL(fileURLWithPath: "docs/assets/review-\(language).png"))
    }

    static func capture<V: View>(_ view: V, color: ColorScheme = .dark) throws -> CGImage {
        let host = NSHostingView(rootView: view.environment(\.colorScheme, color))
        let window = NSWindow(contentRect: NSRect(origin: .zero, size: host.fittingSize),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: color == .dark ? .darkAqua : .aqua)
        window.contentView = host
        defer { window.close() }
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else {
            throw VoiceError("Cannot create the capture buffer.")
        }
        host.cacheDisplay(in: host.bounds, to: rep)
        guard let image = rep.cgImage else { throw VoiceError("Cannot capture the capsule.") }
        return image
    }
}
