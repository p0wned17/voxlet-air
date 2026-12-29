import AppKit

// Draw every icon size from a V-shaped waveform, with no external artwork.
let destination = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let space = CGColorSpace(name: CGColorSpace.sRGB)!

func rgb(_ value: Int, alpha: CGFloat = 1) -> CGColor {
    let c = [16, 8, 0].map { CGFloat((value >> $0) & 255) / 255 }
    return CGColor(colorSpace: space, components: c + [alpha])!
}

func gradient(_ colors: [Int]) -> CGGradient {
    CGGradient(colorsSpace: space, colors: colors.map { rgb($0) } as CFArray, locations: nil)!
}

func render(_ pixels: Int) -> Data {
    let ctx = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
        space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    let scale = CGFloat(pixels) / 1024
    ctx.scaleBy(x: scale, y: scale)
    let center = CGPoint(x: 512, y: 512)
    let rounded = CGPath(
        roundedRect: CGRect(x: 91, y: 91, width: 842, height: 842),
        cornerWidth: 201, cornerHeight: 201, transform: nil
    )
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -15 * scale), blur: 20 * scale, color: rgb(0x000B25, alpha: 0.32))
    ctx.setFillColor(rgb(0x071325))
    ctx.addPath(rounded)
    ctx.fillPath()
    ctx.restoreGState()
    ctx.addPath(rounded)
    ctx.clip()
    ctx.drawLinearGradient(
        gradient([0x122F43, 0x091427, 0x0C0D20, 0x1B1745]), start: CGPoint(x: 360, y: 930),
        end: CGPoint(x: 665, y: 92), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
    )

    func glow(_ point: CGPoint, _ radius: CGFloat, _ color: Int, _ alpha: CGFloat) {
        let grad = CGGradient(colorsSpace: space,
                              colors: [rgb(color, alpha: alpha), rgb(color, alpha: 0)] as CFArray,
                              locations: nil)!
        ctx.drawRadialGradient(grad, startCenter: point, startRadius: 0,
                               endCenter: point, endRadius: radius, options: [])
    }
    glow(CGPoint(x: 187, y: 735), 415, 0x12EBC3, 0.27)
    glow(CGPoint(x: 851, y: 535), 528, 0x6734FF, 0.37)
    glow(CGPoint(x: 494, y: 282), 350, 0x0A88FF, 0.27)
    glow(center, 470, 0x001526, 0.27)
    ctx.setLineWidth(6)
    ctx.setStrokeColor(rgb(0xD5F9FF, alpha: 0.36))
    ctx.addPath(rounded)
    ctx.strokePath()

    // The asymmetric tips keep the mark legible on a 16-point menu or Finder icon.
    let starts = [687, 576, 464, 600, 736]
    let ends = [557, 416, 282, 416, 557]
    let colors = [0x61FFCE, 0x52EDE6, 0x5DD2FF, 0x818AFF, 0xB99BFF]
    for i in 0..<5 {
        let x = 512 + CGFloat(i - 2) * 119
        let width: CGFloat = pixels <= 32 ? 88 : 81
        let rect = CGRect(x: x - width / 2, y: CGFloat(ends[i]) - width / 2,
                          width: width, height: CGFloat(starts[i] - ends[i]) + width)
        let path = CGPath(roundedRect: rect, cornerWidth: width / 2, cornerHeight: width / 2, transform: nil)
        ctx.saveGState()
        ctx.setShadow(offset: .zero, blur: 52 * scale, color: rgb(colors[i], alpha: 0.55))
        ctx.addPath(path)
        ctx.setFillColor(rgb(colors[i]))
        ctx.fillPath()
        ctx.restoreGState()
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        let upper = [0xBDFFF6, 0x98FFF6, 0x86F8FF, 0x89DCFF, 0xDFC2FF][i]
        let lower = [0x32F5CB, 0x27DAD8, 0x44AFFF, 0x7364FF, 0x906AFF][i]
        ctx.drawLinearGradient(gradient([upper, colors[i], lower]),
                               start: CGPoint(x: rect.minX, y: rect.maxY),
                               end: CGPoint(x: rect.maxX, y: rect.minY), options: [])
        ctx.addPath(path)
        ctx.setLineWidth(4)
        ctx.setStrokeColor(rgb(0xFFFFFF, alpha: 0.39))
        ctx.strokePath()
        ctx.restoreGState()
    }
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    return rep.representation(using: .png, properties: [:])!
}

for points in [16, 32, 128, 256, 512] {
    for factor in [1, 2] {
        let suffix = factor == 1 ? "" : "@2x"
        let name = "icon_\(points)x\(points)\(suffix).png"
        try render(points * factor).write(to: destination.appendingPathComponent(name))
    }
}
