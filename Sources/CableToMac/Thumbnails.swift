import AVFoundation
import AppKit
import CryptoKit
import ImageIO
import MTPKit

func stableHash(_ s: String) -> String {
    SHA256.hash(data: Data(s.utf8)).prefix(12).map { String(format: "%02x", $0) }.joined()
}

/// Thumbnails on demand: the last one asked for goes first, and those scrolled away are dropped.
@MainActor
final class ThumbnailLoader {
    weak var store: DeviceStore?
    private let memory = NSCache<NSString, NSImage>()
    private struct Request { var item: PhoneItem; var token: UUID; var done: CheckedContinuation<NSImage?, Never> }
    private var waiting: [Request] = []
    private var running = 0
    private static let directory = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        .appendingPathComponent(AppInfo.bundleID).appendingPathComponent("thumbnails")

    init() {
        memory.countLimit = 1500
        try? FileManager.default.createDirectory(at: Self.directory, withIntermediateDirectories: true)
    }

    private func key(_ item: PhoneItem) -> String { stableHash((store?.serial ?? "") + item.key) }

    func cached(_ item: PhoneItem) -> NSImage? { memory.object(forKey: key(item) as NSString) }

    func load(_ item: PhoneItem) async -> NSImage? {
        if let image = cached(item) { return image }
        let token = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { c in
                if Task.isCancelled { return c.resume(returning: nil) }
                waiting.append(Request(item: item, token: token, done: c))
                pump()
            }
        } onCancel: {
            Task { @MainActor in
                if let i = self.waiting.firstIndex(where: { $0.token == token }) { self.waiting.remove(at: i).done.resume(returning: nil) }
            }
        }
    }

    func clear() {
        waiting.forEach { $0.done.resume(returning: nil) }
        waiting = []
    }

    private func pump() {
        while running < 3, let r = waiting.popLast() {
            running += 1
            let key = key(r.item), session = store?.session
            Task {
                let image = await Self.make(r.item, session: session, file: Self.directory.appendingPathComponent(key))
                if let image { memory.setObject(image, forKey: key as NSString) }
                running -= 1
                r.done.resume(returning: image)
                pump()
            }
        }
    }

    private nonisolated static func make(_ item: PhoneItem, session: MTPSession?, file: URL) async -> NSImage? {
        if let data = try? Data(contentsOf: file), let image = NSImage(data: data) { return image }
        guard let session else { return nil }
        let made = item.kind == .video ? await video(item, session) : await picture(item, session)
        guard let cg = made else { return nil }
        let rep = NSBitmapImageRep(cgImage: cg)
        try? rep.representation(using: .jpeg, properties: [.compressionFactor: 0.8])?.write(to: file, options: .atomic)
        return NSImage(cgImage: cg, size: .zero)
    }

    private nonisolated static func picture(_ item: PhoneItem, _ session: MTPSession) async -> CGImage? {
        if let data = try? await session.thumbnail(item.id), let source = CGImageSourceCreateWithData(data as CFData, nil),
           let thumb = CGImageSourceCreateImageAtIndex(source, 0, nil), max(thumb.width, thumb.height) >= 300 { // smaller ones look blurred
            // The thumbnail inside a JPEG is as the sensor saw it; how to turn it is only in the photo's header.
            guard ["jpg", "jpeg"].contains(item.fileExtension), session.supports(MTPOperation.getPartialObject64),
                  let head = try? await session.read(item.id, offset: 0, count: 1 << 16) else { return thumb }
            return turn(thumb, like: head)
        }
        guard item.object.size < 60_000_000, let data = try? await whole(item, session) else { return nil }
        return shrink(data, to: 480)
    }

    nonisolated static func whole(_ item: PhoneItem, _ session: MTPSession) async throws -> Data {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        try await session.download(item.object, to: file)
        return try Data(contentsOf: file)
    }

    nonisolated static func shrink(_ data: Data, to size: Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        return CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: size] as CFDictionary)
    }

    nonisolated static func turn(_ thumb: CGImage, like head: Data) -> CGImage {
        let source = CGImageSourceCreateIncremental(nil)
        CGImageSourceUpdateData(source, head as CFData, false)
        guard let p = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let raw = p[kCGImagePropertyOrientation] as? UInt32, raw != 1, let o = CGImagePropertyOrientation(rawValue: raw) else { return thumb }
        // Some phones already hand it turned.
        if raw >= 5, thumb.height > thumb.width { return thumb }
        let turned = CIImage(cgImage: thumb).oriented(o)
        return CIContext().createCGImage(turned, from: turned.extent) ?? thumb
    }

    private nonisolated static func video(_ item: PhoneItem, _ session: MTPSession) async -> CGImage? {
        guard let stream = PhoneVideo(item: item, session: session) else { return nil }
        let generator = AVAssetImageGenerator(asset: stream.asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 480, height: 480)
        generator.requestedTimeToleranceAfter = .positiveInfinity
        generator.requestedTimeToleranceBefore = .positiveInfinity
        let image = try? await generator.image(at: .zero).image
        withExtendedLifetime(stream) {}
        return image
    }
}

/// Lets AVFoundation read a video straight from the phone, only the parts it needs.
/// `tasks` is only touched on `queue`.
final class PhoneVideo: NSObject, AVAssetResourceLoaderDelegate, @unchecked Sendable {
    let asset: AVURLAsset
    private let item: PhoneItem
    private let session: MTPSession
    private let queue = DispatchQueue(label: "phone.video")
    private var tasks: [ObjectIdentifier: Task<Void, Never>] = [:]

    init?(item: PhoneItem, session: MTPSession) {
        guard session.supports(MTPOperation.getPartialObject64), item.object.size > 0 else { return nil }
        self.item = item
        self.session = session
        asset = AVURLAsset(url: URL(string: "phone://video/\(item.id).\(item.fileExtension)")!)
        super.init()
        asset.resourceLoader.setDelegate(self, queue: queue)
    }

    func resourceLoader(_ loader: AVAssetResourceLoader, shouldWaitForLoadingOfRequestedResource request: AVAssetResourceLoadingRequest) -> Bool {
        let size = item.object.size
        if let info = request.contentInformationRequest {
            info.contentType = ["mov": AVFileType.mov, "3gp": .mobile3GPP, "m4v": .m4v][item.fileExtension, default: .mp4].rawValue
            info.contentLength = Int64(size)
            info.isByteRangeAccessSupported = true
        }
        guard let data = request.dataRequest else { request.finishLoading(); return true }
        let start = UInt64(data.requestedOffset)
        let end = data.requestsAllDataToEndOfResource ? size : min(size, start + UInt64(data.requestedLength))
        let handle = item.id, session = session, id = ObjectIdentifier(request)
        tasks[id] = Task { [weak self] in
            var offset = start
            do {
                while offset < end {
                    try Task.checkCancellation()
                    let part = try await session.read(handle, offset: offset, count: Int(min(end - offset, 1 << 20)))
                    guard !part.isEmpty else { break }
                    data.respond(with: part)
                    offset += UInt64(part.count)
                }
                request.finishLoading()
            } catch {
                if !request.isCancelled { request.finishLoading(with: error) }
            }
            self?.queue.async { self?.tasks[id] = nil }
        }
        return true
    }

    func resourceLoader(_ loader: AVAssetResourceLoader, didCancel request: AVAssetResourceLoadingRequest) {
        tasks.removeValue(forKey: ObjectIdentifier(request))?.cancel()
    }
}
