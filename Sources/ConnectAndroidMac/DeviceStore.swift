import AppKit
import MTPKit
import Observation
import PhoneDisk
import UserNotifications

/// Follows the phone: plugged in, charging only, locked, busy or ready. Everything else hangs from here.
@MainActor @Observable
final class DeviceStore {
    enum Phase: Equatable {
        case noPhone
        case chargeOnly(name: String)
        case connecting(name: String)
        /// It answers but shows no storage: locked, or Android has not been told to share files.
        case locked(name: String)
        case busy(name: String, owner: String?)
        case failed(name: String, message: String)
        case ready
    }

    private(set) var phase: Phase = .noPhone
    private(set) var name = ""
    private(set) var model = ""
    private(set) var serial = ""
    private(set) var battery: Int?
    private(set) var storages: [MTPStorage] = []
    private(set) var session: MTPSession?
    /// Goes up when the phone's contents change, so that views read them again.
    private(set) var contentVersion = 0

    /// Where the phone is mounted, when it shows in Finder.
    private(set) var diskPath: String?

    let library = PhotoLibrary()
    let transfers = TransferQueue()
    let thumbnails = ThumbnailLoader()

    @ObservationIgnored var onReady: () -> Void = {}
    @ObservationIgnored private var watcher: USBWatcher?
    @ObservationIgnored private var interfaceID: UInt64?
    @ObservationIgnored private var connection: Task<Void, Never>?
    @ObservationIgnored private var changes: Task<Void, Never>?
    @ObservationIgnored private var recoveries = 0
    @ObservationIgnored private var disk: PhoneDisk?

    var isReady: Bool { phase == .ready }

    init() {
        transfers.store = self
        library.store = self
        thumbnails.store = self
    }

    func start() {
        if let demo = Demo.requested { return startDemo(demo) }
        PhoneDisk.removeLeftovers()
        // Ejected from Finder: the app goes on, and "Open in Finder" brings it back.
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didUnmountNotification, object: nil, queue: .main) { [weak self] note in
            let path = (note.userInfo?[NSWorkspace.volumeURLUserInfoKey] as? URL)?.path
            MainActor.assumeIsolated { if let self, let path, path == self.diskPath { self.unmountDisk() } }
        }
        watcher = USBWatcher { [weak self] phones in MainActor.assumeIsolated { self?.update(phones) } }
    }

    private func update(_ phones: [USBPhone]) {
        // Still the same phone and connection: nothing to do.
        if let interfaceID, phones.contains(where: { $0.mode == .transfer(interfaceID: interfaceID) }) { return }
        let wasReady = isReady, oldName = name
        disconnect()
        for phone in phones {
            if case .transfer(let id) = phone.mode {
                interfaceID = id
                recoveries = 0
                connect(name: phone.name.isEmpty ? "Android" : phone.name)
                return
            }
        }
        if let phone = phones.first {
            phase = .chargeOnly(name: phone.name.isEmpty ? "Android" : phone.name)
        } else {
            phase = .noPhone
            if wasReady { Notifier.post(L("%@ disconnected", oldName), L("You can unplug and plug it back in at any time.")) }
        }
    }

    private func disconnect() {
        connection?.cancel(); connection = nil
        changes?.cancel(); changes = nil
        interfaceID = nil
        unmountDisk()
        if let session { Task { await session.close() } }
        session = nil
        storages = []
        battery = nil
        library.clear()
        thumbnails.clear()
        transfers.phoneDisconnected()
    }

    func retry() {
        guard let id = interfaceID else { return }
        let name = self.name
        disconnect()
        interfaceID = id
        connect(name: name)
    }

    /// Any operation that fails goes through here: if the conversation broke, it is started again.
    func report(_ error: Error) {
        guard let e = error as? MTPError, e.isFatal, isReady, interfaceID != nil else { return }
        recoveries += 1
        guard recoveries <= 3 else { phase = .failed(name: name, message: e.message); return }
        Task {
            // If the cable was pulled, the watcher will say so first.
            try? await Task.sleep(for: .seconds(1))
            if interfaceID != nil, isReady { retry() }
        }
    }

    private func connect(name: String) {
        guard let id = interfaceID else { return }
        connect(name: name) { try await MTPSession.open(interfaceID: id) }
    }

    func connect(name: String, open: @escaping () async throws -> MTPSession) {
        self.name = name
        phase = .connecting(name: name)
        connection = Task {
            do {
                let s = try await open()
                if Task.isCancelled { await s.close(); return }
                session = s
                model = [s.info.manufacturer, s.info.model].filter { !$0.isEmpty }.joined(separator: " ")
                serial = s.info.serial
                if self.name == "Android", !s.info.model.isEmpty { self.name = s.info.model }
                while true {
                    let found = try await s.storages()
                    try Task.checkCancellation()
                    if !found.isEmpty { storages = found; break }
                    phase = .locked(name: self.name)
                    try await Task.sleep(for: .seconds(1.5))
                }
                battery = await s.battery()
                try Task.checkCancellation()
                phase = .ready
                Notifier.post(L("%@ connected", self.name), L("Your photos and files are ready."))
                onReady()
                library.reload()
                listen(to: s)
                if Settings.showInFinder, interfaceID != nil { try? await mountDisk() }
                while true { // battery and free space
                    try await Task.sleep(for: .seconds(30))
                    recoveries = 0
                    try await refreshStatus()
                }
            } catch is CancellationError {
            } catch MTPError.busy(let owner) {
                phase = .busy(name: self.name, owner: owner)
            } catch {
                if Task.isCancelled { return }
                if isReady { report(error) } else { phase = .failed(name: self.name, message: describe(error)) }
            }
        }
    }

    private func refreshStatus() async throws {
        guard let session else { return }
        let b = await session.battery(), s = try await session.storages()
        try Task.checkCancellation()
        if b != battery { battery = b }
        if s.isEmpty { retry() } else if s != storages { storages = s; disk?.server.update(storages: s) }
    }

    // MARK: Finder

    func mountDisk() async throws {
        guard let session else { throw MTPError.disconnected }
        let d = disk ?? PhoneDisk(session: session, storages: storages, name: name, inSidebar: true)
        disk = d
        d.server.onChange = { [weak self] in Task { @MainActor in self?.diskChanged() } }
        let path = try await d.mount()
        // The phone may have gone meanwhile.
        guard disk === d else { d.unmount(); throw MTPError.disconnected }
        diskPath = path
    }

    func unmountDisk() {
        disk?.unmount()
        disk = nil
        diskPath = nil
    }

    func openInFinder() async -> String? {
        do {
            try await mountDisk() // does nothing if it is still there
            if let diskPath { NSWorkspace.shared.open(URL(fileURLWithPath: diskPath)) }
            return nil
        } catch { return describe(error) }
    }

    /// Finder writes in many small steps: wait until it finishes.
    private func diskChanged() {
        diskChange?.cancel()
        diskChange = Task {
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { contentsChanged(byDisk: true) }
        }
    }
    @ObservationIgnored private var diskChange: Task<Void, Never>?

    /// Something was copied, renamed or deleted.
    func contentsChanged(byDisk: Bool = false) {
        contentVersion += 1
        if !byDisk { disk?.server.refresh() }
        library.reload()
        Task { do { try await refreshStatus() } catch is CancellationError {} catch { report(error) } }
    }

    private func listen(to s: MTPSession) {
        changes = Task {
            var pending: Task<Void, Never>?
            for await event in s.events where [MTPEvent.objectAdded, MTPEvent.objectRemoved, MTPEvent.storeAdded, MTPEvent.storeRemoved].contains(event) {
                pending?.cancel()
                pending = Task {
                    // Events come in bursts; during our own copies the queue announces the end itself.
                    try? await Task.sleep(for: .seconds(2))
                    if !Task.isCancelled, !transfers.isBusy { contentsChanged() }
                }
            }
        }
    }

    // MARK: Changes on the phone

    func delete(_ items: [PhoneItem]) async -> String? {
        guard let session else { return MTPError.disconnected.message }
        var problem: String?
        for item in items {
            do { try await session.delete(item.id) }
            catch {
                problem = describe(error)
                if (error as? MTPError)?.isFatal == true { report(error); break }
            }
        }
        contentsChanged()
        return problem
    }

    func rename(_ item: PhoneItem, to name: String) async -> String? {
        await change { try await $0.rename(item.id, to: name) }
    }

    func createFolder(_ name: String, storage: UInt32, parent: UInt32) async -> String? {
        await change { _ = try await $0.createFolder(name: name, storage: storage, parent: parent) }
    }

    private func change(_ body: (MTPSession) async throws -> Void) async -> String? {
        guard let session else { return MTPError.disconnected.message }
        do { try await body(session) } catch { report(error); return describe(error) }
        contentsChanged()
        return nil
    }

    /// Finds something again by its path, after reconnecting.
    func resolve(_ item: PhoneItem) async throws -> PhoneItem {
        guard let session else { throw MTPError.disconnected }
        for storage in storages {
            var parent: UInt32 = 0
            for (i, part) in item.path.enumerated() {
                guard let o = try await session.list(storage: storage.id, parent: parent).first(where: { $0.name == part }) else { break }
                if i == item.path.count - 1 { return PhoneItem(object: o, folder: item.folder) }
                parent = o.id
            }
        }
        throw MTPError.response(MTPResponse.invalidObjectHandle)
    }

    // MARK: Demo

    private func startDemo(_ demo: Demo) {
        switch demo {
        case .none: phase = .noPhone
        case .charge: phase = .chargeOnly(name: "Pixel 9")
        case .locked: phase = .locked(name: "Pixel 9")
        case .busy: phase = .busy(name: "Pixel 9", owner: "MacDroid")
        case .ready: connect(name: "Pixel 9") { try MTPSession(transport: Demo.phone()) }
        }
        if demo != .ready { onReady() }
    }
}

enum Notifier {
    /// Notifications need a real app bundle.
    private static var available: Bool { Bundle.main.bundleIdentifier == "com.gonzalo.connectandroidmac" && Demo.requested == nil }

    static func post(_ title: String, _ body: String) {
        guard available, Settings.notify else { return }
        let center = UNUserNotificationCenter.current()
        center.requestAuthorization(options: [.alert]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = title
            content.body = body
            center.add(UNNotificationRequest(identifier: "phone", content: content, trigger: nil))
        }
    }
}
