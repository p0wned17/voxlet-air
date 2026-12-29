import SwiftUI

/// A short history of microphone power, never audio samples. Quiet frames make
/// the trace settle instead of animating a fabricated signal during silence.
struct SpeechSignal {
    static let count = 33
    private(set) var levels = [Double](repeating: 0, count: count)
    private(set) var peak: Double = 0

    mutating func append(_ value: Double) {
        let amplitude = value.isFinite ? min(1, max(0, value)) : 0
        levels.removeFirst()
        levels.append(amplitude)
        peak = max(amplitude, peak * 0.77)
    }
}

struct Waveform: View {
    let signal: SpeechSignal
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Canvas { context, size in
            let count = signal.levels.count
            let step = size.width / CGFloat(count)
            let thickness = min(2.4, step * 0.60)
            var trace = Path()
            for (index, level) in signal.levels.enumerated() {
                let position = Double(index) / Double(count - 1)
                let taper = 0.23 + 0.77 * sin(.pi * position)
                let height = min(size.height, thickness + (reduceMotion ? 0 : level * size.height * taper))
                let rect = CGRect(x: (CGFloat(index) + 0.5) * step - thickness / 2,
                                  y: (size.height - height) / 2, width: thickness, height: height)
                trace.addRoundedRect(in: rect, cornerSize: CGSize(width: thickness / 2, height: thickness / 2))
            }
            let colors: [Color] = scheme == .dark ?
                [.mint, .cyan, Color(red: 0.67, green: 0.65, blue: 1)] :
                [.teal, .blue, .indigo]
            context.fill(trace, with: .linearGradient(Gradient(colors: colors),
                startPoint: .zero, endPoint: CGPoint(x: size.width, y: 0)))
        }
        .accessibilityHidden(true)
    }
}

/// The five strokes follow the last five levels. The ring brightens and
/// expands with the voice. No display timer runs when the microphone is idle.
struct VoiceOrb: View {
    let signal: SpeechSignal
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var moving: Bool { active && !reduceMotion }
    private var energy: Double { moving ? signal.peak : 0 }
    private let colors: [Color] = [
        Color(red: 0.36, green: 1, blue: 0.86),
        Color(red: 0.29, green: 0.79, blue: 1),
        Color(red: 0.4, green: 0.47, blue: 1),
        Color(red: 0.80, green: 0.68, blue: 1),
        Color(red: 0.42, green: 0.86, blue: 1),
        Color(red: 0.36, green: 1, blue: 0.86),
    ]

    var body: some View {
        let rim = AngularGradient(colors: colors, center: .center, angle: .degrees(-140 + energy * 42))
        ZStack {
            Circle().fill(rim).opacity(0.24 + energy * 0.27)
                .blur(radius: 5 + energy * 3).scaleEffect(1 + energy * 0.12)
            Circle().fill(rim)
            Circle()
                .fill(
                    RadialGradient(
                        colors: [
                            Color(red: 0.17, green: 0.39, blue: 0.52),
                            Color(red: 0.07, green: 0.13, blue: 0.28),
                            Color(red: 0.11, green: 0.08, blue: 0.27),
                        ], center: UnitPoint(x: 0.27, y: 0.05), startRadius: 0, endRadius: 48
                    )
                )
                .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.7))
                .padding(2.5 + energy * 0.9)
            HStack(spacing: 3) {
                ForEach(0..<5, id: \.self) { i in
                    let peak = [9.0, 20.0, 26.0, 19.0, 10.0][i]
                    let value = signal.levels[SpeechSignal.count - 5 + i]
                    let height = moving ? 4 + peak * (0.13 + 0.88 * value) : peak
                    Capsule().fill(.white).frame(width: 2.8, height: height)
                }
            }
        }
        .frame(width: 54, height: 54)
        .animation(moving ? .easeOut(duration: 0.085) : nil, value: signal.levels)
        .accessibilityHidden(true)
    }
}
