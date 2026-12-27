import CryptoKit
import Foundation
import MTPKit
import PhoneDisk

// Reads from the first phone found. `mtp-probe` shows a summary without personal file names.
func time<T>(_ label: String, _ body: () async throws -> T) async rethrows -> T {
    let t = Date()
    defer { print("  \(label): \(String(format: "%.2f s", Date().timeIntervalSince(t)))") }
    return try await body()
}

func sha(_ url: URL) throws -> String {
    let f = try FileHandle(forReadingFrom: url)
    var h = SHA256()
    while let d = try f.read(upToCount: 8 << 20), !d.isEmpty { h.update(data: d) }
    return h.finalize().map { String(format: "%02x", $0) }.joined()
}

/// `write [size…]`: copies files there and back inside a folder it creates and removes. Touches nothing else.
func writeTest(_ s: MTPSession, _ storage: UInt32, sizes: [Int]) async throws {
    let name = "ConnectAndroidMac-test"
    guard try await !s.list(storage: storage, parent: 0).contains(where: { $0.name == name }) else {
        print("There is already a \(name) folder on the phone: not touching it"); return
    }
    let folder = try await s.createFolder(name: name, storage: storage, parent: 0)
    let local = FileManager.default.temporaryDirectory.appendingPathComponent("probe-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: local, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: local) }
    do {
        for size in sizes {
            let a = local.appendingPathComponent("a"), b = local.appendingPathComponent("b")
            FileManager.default.createFile(atPath: a.path, contents: nil)
            let f = try FileHandle(forWritingTo: a)
            var left = size, block = Data(count: 8 << 20)
            while left > 0 {
                block.withUnsafeMutableBytes { arc4random_buf($0.baseAddress!, $0.count) }
                try f.write(contentsOf: block.prefix(left))
                left -= min(left, block.count)
            }
            try f.close()
            var t = Date()
            let h = try await s.upload(a, name: "prueba ñ \(size).bin", storage: storage, parent: folder)
            let up = Double(size) / 1e6 / Date().timeIntervalSince(t)
            try await s.rename(h, to: "otra 📷 \(size).bin")
            let o = try await s.list(storage: storage, parent: folder).first { $0.id == h }!
            t = Date()
            try await s.download(o, to: b)
            let down = Double(size) / 1e6 / Date().timeIntervalSince(t)
            let same = try sha(a) == sha(b)
            print(same && o.name == "otra 📷 \(size).bin" && o.size == UInt64(size) ? "OK  " : "BAD ", size, "bytes, up", Int(up), "MB/s, down", Int(down), "MB/s")
            try await s.delete(h)
            try FileManager.default.removeItem(at: a)
            try FileManager.default.removeItem(at: b)
        }
    } catch { print("FAILED", error) }
    try await s.delete(folder)
    print("Folder removed:", try await !s.list(storage: storage, parent: 0).contains { $0.name == name })
}

// `serve NAME`: a made-up phone as a disk server, printing its address. `disk NAME`: also mounts it.
if CommandLine.arguments.count > 2, ["serve", "disk"].contains(CommandLine.arguments[1]) {
    setvbuf(stdout, nil, _IOLBF, 0)
    let s = try MTPSession(transport: SimulatedPhone())
    let disk = PhoneDisk(session: s, storages: try await s.storages(), name: CommandLine.arguments[2])
    if CommandLine.arguments[1] == "serve" { try await disk.server.start(); print(disk.server.url!.absoluteString) }
    else { let t = Date(); print(try await disk.mount(), String(format: "%.2f s", Date().timeIntervalSince(t))) }
    try await Task.sleep(for: .seconds(110))
    disk.unmount()
    exit(0)
}

do {
    let phones = USBRegistry.phones()
    print("USB:", phones.map { "\($0.name) \($0.mode)" })
    guard let phone = phones.first, case .transfer(let id) = phone.mode else { print("No phone in transfer mode"); exit(1) }
    let s = try await time("open") { try await MTPSession.open(interfaceID: id) }
    print("Model:", s.info.manufacturer, s.info.model, "·", s.info.vendorExtension)
    print("Operations:", s.info.operations.sorted().map { String($0, radix: 16) }.joined(separator: " "))
    print("Battery:", await s.battery() ?? -1)
    let storages = try await s.storages()
    for st in storages { print("Storage:", st.name, st.capacity / 1_000_000_000, "GB, free", st.free / 1_000_000_000, "GB") }
    // `phonedisk SECONDS`: the real phone as a disk.
    if let i = CommandLine.arguments.firstIndex(of: "phonedisk") {
        setvbuf(stdout, nil, _IOLBF, 0)
        let disk = PhoneDisk(session: s, storages: storages, name: "Prueba ConnectAndroidMac")
        print("MOUNTED", try await disk.mount())
        try await Task.sleep(for: .seconds(Int(CommandLine.arguments[i + 1])!))
        disk.unmount()
        await s.close()
        exit(0)
    }
    if CommandLine.arguments.contains("bench"), let st = storages.first {
        let dcim = try await s.list(storage: st.id, parent: 0).first { $0.name == "DCIM" }!
        let cam = try await s.list(storage: st.id, parent: dcim.id).first { $0.name == "Camera" }!
        let hs = try await time("handles") { try await s.handles(storage: st.id, parent: cam.id) }
        for round in 1...2 {
            print("round", round)
            for p: UInt32 in [0xDC07, 0xDC02, 0xDC04, 0xDC09, 0xDC0B, 0xFFFF_FFFF] {
                _ = try await time("prop \(String(p, radix: 16))") { try await s.rawPropList(parent: cam.id, property: p) }
            }
        }
        _ = try await time("200 objectInfo") { for h in hs.prefix(200) { _ = try await s.object(h) } }
        _ = try await time("200 objectInfo again") { for h in hs.prefix(200) { _ = try await s.object(h) } }
        await s.close()
        exit(0)
    }
    if let i = CommandLine.arguments.firstIndex(of: "write"), let st = storages.first {
        try await writeTest(s, st.id, sizes: CommandLine.arguments[(i + 1)...].compactMap { Int($0) })
        await s.close()
        exit(0)
    }
    if let st = storages.first {
        let root = try await time("root") { try await s.list(storage: st.id, parent: 0) }
        print("Root items:", root.count)
        if let dcim = root.first(where: { $0.name == "DCIM" }) {
            let folders = try await s.list(storage: st.id, parent: dcim.id)
            for f in folders where f.isFolder {
                let files = try await time("list") { try await s.list(storage: st.id, parent: f.id) }
                print("DCIM/\(f.name):", files.count, "items,", files.reduce(0) { $0 + $1.size } / 1_000_000, "MB, dated", files.filter { $0.modified != nil }.count)
                if f.name == "Camera" {
                    for ext in ["jpg", "heic", "mp4"] {
                        if let o = files.last(where: { $0.name.lowercased().hasSuffix(ext) }) {
                            do { let t = try await time("thumb \(ext)") { try await s.thumbnail(o.id) }; print("   \(t.count) bytes") }
                            catch { print("   thumb \(ext):", error) }
                        }
                    }
                    if let big = files.filter({ $0.size < 400_000_000 }).max(by: { $0.size < $1.size }) {
                        let url = FileManager.default.temporaryDirectory.appendingPathComponent("probe-\(UUID().uuidString)")
                        let t = Date()
                        try await s.download(big, to: url)
                        print("Downloaded \(big.size / 1_000_000) MB at", Int(Double(big.size) / 1e6 / Date().timeIntervalSince(t)), "MB/s")
                        try FileManager.default.removeItem(at: url)
                    }
                }
            }
        }
    }
    await s.close()
} catch { print("ERROR", error); exit(1) }
