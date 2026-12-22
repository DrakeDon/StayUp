import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for side in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = side * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)!
        let context = NSGraphicsContext.current!.cgContext
        context.scaleBy(x: CGFloat(pixels)/1024, y: CGFloat(pixels)/1024)
        let tile = NSBezierPath(roundedRect: NSRect(x: 96, y: 96, width: 832, height: 832),
                                xRadius: 186, yRadius: 186)
        NSColor.black.withAlphaComponent(0.25).setFill()
        let shadow = NSShadow()
        shadow.shadowBlurRadius = 25
        shadow.shadowOffset = NSSize(width: 0, height: -16)
        shadow.set()
        tile.fill()
        NSShadow().set()
        tile.addClip()
        NSGradient(colors: [
            NSColor(srgbRed: 1, green: 0.47, blue: 0.33, alpha: 1),
            NSColor(srgbRed: 0.52, green: 0.28, blue: 0.57, alpha: 1),
            NSColor(srgbRed: 0.11, green: 0.13, blue: 0.33, alpha: 1)
        ])!.draw(in: tile, angle: 90)
        NSColor(srgbRed: 1, green: 0.88, blue: 0.59, alpha: 1).setFill()
        NSBezierPath(ovalIn: NSRect(x: 306, y: 294, width: 412, height: 412)).fill()
        let ridge = NSBezierPath()
        ridge.move(to: NSPoint(x: 96, y: 535))
        for (x,y) in [(320,408),(512,525),(715,403),(928,542),(928,96),(96,96)] {
            ridge.line(to: NSPoint(x: x, y: y))
        }
        NSColor(srgbRed: 0.09, green: 0.11, blue: 0.26, alpha: 1).setFill()
        ridge.fill()
        let star = NSBezierPath()
        star.move(to: NSPoint(x: 512, y: 219))
        star.line(to: NSPoint(x: 512, y: 387))
        star.move(to: NSPoint(x: 442, y: 320))
        star.line(to: NSPoint(x: 512, y: 390))
        star.line(to: NSPoint(x: 582, y: 320))
        star.lineCapStyle = .round
        star.lineJoinStyle = .round
        star.lineWidth = 38
        NSColor.white.setStroke()
        star.stroke()
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 1 ? "" : "@2x"
        let file = folder.appendingPathComponent("icon_\(side)x\(side)\(suffix).png")
        try bitmap.representation(using: .png, properties: [:])!.write(to: file)
    }
}
