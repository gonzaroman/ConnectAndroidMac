// Draws docs/social-preview.png, the picture GitHub and social networks show: swift scripts/make-social.swift
import AppKit
let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1280, pixelsHigh: 640, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSGradient(starting: NSColor(red: 0.30, green: 0.68, blue: 1, alpha: 1), ending: NSColor(red: 0.05, green: 0.27, blue: 0.75, alpha: 1))!.draw(in: NSRect(x: 0, y: 0, width: 1280, height: 640), angle: -60)
NSColor.white.setFill()
func text(_ s: String, _ size: CGFloat, _ weight: NSFont.Weight, _ y: CGFloat, _ height: CGFloat) {
    (s as NSString).draw(in: NSRect(x: 60, y: y, width: 500, height: height), withAttributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: NSColor.white])
}
text("ConnectAndroidMac", 28, .semibold, 490, 40)
text("Connect Android\nto your Mac", 58, .bold, 310, 150)
text("Photos, files and a disk in Finder.\nJust a USB cable.", 26, .medium, 200, 76)
text("Free and open source · macOS 14+", 22, .regular, 120, 32)
let shadow = NSShadow(); shadow.shadowBlurRadius = 40; shadow.shadowOffset = NSSize(width: 0, height: -14); shadow.shadowColor = .black.withAlphaComponent(0.4); shadow.set()
let shot = NSImage(contentsOfFile: "docs/screenshots/connect-android-to-mac.png")!, r = shot.representations[0]
let h = 520.0
shot.draw(in: NSRect(x: 580, y: 60, width: h * Double(r.pixelsWide) / Double(r.pixelsHigh), height: h))
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: "docs/social-preview.png"))
