import AppKit
import MTPKit
import Observation

@MainActor @Observable
final class TransferJob: Identifiable {
    enum State: Equatable { case waiting, running, finished, failed(String), cancelled }
    enum Direction { case toMac, toPhone }
    let id = UUID()
    let title: String
    let direction: Direction
    fileprivate(set) var state: State = .waiting
    fileprivate(set) var total: UInt64 = 0
    fileprivate(set) var done: UInt64 = 0
    /// Where the copies ended up on the Mac.
    fileprivate(set) var result: [URL] = []

    @ObservationIgnored fileprivate var downloads: [(item: PhoneItem, folder: URL, exact: Bool)] = []
    @ObservationIgnored fileprivate var uploads: [URL] = []
    @ObservationIgnored fileprivate var target: (storage: UInt32, parent: UInt32) = (0, 0)
    @ObservationIgnored fileprivate var retryable = true
    @ObservationIgnored fileprivate var completion: ((String?) -> Void)?
    /// Handles belong to a connection; after another one the items have to be looked up again.
    @ObservationIgnored fileprivate var session: MTPSession?

    init(title: String, direction: Direction) { self.title = title; self.direction = direction }

    var fraction: Double { state == .finished ? 1 : total == 0 ? 0 : min(1, Double(done) / Double(total)) }
    var isOver: Bool { state != .waiting && state != .running }
    var canRetry: Bool { if case .failed = state { return retryable }; return false }
}

/// Copies one job at a time, in both directions.
@MainActor @Observable
final class TransferQueue {
    private(set) var jobs: [TransferJob] = []
    fileprivate(set) var speed: Double = 0
    @ObservationIgnored weak var store: DeviceStore?
    @ObservationIgnored private var current: Task<Void, Never>?
    @ObservationIgnored private var activity: NSObjectProtocol?

    var isBusy: Bool { jobs.contains { !$0.isOver } }

    // MARK: Adding work

    /// Copies photos to the import folder, in a subfolder per month, and remembers them.
    func importPhotos(_ items: [PhoneItem]) {
        guard let store, !items.isEmpty else { return }
        let base = Settings.photoFolder.appendingPathComponent(safeName(store.name))
        let month = DateFormatter()
        month.locale = Locale(identifier: "en_US_POSIX")
        month.dateFormat = "yyyy-MM"
        let job = TransferJob(title: items.count == 1 ? items[0].name : L("%d photos and videos", items.count), direction: .toMac)
        job.downloads = items.map { ($0, base.appendingPathComponent($0.date.map(month.string) ?? "0000"), false) }
        add(job)
    }

    func save(_ items: [PhoneItem], to folder: URL) {
        guard !items.isEmpty else { return }
        let job = TransferJob(title: items.count == 1 ? items[0].name : L("%d items", items.count), direction: .toMac)
        job.downloads = items.map { ($0, folder, false) }
        add(job)
    }

    /// For drags to Finder, which has already chosen the name.
    func save(_ item: PhoneItem, exactly url: URL, completion: @escaping (String?) -> Void) {
        let job = TransferJob(title: item.name, direction: .toMac)
        job.downloads = [(item, url, true)]
        job.completion = completion
        job.retryable = false
        add(job)
    }

    func send(_ urls: [URL], storage: UInt32, parent: UInt32) {
        guard !urls.isEmpty else { return }
        let job = TransferJob(title: urls.count == 1 ? urls[0].lastPathComponent : L("%d items", urls.count), direction: .toPhone)
        job.uploads = urls
        job.target = (storage, parent)
        add(job)
    }

    private func add(_ job: TransferJob) {
        guard let session = store?.session else {
            job.completion?(MTPError.disconnected.message)
            return
        }
        job.session = session
        jobs.append(job)
        pump()
    }

    // MARK: Control

    func cancel(_ job: TransferJob) {
        if job.state == .running { current?.cancel() } else if job.state == .waiting { finish(job, .cancelled) }
    }
    func cancelAll() { jobs.filter { !$0.isOver }.reversed().forEach(cancel) }

    func retry(_ job: TransferJob) {
        guard job.canRetry, store?.isReady == true else { return }
        job.state = .waiting
        job.done = 0
        jobs.removeAll { $0 === job }
        jobs.append(job)
        pump()
    }

    func dismiss(_ job: TransferJob) { jobs.removeAll { $0 === job && $0.isOver } }

    func phoneDisconnected() {
        for job in jobs where job.state == .waiting { finish(job, .failed(MTPError.disconnected.message)) }
        current?.cancel()
    }

    private func pump() {
        guard current == nil, let job = jobs.first(where: { $0.state == .waiting }) else {
            if current == nil, let activity { ProcessInfo.processInfo.endActivity(activity); self.activity = nil }
            return
        }
        if activity == nil {
            activity = ProcessInfo.processInfo.beginActivity(options: [.userInitiated, .idleSystemSleepDisabled], reason: "Copying")
        }
        job.state = .running
        current = Task {
            do {
                try await run(job)
                finish(job, .finished)
            } catch is CancellationError {
                finish(job, store?.session == nil || store?.session !== job.session ? .failed(MTPError.disconnected.message) : .cancelled)
            } catch {
                finish(job, .failed(describe(error)))
                store?.report(error)
            }
            current = nil
            speed = 0
            pump()
        }
    }

    private func finish(_ job: TransferJob, _ state: TransferJob.State) {
        job.state = state
        if job.direction == .toPhone { store?.contentsChanged() }
        switch state {
        case .failed(let message): job.completion?(message)
        case .cancelled: job.completion?(L("Cancelled"))
        default: job.completion?(nil)
        }
        job.completion = nil
        if state == .cancelled { dismiss(job) }
        if state == .finished {
            Task { try? await Task.sleep(for: .seconds(8)); dismiss(job) }
        }
    }

    private func run(_ job: TransferJob) async throws {
        guard let store, let session = store.session else { throw MTPError.disconnected }
        let sameSession = job.session === session
        job.session = session
        if job.direction == .toMac { try await download(job, session, store, sameSession) }
        else {
            guard sameSession else { job.retryable = false; throw MTPError.response(MTPResponse.invalidObjectHandle) }
            try await upload(job, session)
        }
    }

    // MARK: To the Mac

    private func download(_ job: TransferJob, _ session: MTPSession, _ store: DeviceStore, _ sameSession: Bool) async throws {
        // Folders become the list of their files, so that the total is known.
        var plan: [(item: PhoneItem, folder: URL, exact: Bool, top: Int)] = []
        for (index, entry) in job.downloads.enumerated() {
            let item = sameSession ? entry.item : try await store.resolve(entry.item)
            if item.object.isFolder {
                let root = entry.exact ? entry.folder
                    : entry.folder.appendingPathComponent(freeName(safeName(item.name)) { exists(entry.folder.appendingPathComponent($0)) })
                try await expand(item, into: root, session) { plan.append(($0, $1, false, index)) }
            } else {
                plan.append((item, entry.folder, entry.exact, index))
            }
        }
        job.total = plan.reduce(0) { $0 + $1.item.object.size }
        if let first = plan.first {
            var place = first.folder
            while !exists(place), place.path != "/" { place.deleteLastPathComponent() }
            let free = try? place.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
            if let free, free > 0, UInt64(free) < job.total { job.retryable = false; throw Problem(L("There is not enough space on the Mac: %@ needed.", job.total.asSize)) }
        }

        var failures: [(index: Int, message: String)] = []
        var saved: [PhoneItem] = []
        defer { if !saved.isEmpty { store.library.markImported(saved) } }
        let meter = Meter(job: job, queue: self)
        for entry in plan {
            try Task.checkCancellation()
            let size = entry.item.object.size
            do {
                var url = entry.folder
                if !entry.exact {
                    try FileManager.default.createDirectory(at: entry.folder, withIntermediateDirectories: true)
                    let name = safeName(entry.item.name)
                    url = entry.folder.appendingPathComponent(name)
                    if isSame(url, entry.item) { // already there from another time
                        meter.finished(size); saved.append(entry.item); job.result.append(url)
                        continue
                    }
                    url = entry.folder.appendingPathComponent(freeName(name) { exists(entry.folder.appendingPathComponent($0)) })
                }
                try await session.download(entry.item.object, to: url) { meter.update($0) }
                saved.append(entry.item)
                job.result.append(url)
            } catch let error where !(error is CancellationError) && (error as? MTPError)?.isFatal != true {
                failures.append((entry.top, describe(error))) // skip this one and go on
            }
            meter.finished(size)
        }
        if let first = failures.first {
            let failed = Set(failures.map(\.index))
            job.downloads = job.downloads.enumerated().filter { failed.contains($0.offset) }.map(\.element)
            throw Problem(plan.count == 1 ? first.message : L("%d of %d could not be copied. %@", failures.count, plan.count, first.message))
        }
    }

    private func expand(_ folder: PhoneItem, into url: URL, _ session: MTPSession, _ add: (PhoneItem, URL) -> Void) async throws {
        try Task.checkCancellation()
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        for o in try await session.list(storage: folder.object.storage, parent: folder.id) {
            let item = PhoneItem(object: o, folder: folder.path)
            if o.isFolder { try await expand(item, into: url.appendingPathComponent(safeName(o.name)), session, add) } else { add(item, url) }
        }
    }

    private func exists(_ url: URL) -> Bool { FileManager.default.fileExists(atPath: url.path) }

    private func isSame(_ url: URL, _ item: PhoneItem) -> Bool {
        guard let a = try? FileManager.default.attributesOfItem(atPath: url.path), (a[.size] as? NSNumber)?.uint64Value == item.object.size,
              let there = a[.modificationDate] as? Date, let date = item.date else { return false }
        return abs(there.timeIntervalSince(date)) < 2
    }

    // MARK: To the phone

    private func upload(_ job: TransferJob, _ session: MTPSession) async throws {
        func size(_ url: URL) -> UInt64 { UInt64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        func isFolder(_ url: URL) -> Bool { (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false }
        func contents(_ url: URL) throws -> [URL] {
            try FileManager.default.contentsOfDirectory(at: url, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey, .isSymbolicLinkKey], options: .skipsHiddenFiles)
                .filter { (try? $0.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true }
        }
        func weigh(_ url: URL) throws -> UInt64 { isFolder(url) ? try contents(url).reduce(0) { try $0 + weigh($1) } : size(url) }
        job.total = try job.uploads.reduce(0) { try $0 + weigh($1) }
        if let free = store?.storages.first(where: { $0.id == job.target.storage })?.free, free < job.total {
            job.retryable = false
            throw Problem(L("There is no space left on the phone."))
        }

        let meter = Meter(job: job, queue: self)
        func send(_ url: URL, _ parent: UInt32, _ taken: Set<String>) async throws {
            try Task.checkCancellation()
            // Android's storage does not tell capitals apart, nor accept some characters.
            let clean = String(url.lastPathComponent.precomposedStringWithCanonicalMapping.map { "\\/:*?\"<>|".contains($0) ? "_" : $0 })
            let name = freeName(clean) { taken.contains($0.lowercased()) }
            if isFolder(url) {
                let folder = try await session.createFolder(name: name, storage: job.target.storage, parent: parent)
                for child in try contents(url) { try await send(child, folder, []) }
            } else {
                try await session.upload(url, name: name, storage: job.target.storage, parent: parent) { meter.update($0) }
                meter.finished(size(url))
            }
        }
        while let url = job.uploads.first {
            let taken = Set(try await session.list(storage: job.target.storage, parent: job.target.parent).map { $0.name.lowercased() })
            try await send(url, job.target.parent, taken)
            job.uploads.removeFirst() // a retry goes on from here
        }
    }
}

struct Problem: LocalizedError {
    let errorDescription: String?
    init(_ text: String) { errorDescription = text }
}

/// Progress comes from the USB queue many times per second; the interface only needs a few.
private final class Meter: @unchecked Sendable {
    private let lock = NSLock()
    private weak var job: TransferJob?
    private weak var queue: TransferQueue?
    private var base: UInt64 = 0
    private var last = Date.distantPast
    private var mark: (Date, UInt64) = (Date(), 0)

    init(job: TransferJob, queue: TransferQueue) { self.job = job; self.queue = queue }

    func update(_ partial: UInt64) { publish(partial, force: false) }
    func finished(_ size: UInt64) { lock.lock(); base += size; lock.unlock(); publish(0, force: false) }

    private func publish(_ partial: UInt64, force: Bool) {
        lock.lock(); defer { lock.unlock() }
        let now = Date(), value = base + partial
        guard force || now.timeIntervalSince(last) > 0.15 else { return }
        last = now
        var speed: Double?
        let elapsed = now.timeIntervalSince(mark.0)
        if elapsed > 1 { speed = Double(value - min(value, mark.1)) / elapsed; mark = (now, value) }
        Task { @MainActor [weak job, weak queue] in
            if let job, job.state == .running { job.done = max(job.done, value) }
            if let speed, let queue { queue.setSpeed(speed) }
        }
    }
}

extension TransferQueue {
    fileprivate func setSpeed(_ s: Double) { speed = s }
}
