import AVFoundation
import AppKit
import ImageIO
import UniformTypeIdentifiers
import XCTest
@testable import ConnectAndroidMac
@testable import MTPKit

@MainActor
final class TransferTests: XCTestCase {
    var dir: URL!
    var store: DeviceStore!

    override func setUp() async throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        ImportLog.directory = dir.appendingPathComponent("log")
        store = DeviceStore()
    }
    override func tearDown() async throws { try? FileManager.default.removeItem(at: dir) }

    func wait(_ what: String, _ seconds: Double = 20, _ ok: @escaping () -> Bool) async throws {
        let end = Date().addingTimeInterval(seconds)
        while !ok() {
            guard Date() < end else { return XCTFail("timed out: \(what)") }
            try await Task.sleep(for: .milliseconds(20))
        }
    }
    func connect(_ phone: SimulatedPhone) async throws {
        store.connect(name: "Test") { try MTPSession(transport: phone) }
        try await wait("ready") { [self] in store.isReady && !store.library.isLoading && store.library.items.count == phone.contents.filter { $0.name.hasSuffix("jpg") }.count }
    }
    func listing(_ url: URL) -> [String] { (FileManager.default.enumerator(atPath: url.path)?.allObjects as? [String] ?? []).sorted() }

    func phoneWithPhotos() -> (SimulatedPhone, UInt32) {
        let p = SimulatedPhone()
        let dcim = p.add("DCIM", Data(), folder: true).id, camera = p.add("Camera", Data(), parent: dcim, folder: true).id
        for i in 0..<3 { p.add("\(i).jpg", Data(repeating: UInt8(i), count: 1000 + i), parent: camera, modified: Date(timeIntervalSince1970: 1_700_000_000 + Double(i))) }
        return (p, dcim)
    }

    func testFoldersAreSavedWithEverythingInsideAndNeverOverwrite() async throws {
        let (phone, dcim) = phoneWithPhotos()
        try await connect(phone)
        let folder = PhoneItem(object: phone.contents.first { $0.id == dcim }!, folder: [])
        store.transfers.save([folder], to: dir)
        store.transfers.save([folder], to: dir)
        try await wait("copies") { [self] in store.transfers.jobs.allSatisfy { $0.state == .finished } }
        XCTAssertEqual(listing(dir).filter { $0.hasPrefix("DCIM") },
                       ["DCIM", "DCIM (2)"].flatMap { d in [d, "\(d)/Camera"] + (0..<3).map { "\(d)/Camera/\($0).jpg" } }.sorted())
        XCTAssertEqual(try Data(contentsOf: dir.appendingPathComponent("DCIM/Camera/2.jpg")).count, 1002)
    }

    func testOnlyNewPhotosAreOffered() async throws {
        let (phone, _) = phoneWithPhotos()
        try await connect(phone)
        XCTAssertEqual(store.library.newItems.count, 3)
        let out = dir.appendingPathComponent("out")
        store.transfers.save(Array(store.library.newItems.prefix(2)), to: out)
        try await wait("copy") { [self] in !store.transfers.isBusy }
        XCTAssertEqual(store.library.newItems.map(\.name), ["0.jpg"])
        // The same file again is recognised, not duplicated.
        store.transfers.save(store.library.items, to: out)
        try await wait("copy") { [self] in !store.transfers.isBusy }
        XCTAssertEqual(listing(out), ["0.jpg", "1.jpg", "2.jpg"])
        XCTAssertEqual(store.library.newItems.count, 0)
    }

    func testSendingFilesAndFolders() async throws {
        let (phone, dcim) = phoneWithPhotos()
        try await connect(phone)
        let src = dir.appendingPathComponent("viaje/dentro")
        try FileManager.default.createDirectory(at: src, withIntermediateDirectories: true)
        try Data(count: 6_000_000).write(to: src.appendingPathComponent("a:b.bin")) // ":" is not valid on the phone
        try Data("x".utf8).write(to: dir.appendingPathComponent("camera"))
        store.transfers.send([dir.appendingPathComponent("viaje"), dir.appendingPathComponent("camera")], storage: 1, parent: dcim)
        try await wait("copy") { [self] in !store.transfers.isBusy }
        XCTAssertEqual(store.transfers.jobs.last?.state, .finished)
        let names = Set(phone.contents.map(\.name))
        XCTAssertTrue(names.isSuperset(of: ["viaje", "dentro", "a_b.bin", "camera (2)", "Camera"]), "\(names)")
    }

    func testUnpluggingFailsTheCopyAndItCanBeRetriedLater() async throws {
        let (phone, _) = phoneWithPhotos()
        try await connect(phone)
        phone.unplugAfterReads = 2
        let out = dir.appendingPathComponent("out")
        store.transfers.save(store.library.items, to: out)
        try await wait("failure") { [self] in !store.transfers.isBusy }
        let job = store.transfers.jobs[0]
        XCTAssertTrue(job.canRetry)
        // Another connection, with other handles.
        let again = SimulatedPhone()
        again.add("Something", Data(), folder: true)
        let dcim = again.add("DCIM", Data(), folder: true).id, camera = again.add("Camera", Data(), parent: dcim, folder: true).id
        for i in 0..<3 { again.add("\(i).jpg", Data(repeating: UInt8(i), count: 1000 + i), parent: camera, modified: Date(timeIntervalSince1970: 1_700_000_000 + Double(i))) }
        try await connect(again)
        store.transfers.retry(job)
        try await wait("retry") { [self] in !store.transfers.isBusy }
        XCTAssertEqual(job.state, .finished)
        XCTAssertEqual(listing(out), ["0.jpg", "1.jpg", "2.jpg"])
    }

    // MARK: With a real phone

    /// CONNECTANDROIDMAC_PHONE=1 swift test --filter testRealPhone
    /// Works inside a folder it creates in DCIM and removes; reads nothing else.
    func testRealPhone() async throws {
        guard ProcessInfo.processInfo.environment["CONNECTANDROIDMAC_PHONE"] != nil else { throw XCTSkip("needs a phone") }
        guard case .transfer(let id)? = USBRegistry.phones().first?.mode else { return XCTFail("no phone") }
        store.connect(name: "Real") { try await MTPSession.open(interfaceID: id) }
        try await wait("ready", 30) { [self] in store.isReady }
        let session = store.session!, storage = store.storages[0].id
        let dcim = try await session.list(storage: storage, parent: 0).first { $0.name == "DCIM" }!.id
        let name = "ConnectAndroidMac-test"
        let there = try await session.list(storage: storage, parent: dcim).contains { $0.name == name }
        guard !there else { return XCTFail("\(name) already exists") }
        let folder = try await session.createFolder(name: name, storage: storage, parent: dcim)

        do {
            // A photo taken upright: stored lying down with orientation 6, red half on the sensor's left, which is the top.
            let files = ["turned.jpg", "plain.png", "clip.mp4"].map { dir.appendingPathComponent($0) }
            try Self.writeImage(files[0], .jpeg, orientation: 6)
            try Self.writeImage(files[1], .png, orientation: 1)
            try await Self.writeVideo(files[2])
            store.transfers.send(files, storage: storage, parent: folder)
            try await wait("sent", 60) { [self] in !store.transfers.isBusy }
            XCTAssertEqual(store.transfers.jobs.first?.state, .finished)

            let items = try await session.list(storage: storage, parent: folder).map { PhoneItem(object: $0, folder: ["DCIM", name]) }
            XCTAssertEqual(Set(items.map(\.name)), Set(files.map(\.lastPathComponent)))
            for item in items {
                let thumb = await store.thumbnails.load(item)
                guard let thumb, let cg = thumb.cgImage(forProposedRect: nil, context: nil, hints: nil) else { XCTFail("no thumbnail for \(item.name)"); continue }
                print("thumbnail", item.name, cg.width, cg.height)
                if item.name == "turned.jpg" {
                    XCTAssertGreaterThan(cg.height, cg.width)
                    let top = NSBitmapImageRep(cgImage: cg).colorAt(x: cg.width / 2, y: cg.height / 8)!
                    XCTAssertGreaterThan(top.redComponent, top.blueComponent)
                } else { XCTAssertGreaterThan(cg.width, cg.height) }
            }
            let clip = items.first { $0.kind == .video }!
            let video = PhoneVideo(item: clip, session: session)!
            let duration = try await video.asset.load(.duration).seconds
            XCTAssertEqual(duration, 2, accuracy: 0.2)
            let out = dir.appendingPathComponent("out")
            store.transfers.save(items, to: out)
            try await wait("saved", 60) { [self] in !store.transfers.isBusy }
            for f in files { XCTAssertEqual(try Data(contentsOf: f), try Data(contentsOf: out.appendingPathComponent(f.lastPathComponent))) }
        } catch { XCTFail("\(error)") }
        try await session.delete(folder)
        await session.close()
    }

    static func writeImage(_ url: URL, _ type: UTType, orientation: Int) throws {
        let c = CGContext(data: nil, width: 2000, height: 1500, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        c.setFillColor(red: 1, green: 0, blue: 0, alpha: 1); c.fill(CGRect(x: 0, y: 0, width: 1000, height: 1500))
        c.setFillColor(red: 0, green: 0, blue: 1, alpha: 1); c.fill(CGRect(x: 1000, y: 0, width: 1000, height: 1500))
        let d = CGImageDestinationCreateWithURL(url as CFURL, type.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(d, c.makeImage()!, [kCGImagePropertyOrientation: orientation, kCGImageDestinationEmbedThumbnail: true] as CFDictionary)
        XCTAssertTrue(CGImageDestinationFinalize(d))
    }

    static func writeVideo(_ url: URL) async throws {
        let w = try AVAssetWriter(outputURL: url, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: 640, AVVideoHeightKey: 360])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: nil)
        w.add(input)
        w.startWriting(); w.startSession(atSourceTime: .zero)
        for i in 0..<60 {
            var b: CVPixelBuffer?
            CVPixelBufferCreate(nil, 640, 360, kCVPixelFormatType_32ARGB, nil, &b)
            CVPixelBufferLockBaseAddress(b!, []); memset(CVPixelBufferGetBaseAddress(b!), Int32(i * 4), CVPixelBufferGetDataSize(b!)); CVPixelBufferUnlockBaseAddress(b!, [])
            while !input.isReadyForMoreMediaData { try await Task.sleep(for: .milliseconds(5)) }
            adaptor.append(b!, withPresentationTime: CMTime(value: CMTimeValue(i), timescale: 30))
        }
        input.markAsFinished()
        await w.finishWriting()
    }
}
