// Draws the SysPulse app icon and writes Resources/AppIcon.icns.
// Run from the repo root:  swift scripts/make-icon.swift
import AppKit

func render(size: CGFloat) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = size / 1024

    // macOS icon grid: 824pt rounded square centred in 1024.
    let tile = NSRect(x: 100 * s, y: 100 * s, width: 824 * s, height: 824 * s)
    let shape = NSBezierPath(roundedRect: tile, xRadius: 185 * s, yRadius: 185 * s)
    NSGraphicsContext.current?.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.35)
    shadow.shadowBlurRadius = 24 * s
    shadow.shadowOffset = NSSize(width: 0, height: -10 * s)
    shadow.set()
    NSGradient(colors: [NSColor(red: 0.07, green: 0.11, blue: 0.22, alpha: 1),
                        NSColor(red: 0.03, green: 0.05, blue: 0.10, alpha: 1)])!
        .draw(in: shape, angle: -90)
    NSGraphicsContext.current?.restoreGraphicsState()

    // Faint grid lines, like a chart.
    NSColor.white.withAlphaComponent(0.07).setStroke()
    for i in 1...3 {
        let y = tile.minY + tile.height * CGFloat(i) / 4
        let line = NSBezierPath()
        line.move(to: NSPoint(x: tile.minX + 70 * s, y: y))
        line.line(to: NSPoint(x: tile.maxX - 70 * s, y: y))
        line.lineWidth = 6 * s
        line.stroke()
    }

    // Pulse line.
    let pts: [(CGFloat, CGFloat)] = [(160, 500), (360, 500), (420, 620), (500, 300), (580, 760), (650, 440), (700, 520), (864, 520)]
    let pulse = NSBezierPath()
    pulse.move(to: NSPoint(x: pts[0].0 * s, y: pts[0].1 * s))
    for p in pts.dropFirst() { pulse.line(to: NSPoint(x: p.0 * s, y: p.1 * s)) }
    pulse.lineWidth = 46 * s
    pulse.lineJoinStyle = .round
    pulse.lineCapStyle = .round
    NSGraphicsContext.current?.saveGraphicsState()
    let glow = NSShadow()
    glow.shadowColor = NSColor(red: 0.25, green: 0.85, blue: 1, alpha: 0.9)
    glow.shadowBlurRadius = 40 * s
    glow.set()
    shape.addClip()
    NSColor(red: 0.30, green: 0.88, blue: 1.0, alpha: 1).setStroke()
    pulse.stroke()
    NSGraphicsContext.current?.restoreGraphicsState()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let fm = FileManager.default
let iconset = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("AppIcon.iconset")
try? fm.removeItem(at: iconset)
try! fm.createDirectory(at: iconset, withIntermediateDirectories: true)
for base in [16, 32, 128, 256, 512] {
    try! render(size: CGFloat(base)).write(to: iconset.appendingPathComponent("icon_\(base)x\(base).png"))
    try! render(size: CGFloat(base * 2)).write(to: iconset.appendingPathComponent("icon_\(base)x\(base)@2x.png"))
}
let task = Process()
task.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", "Resources/AppIcon.icns"]
try! task.run()
task.waitUntilExit()
print(task.terminationStatus == 0 ? "Wrote Resources/AppIcon.icns" : "iconutil failed")
