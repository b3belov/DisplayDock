// Render the Finder icon at each density. The menu bar uses a separate
// monochrome template that follows the system appearance.
import AppKit

let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)

func drawIcon(_ pixels: Int) throws -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32)!
    let graphics = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = graphics
    let scale = CGFloat(pixels) / 1024
    graphics.cgContext.scaleBy(x: scale, y: scale)
    func color(_ rgb: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
                blue: CGFloat(rgb & 255) / 255, alpha: 1)
    }
    func shape(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ radius: CGFloat) -> NSBezierPath {
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: radius, yRadius: radius)
    }
    let tile = shape(100, 100, 824, 824, 185)
    NSGradient(colors: [color(0x4EBDED), color(0x176FE4), color(0x1939A6)])!
        .draw(in: tile, angle: -65)
    NSColor.white.withAlphaComponent(0.23).setStroke()
    tile.lineWidth = 5
    tile.stroke()

    let bezel = shape(201, 365, 622, 397, 66)
    let stand = shape(460, 278, 104, 120, 16)
    let foot = shape(363, 254, 298, 42, 21)
    let shell = NSGradient(starting: .white, ending: color(0xC9DEFC))!
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = color(0x051F6A).withAlphaComponent(0.40)
    shadow.shadowOffset = NSSize(width: 0, height: -14 * scale)
    shadow.shadowBlurRadius = 18 * scale
    shadow.set()
    shell.draw(in: stand, angle: -90)
    shell.draw(in: foot, angle: -90)
    shell.draw(in: bezel, angle: -90)
    NSGraphicsContext.restoreGraphicsState()

    let glass = shape(237, 401, 550, 325, 34)
    NSGradient(colors: [color(0x101E4A), color(0x123D8F), color(0x21BFEA)])!
        .draw(in: glass, angle: -30)
    NSGraphicsContext.saveGraphicsState()
    glass.addClip()
    let wave = NSBezierPath()
    wave.move(to: NSPoint(x: 230, y: 370))
    wave.curve(to: NSPoint(x: 800, y: 660), controlPoint1: NSPoint(x: 540, y: 700),
               controlPoint2: NSPoint(x: 602, y: 413))
    wave.line(to: NSPoint(x: 800, y: 370))
    wave.close()
    NSGradient(starting: color(0x226BEB), ending: color(0x61E8F4))!.draw(in: wave, angle: 25)
    NSGraphicsContext.restoreGraphicsState()
    NSColor.white.setFill()
    shape(271, 442, 58, 243, 29).fill()
    if pixels >= 64 {
        color(0x2153AC).setFill()
        for y in [477, 546, 615] { shape(283, CGFloat(y), 34, 34, 10).fill() }
    }
    return rep.representation(using: .png, properties: [:])!
}

for size in [16, 32, 128, 256, 512] {
    for density in 1...2 {
        let name = "icon_\(size)x\(size)\(density == 2 ? "@2x" : "").png"
        try drawIcon(size * density).write(to: directory.appendingPathComponent(name))
    }
}
