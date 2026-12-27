// Draws Resources/AppIcon.icns: swift scripts/make-icon.swift
import AppKit

func draw(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let c = NSGraphicsContext.current!.cgContext
    c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
    func rect(_ r: NSRect, _ radius: CGFloat) -> NSBezierPath { NSBezierPath(roundedRect: r, xRadius: radius, yRadius: radius) }
    let body = rect(NSRect(x: 100, y: 100, width: 824, height: 824), 186)
    NSGradient(starting: NSColor(red: 0.30, green: 0.68, blue: 1.00, alpha: 1), ending: NSColor(red: 0.05, green: 0.27, blue: 0.75, alpha: 1))!.draw(in: body, angle: -70)
    // Cable coming in from below.
    NSColor.white.withAlphaComponent(0.92).setFill()
    rect(NSRect(x: 494, y: 100, width: 36, height: 130), 0).fill()
    rect(NSRect(x: 452, y: 176, width: 120, height: 92), 22).fill()
    // Phone.
    c.setShadow(offset: CGSize(width: 0, height: -14), blur: 40, color: NSColor.black.withAlphaComponent(0.35).cgColor)
    NSColor(white: 0.10, alpha: 1).setFill()
    rect(NSRect(x: 342, y: 262, width: 340, height: 580), 68).fill()
    c.setShadow(offset: .zero, blur: 0, color: nil)
    let screen = rect(NSRect(x: 360, y: 280, width: 304, height: 544), 52)
    NSGradient(starting: .white, ending: NSColor(red: 0.86, green: 0.93, blue: 1.00, alpha: 1))!.draw(in: screen, angle: -90)
    NSColor(white: 0.10, alpha: 1).setFill()
    NSBezierPath(ovalIn: NSRect(x: 498, y: 774, width: 28, height: 28)).fill()
    // Tick: it is connected.
    let blue = NSColor(red: 0.08, green: 0.47, blue: 0.96, alpha: 1)
    blue.setFill()
    NSBezierPath(ovalIn: NSRect(x: 412, y: 440, width: 200, height: 200)).fill()
    let tick = NSBezierPath()
    tick.move(to: NSPoint(x: 462, y: 540)); tick.line(to: NSPoint(x: 498, y: 502)); tick.line(to: NSPoint(x: 564, y: 578))
    tick.lineWidth = 28; tick.lineCapStyle = .round; tick.lineJoinStyle = .round
    NSColor.white.setStroke(); tick.stroke()
    return rep.representation(using: .png, properties: [:])!
}

let set = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: set, withIntermediateDirectories: true)
for s in [16, 32, 128, 256, 512] {
    try draw(s).write(to: set.appendingPathComponent("icon_\(s)x\(s).png"))
    try draw(s * 2).write(to: set.appendingPathComponent("icon_\(s)x\(s)@2x.png"))
}
let p = try Process.run(URL(fileURLWithPath: "/usr/bin/iconutil"), arguments: ["-c", "icns", set.path, "-o", "Resources/AppIcon.icns"])
p.waitUntilExit()
try FileManager.default.removeItem(at: set)
