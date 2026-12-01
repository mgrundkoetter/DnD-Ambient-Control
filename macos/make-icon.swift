// Renders the app icon: swift make-icon.swift <out.iconset>

import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func render(_ px: Int) -> Data {
    let s = CGFloat(px)
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let ctx = NSGraphicsContext.current!.cgContext

    // Squircle tile with the macOS icon margin
    let inset = s * 0.1
    let tile = CGRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let path = CGPath(roundedRect: tile, cornerWidth: tile.width * 0.225, cornerHeight: tile.width * 0.225, transform: nil)
    ctx.addPath(path)
    ctx.clip()
    ctx.setFillColor(CGColor(red: 0.12, green: 0.10, blue: 0.085, alpha: 1))
    ctx.fill(tile)

    // Three overlapping coloured glows, like the lamps' beams
    let space = CGColorSpaceCreateDeviceRGB()
    let glows: [(CGFloat, CGFloat, CGColor)] = [
        (0.38, 0.58, CGColor(red: 1.0, green: 0.42, blue: 0.12, alpha: 0.95)),
        (0.62, 0.58, CGColor(red: 0.55, green: 0.25, blue: 1.0, alpha: 0.9)),
        (0.50, 0.38, CGColor(red: 0.85, green: 0.64, blue: 0.25, alpha: 0.95)),
    ]
    ctx.setBlendMode(.screen)
    for (x, y, color) in glows {
        let center = CGPoint(x: s * x, y: s * y)
        let clear = color.copy(alpha: 0)!
        let gradient = CGGradient(colorsSpace: space, colors: [color, clear] as CFArray, locations: [0, 1])!
        ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center,
                               endRadius: s * 0.3, options: [])
    }

    // Lamp ring
    ctx.setBlendMode(.normal)
    ctx.setStrokeColor(CGColor(red: 0.94, green: 0.90, blue: 0.85, alpha: 0.9))
    ctx.setLineWidth(s * 0.03)
    ctx.strokeEllipse(in: CGRect(x: s * 0.3, y: s * 0.3, width: s * 0.4, height: s * 0.4))

    NSGraphicsContext.current = nil
    return rep.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try render(base).write(to: out.appendingPathComponent("icon_\(base)x\(base).png"))
    try render(base * 2).write(to: out.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
