import AppKit
import MTPKit

/// `--demo [ready|none|charge|locked|busy]`: a made-up phone, for screenshots and for looking at every state without cables.
enum Demo: String {
    case ready, none, charge, locked, busy

    static let requested: Demo? = {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--demo") else { return nil }
        return (i + 1 < args.count ? Demo(rawValue: args[i + 1]) : nil) ?? .ready
    }()

    /// `--section photos|files` opens the demo there.
    @MainActor static let section: Navigation.Section? = {
        let args = CommandLine.arguments
        guard requested != nil, let i = args.firstIndex(of: "--section"), i + 1 < args.count else { return nil }
        return ["photos": .photos, "files": .files(1)][args[i + 1]]
    }()

    static func phone() -> SimulatedPhone {
        let p = SimulatedPhone()
        p.maker = "Google"; p.model = "Pixel 9"; p.storageName = L("Internal storage")
        func folder(_ name: String, in parent: UInt32 = 0) -> UInt32 { p.add(name, Data(), parent: parent, folder: true, modified: Date()).id }
        let dcim = folder("DCIM"), camera = folder("Camera", in: dcim), shots = folder("Screenshots", in: dcim)
        let pictures = folder("Pictures"), trip = folder("Lisboa", in: pictures)
        let download = folder("Download"), docs = folder("Documents")
        _ = folder("Music"); _ = folder("Movies")
        for i in 0..<64 {
            let date = Date().addingTimeInterval(-Double(i) * 86_400 * 1.3)
            p.add(String(format: "IMG_%04d.jpg", 900 - i), picture(i), parent: i % 9 == 4 ? trip : i % 7 == 6 ? shots : camera, modified: date)
        }
        for (name, size, parent) in [("Boarding pass.pdf", 240_000, download), ("Recipe.pdf", 1_800_000, download), ("Notes.txt", 900, docs), ("Podcast.mp3", 9_000_000, download)] {
            p.add(name, Data(count: size), parent: parent, modified: Date().addingTimeInterval(-Double(size)))
        }
        return p
    }

    /// Little landscapes: sky, sun and hills.
    private static func picture(_ n: Int) -> Data {
        let portrait = n % 5 == 2
        let w = portrait ? 480 : 640, h = portrait ? 640 : 480
        var seed = UInt64(n &* 7919 &+ 13)
        func random() -> CGFloat { seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return CGFloat(seed >> 40) / CGFloat(1 << 24) }
        let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        let hue = random()
        func color(_ h: CGFloat, _ s: CGFloat, _ b: CGFloat) -> CGColor { NSColor(hue: h.truncatingRemainder(dividingBy: 1), saturation: s, brightness: b, alpha: 1).usingColorSpace(.deviceRGB)!.cgColor }
        let sky = CGGradient(colorsSpace: nil, colors: [color(hue + 0.08, 0.30, 0.99), color(hue, 0.60, 0.80)] as CFArray, locations: nil)!
        c.drawLinearGradient(sky, start: CGPoint(x: 0, y: CGFloat(h) * 0.3), end: CGPoint(x: 0, y: h), options: .drawsBeforeStartLocation)
        let r = 25 + random() * 45
        c.setFillColor(color(hue + 0.12, 0.12, 1))
        c.fillEllipse(in: CGRect(x: random() * CGFloat(w) * 0.8, y: CGFloat(h) * (0.5 + random() * 0.25), width: r * 2, height: r * 2))
        for layer in 0..<3 {
            let base = CGFloat(h) * (0.42 - CGFloat(layer) * 0.13), a = random() * 6, f = 0.006 + random() * 0.008
            c.setFillColor(color(hue + 0.35 + CGFloat(layer) * 0.03, 0.45, 0.62 - CGFloat(layer) * 0.16))
            c.move(to: .zero)
            for x in stride(from: 0, through: w, by: 4) { c.addLine(to: CGPoint(x: CGFloat(x), y: base + sin(CGFloat(x) * f + a) * 34 + sin(CGFloat(x) * f * 2.7 + a) * 12)) }
            c.addLine(to: CGPoint(x: w, y: 0))
            c.fillPath()
        }
        return NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .jpeg, properties: [.compressionFactor: 0.8])!
    }
}
