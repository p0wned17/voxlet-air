import AppKit

// Reusable, local artwork. The hero, motion demo and social preview use the
// same geometry. The screenshot itself is rendered by CapsuleContent.
struct Artboard {
    let bitmap: NSBitmapImageRep
    var bounds: CGRect { CGRect(x: 0, y: 0, width: bitmap.pixelsWide, height: bitmap.pixelsHigh) }

    init(_ width: Int, _ height: Int) {
        bitmap = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32
        )!
    }

    func draw(_ body: (CGContext) -> Void) {
        NSGraphicsContext.saveGraphicsState()
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!.cgContext
        context.translateBy(x: 0, y: bounds.height)
        context.scaleBy(x: 1, y: -1)
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: true)
        context.interpolationQuality = .high
        body(context)
        NSGraphicsContext.restoreGraphicsState()
    }

    func export(_ path: String) throws {
        let data = bitmap.representation(using: .png, properties: [:])!
        try data.write(to: URL(fileURLWithPath: path))
    }

    static func color(_ rgb: Int, _ alpha: Double = 1) -> NSColor {
        let c = [16, 8, 0].map { Double((rgb >> $0) & 255) / 255 }
        return NSColor(srgbRed: c[0], green: c[1], blue: c[2], alpha: alpha)
    }

    static func image(_ content: CGImage, at rect: CGRect, in context: CGContext) {
        context.saveGState()
        context.translateBy(x: rect.minX, y: rect.maxY)
        context.scaleBy(x: 1, y: -1)
        context.draw(content, in: CGRect(origin: .zero, size: rect.size))
        context.restoreGState()
    }

    static func label(
        _ text: String, _ size: CGFloat, _ weight: NSFont.Weight,
        _ tint: NSColor, spacing: CGFloat = 0
    ) -> NSAttributedString {
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        return NSAttributedString(string: text, attributes: [
            .font: font, .kern: spacing, .foregroundColor: tint
        ])
    }

    static func center(_ text: NSAttributedString, x: CGFloat = 640, y: CGFloat) {
        let size = text.size()
        text.draw(at: CGPoint(x: round(x - size.width / 2), y: round(y - size.height / 2)))
    }

    static func glow(_ ctx: CGContext, x: Double, y: Double, rx: Double, ry: Double, rgb: Int, alpha: Double) {
        let colors = [color(rgb, alpha), color(rgb, alpha * 0.39), color(rgb, 0)]
        let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB),
                                  colors: colors.map(\.cgColor) as CFArray, locations: [0, 0.44, 1])!
        ctx.saveGState()
        ctx.translateBy(x: x, y: y)
        ctx.scaleBy(x: rx, y: ry)
        ctx.drawRadialGradient(gradient, startCenter: .zero, startRadius: 0,
                               endCenter: .zero, endRadius: 1, options: [])
        ctx.restoreGState()
    }

    /// Interlaced filaments converge at the native panel's two edges.
    static func threads(_ c: CGContext, right: Bool) {
        c.saveGState()
        if right {
            c.translateBy(x: 1280, y: 0)
            c.scaleBy(x: -1, y: 1)
        }
        let a = color(right ? 0xC19BFF : 0x54FFDD)
        let b = color(right ? 0x487BFF : 0x279EFF)
        let phase = right ? 0.85 : -0.22
        for line in 0..<62 {
            let t = Double(line) / 61
            let path = CGMutablePath()
            for step in 0...215 {
                let x = Double(step) * 2.4 - 20
                let u = (x + 20) / 516
                let wave = sin(5.3 * u + 2.9 * t + phase) * 97
                let height = (1 - u) * (wave + 244 * (t - 0.5) + sin(u * 11 + 4 * t + phase) * 38)
                let y = 357 + height + 12 * sin(u * 7.5 + phase)
                let point = CGPoint(x: x, y: y)
                if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
            }
            let tint = a.blended(withFraction: t, of: b) ?? a
            let alpha = 0.1 + 0.52 * pow(abs(cos(t * .pi * 1.85 + phase)), 5)
            c.setStrokeColor(tint.withAlphaComponent(alpha).cgColor)
            c.setLineWidth(line % 9 == 0 ? 1.7 : 0.95)
            c.addPath(path)
            c.strokePath()
        }
        c.restoreGState()
    }

    static func backdrop(russian: Bool) -> CGImage {
        let board = Artboard(1280, 640)
        board.draw { ctx in
            ctx.setFillColor(color(0x080D19).cgColor)
            ctx.fill(board.bounds)
            glow(ctx, x: 620, y: 358, rx: 735, ry: 585, rgb: 0x173968, alpha: 0.56)
            glow(ctx, x: 83, y: 362, rx: 475, ry: 380, rgb: 0x0B8594, alpha: 0.45)
            glow(ctx, x: 1200, y: 318, rx: 464, ry: 360, rgb: 0x594ACC, alpha: 0.54)
            glow(ctx, x: 684, y: 530, rx: 550, ry: 240, rgb: 0x2858BF, alpha: 0.29)
            threads(ctx, right: false)
            threads(ctx, right: true)

            let title = NSMutableAttributedString(attributedString:
                label("Voxlet ", 86, .bold, color(0xF5FAFF), spacing: -2.1))
            title.append(label("Air", 86, .medium, color(0x8DE4FF), spacing: -2.1))
            let left = (1280 - title.size().width - 100) / 2
            let paints = [0x6EFFE1, 0x55EBF7, 0x55C6FF, 0x8A9AFF, 0xC2A4FF]
            for i in 0..<5 {
                let y = [56, 70, 84, 67, 49][i]
                let h = [31, 35, 40, 38, 38][i]
                let bar = CGRect(x: Int(left) + i * 17, y: y, width: 12, height: h)
                ctx.setFillColor(color(paints[i]).cgColor)
                ctx.addPath(CGPath(roundedRect: bar, cornerWidth: 6, cornerHeight: 6, transform: nil))
                ctx.fillPath()
            }
            center(title, x: 690, y: 83)
            let subtitle = russian ? "Диктуй в любое текстовое поле на Mac" : "Dictate into any text field on your Mac"
            center(label(subtitle, 32, .medium, color(0xC3D7EC), spacing: -0.55), y: 162)
        }
        return board.bitmap.cgImage!
    }

    static func keys(_ ctx: CGContext, russian: Bool, pressed: Double) {
        let labels = ["⌃", "⌥", russian ? "Пробел" : "Space"]
        let widths = [66.0, 66.0, 155.0]
        var x = 640 - (widths.reduce(0, +) + 22) / 2
        for i in 0..<3 {
            let rect = CGRect(x: x, y: 530 + 3 * pressed, width: widths[i], height: 56)
            let key = CGPath(roundedRect: rect, cornerWidth: 13, cornerHeight: 13, transform: nil)
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -3), blur: 10 + pressed * 15,
                          color: color(0x48D9FF, 0.09 + 0.72 * pressed).cgColor)
            ctx.setFillColor(color(0x192940).cgColor)
            ctx.addPath(key)
            ctx.fillPath()
            ctx.restoreGState()
            ctx.setFillColor(color(0x65DAFF, pressed * 0.30).cgColor)
            ctx.addPath(key)
            ctx.fillPath()
            ctx.setLineWidth(1.5)
            ctx.setStrokeColor(color(0xBDE7FF, 0.32 + pressed * 0.67).cgColor)
            ctx.addPath(key)
            ctx.strokePath()
            center(label(labels[i], i == 2 ? 24 : 34, .medium, color(0xF1F8FF)),
                   x: rect.midX, y: rect.midY)
            x += rect.width + 11
        }
    }

    static func draft(_ ctx: CGContext, text: String, russian: Bool, caret: Bool) {
        let rect = CGRect(x: 219, y: 285, width: 842, height: 138)
        let card = CGPath(roundedRect: rect, cornerWidth: 30, cornerHeight: 30, transform: nil)
        ctx.setFillColor(color(0x101927).cgColor)
        ctx.addPath(card)
        ctx.fillPath()
        ctx.setStrokeColor(color(0x9FE5FF, 0.45).cgColor)
        ctx.setLineWidth(1.5)
        ctx.addPath(card)
        ctx.strokePath()
        label(russian ? "Черновик сообщения" : "Message draft", 20, .medium, color(0x88DAF2))
            .draw(at: CGPoint(x: 252, y: 307))
        let words = label(text, 28, .medium, color(0xF3F8FF), spacing: -0.4)
        words.draw(at: CGPoint(x: 252, y: 350))
        // The send button stays untouched throughout the demo.
        ctx.setFillColor(color(text.isEmpty ? 0x22334B : 0x2362B7).cgColor)
        ctx.fillEllipse(in: CGRect(x: 982, y: 334, width: 52, height: 52))
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setLineWidth(4)
        ctx.setStrokeColor(color(0xDEF3FF, text.isEmpty ? 0.48 : 1).cgColor)
        ctx.move(to: CGPoint(x: 1008, y: 372))
        ctx.addLine(to: CGPoint(x: 1008, y: 348))
        ctx.move(to: CGPoint(x: 998, y: 358))
        ctx.addLine(to: CGPoint(x: 1008, y: 348))
        ctx.addLine(to: CGPoint(x: 1018, y: 358))
        ctx.strokePath()
        if caret {
            ctx.setFillColor(color(0x7CE3FF).cgColor)
            ctx.fill(CGRect(x: 254 + words.size().width, y: 352, width: 2.5, height: 34))
        }
    }
}
