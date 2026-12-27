import Foundation

/// A conversation with one phone. MTP allows a single operation at a time, so it is an actor, and it runs on
/// its own queue because USB calls block. Long copies go in chunks so that other requests fit in between.
public actor MTPSession {
    private let queue = DispatchSerialQueue(label: "mtp.session", qos: .userInitiated)
    public nonisolated var unownedExecutor: UnownedSerialExecutor { queue.asUnownedSerialExecutor() }

    private let transport: MTPTransport
    private var transaction: UInt32 = 0
    private var failure: MTPError?
    public nonisolated let info: MTPDeviceInfo
    public nonisolated let events: AsyncStream<UInt16>
    private nonisolated let eventsEnd: AsyncStream<UInt16>.Continuation

    static let chunk = 4 << 20
    private static let timeout: TimeInterval = 20
    /// The phone can take long to answer the first listing of a big folder.
    private static let slowTimeout: TimeInterval = 90

    /// Opens the interface found by `USBRegistry`, insisting a little if macOS's camera service has it.
    public static func open(interfaceID: UInt64) async throws -> MTPSession {
        var attempt = 0
        while true {
            do {
                guard let transport = try USBRegistry.withService(id: interfaceID, { try USBTransport(service: $0) }) else {
                    throw MTPError.disconnected
                }
                return try MTPSession(transport: transport)
            } catch MTPError.busy(let owner) {
                attempt += 1
                guard attempt < 12 else { throw MTPError.busy(owner: owner) }
                // ptpcamerad takes any device that looks like a camera. It is restarted on demand by macOS.
                if attempt > 3, let p = USBRegistry.ownerProcess(interfaceID: interfaceID), p.name.hasPrefix("ptpcamera") {
                    kill(p.pid, SIGTERM)
                    try await Task.sleep(for: .milliseconds(30))
                } else {
                    try await Task.sleep(for: .milliseconds(250))
                }
            }
        }
    }

    public init(transport: MTPTransport) throws {
        self.transport = transport
        (events, eventsEnd) = AsyncStream.makeStream(of: UInt16.self, bufferingPolicy: .bufferingNewest(64))
        do {
            let wire = Wire(transport: transport)
            // GetDeviceInfo is the only operation allowed without a session, and uses transaction 0.
            info = try MTPDeviceInfo(parsing: wire.run(MTPOperation.getDeviceInfo, [], id: 0, timeout: 8).data)
            do { _ = try wire.run(MTPOperation.openSession, [1], id: 0, timeout: 8) }
            catch MTPError.response(MTPResponse.sessionAlreadyOpen) {
                // Left open by a program that did not say goodbye.
                _ = try? wire.run(MTPOperation.closeSession, [], id: 1, timeout: 8)
                _ = try wire.run(MTPOperation.openSession, [1], id: 0, timeout: 8)
            }
        } catch {
            transport.close()
            throw error
        }
        let end = eventsEnd
        transport.startEvents { data in
            if let h = try? MTPHeader(parsing: data), h.type == MTPContainerType.event.rawValue { end.yield(h.code) }
        }
    }

    public func close() {
        if failure == nil { _ = try? run(MTPOperation.closeSession, [], timeout: 2) }
        failure = failure ?? .disconnected
        eventsEnd.finish()
        transport.close()
    }

    public nonisolated func supports(_ op: UInt16) -> Bool { info.operations.contains(op) }

    // MARK: Information

    public func storages() throws -> [MTPStorage] {
        var r = ByteReader(try run(MTPOperation.getStorageIDs, []).data)
        return try r.array32().filter { $0 & 0xFFFF != 0 }.map {
            try MTPStorage(id: $0, parsing: run(MTPOperation.getStorageInfo, [$0]).data)
        }
    }

    /// Percentage, if the phone tells.
    public func battery() -> Int? {
        guard info.deviceProperties.contains(0x5001),
              let d = try? run(MTPOperation.getDevicePropValue, [0x5001]).data, let v = d.first, v <= 100 else { return nil }
        return Int(v)
    }

    // MARK: Listing

    /// Contents of a folder; `parent` 0 is the root of the storage.
    public func list(storage: UInt32, parent: UInt32) throws -> [MTPObject] {
        if supports(MTPOperation.getObjectPropList) {
            do { return try listByProperties(storage: storage, parent: parent) }
            catch let e as MTPError {
                guard case .response = e, !e.isFatal else { throw e }
            }
        }
        var r = ByteReader(try run(MTPOperation.getObjectHandles, [storage, 0, parent == 0 ? 0xFFFF_FFFF : parent], timeout: Self.slowTimeout).data)
        return try r.array32().compactMap { handle in
            do { return try object(handle) }
            catch MTPError.response(MTPResponse.invalidObjectHandle) { return nil } // deleted meanwhile
        }
    }

    /// One request per property. Asking for all of them at once makes Android look up every file in its media
    /// database: 6.6 s instead of 0.5 s for 2100 photos on a Xiaomi 14T.
    private func listByProperties(storage: UInt32, parent: UInt32) throws -> [MTPObject] {
        var wanted = [MTPProperty.name, MTPProperty.format, MTPProperty.parent, MTPProperty.size, MTPProperty.modified]
        if parent == 0 { wanted.append(MTPProperty.storageID) } // the root answer mixes every storage
        var merged: [UInt32: MTPObject] = [:]
        var order: [UInt32] = []
        for property in wanted {
            let data = try run(MTPOperation.getObjectPropList, [parent, 0, UInt32(property), 0, 1], timeout: Self.slowTimeout).data
            for o in try MTPObject.parsePropList(data) {
                if property == MTPProperty.name { merged[o.id] = o; order.append(o.id); continue }
                switch property {
                case MTPProperty.format: merged[o.id]?.format = o.format
                case MTPProperty.parent: merged[o.id]?.parent = o.parent
                case MTPProperty.size: merged[o.id]?.size = o.size
                case MTPProperty.modified: merged[o.id]?.modified = o.modified
                default: merged[o.id]?.storage = o.storage
                }
            }
        }
        return order.compactMap { id in
            guard id != parent, var o = merged[id] else { return nil }
            if parent == 0 {
                guard o.storage == storage, o.parent == 0 || o.parent == 0xFFFF_FFFF else { return nil }
            } else {
                guard o.parent == parent else { return nil }
                o.storage = storage
            }
            return o
        }
    }

    /// Raw listing requests, to compare speeds with mtp-probe.
    public func rawPropList(parent: UInt32, property: UInt32) throws -> Int {
        try run(MTPOperation.getObjectPropList, [parent, 0, property, 0, 1], timeout: Self.slowTimeout).data.count
    }
    public func handles(storage: UInt32, parent: UInt32) throws -> [UInt32] {
        var r = ByteReader(try run(MTPOperation.getObjectHandles, [storage, 0, parent == 0 ? 0xFFFF_FFFF : parent], timeout: Self.slowTimeout).data)
        return try r.array32()
    }

    public func object(_ handle: UInt32) throws -> MTPObject {
        var o = try MTPObject(id: handle, parsingInfo: run(MTPOperation.getObjectInfo, [handle]).data)
        if o.size == 0xFFFF_FFFF, supports(MTPOperation.getObjectPropValue) {
            var r = ByteReader(try run(MTPOperation.getObjectPropValue, [handle, UInt32(MTPProperty.size)]).data)
            o.size = try r.u64()
        }
        return o
    }

    public func thumbnail(_ handle: UInt32) throws -> Data {
        try run(MTPOperation.getThumb, [handle]).data
    }

    // MARK: Changes

    public func createFolder(name: String, storage: UInt32, parent: UInt32) throws -> UInt32 {
        try sendInfo(name: name, storage: storage, parent: parent, format: MTPFormat.folder, size: 0, modified: nil)
    }

    public func rename(_ handle: UInt32, to name: String) throws {
        try Self.check(name)
        var w = ByteWriter()
        w.string(name)
        _ = try run(MTPOperation.setObjectPropValue, [handle, UInt32(MTPProperty.name)], send: w.data)
    }

    /// Permanent: MTP has no trash. Folders go with everything inside.
    public func delete(_ handle: UInt32) throws {
        _ = try run(MTPOperation.deleteObject, [handle, 0], timeout: Self.slowTimeout)
    }

    /// Into another folder, without copying. Not every phone can.
    public func move(_ handle: UInt32, storage: UInt32, parent: UInt32) throws {
        guard supports(MTPOperation.moveObject) else { throw MTPError.response(MTPResponse.operationNotSupported) }
        _ = try run(MTPOperation.moveObject, [handle, storage, parent], timeout: Self.slowTimeout)
    }

    private static func check(_ name: String) throws {
        guard !name.isEmpty, name != ".", name != "..", name.utf16.count < 255, name.utf8.count < 256,
              name.rangeOfCharacter(from: CharacterSet(charactersIn: "/\\:*?\"<>|\0")) == nil else { throw MTPError.nameNotAllowed }
    }

    private func sendInfo(name: String, storage: UInt32, parent: UInt32, format: UInt16, size: UInt64, modified: Date?) throws -> UInt32 {
        try Self.check(name)
        let data = MTPObject.infoDataset(storage: storage, parent: parent, name: name, format: format, size: size, modified: modified)
        let r = try run(MTPOperation.sendObjectInfo, [storage, parent == 0 ? 0xFFFF_FFFF : parent], send: data)
        guard r.params.count >= 3 else { throw MTPError.badData("no handle") }
        return r.params[2]
    }

    // MARK: Copying

    /// Copies a file to the Mac. It is written next to `url` with another name and moved into place when complete.
    public nonisolated func download(_ object: MTPObject, to url: URL, progress: @escaping (UInt64) -> Void = { _ in }) async throws {
        let temp = url.deletingLastPathComponent().appendingPathComponent(".\(UUID().uuidString).partial")
        guard FileManager.default.createFile(atPath: temp.path, contents: nil) else { throw CocoaError(.fileWriteNoPermission) }
        do {
            let file = try FileHandle(forWritingTo: temp)
            defer { try? file.close() }
            var done: UInt64 = 0
            if supports(MTPOperation.getPartialObject64) {
                while done < object.size {
                    try Task.checkCancellation()
                    let data = try await read(object.id, offset: done, count: Int(min(UInt64(Self.chunk), object.size - done)))
                    guard !data.isEmpty else { break }
                    try file.write(contentsOf: data)
                    done += UInt64(data.count)
                    progress(done)
                }
            } else {
                done = try await readWhole(object.id, into: file, progress: progress)
            }
            guard done == object.size else { throw MTPError.sizeMismatch(expected: object.size, got: done) }
            try file.close()
            if let date = object.modified ?? object.created {
                try? FileManager.default.setAttributes([.modificationDate: date], ofItemAtPath: temp.path)
            }
            try FileManager.default.moveItem(at: temp, to: url)
        } catch {
            try? FileManager.default.removeItem(at: temp)
            throw error
        }
    }

    public func read(_ handle: UInt32, offset: UInt64, count: Int) throws -> Data {
        try run(MTPOperation.getPartialObject64,
                [handle, UInt32(truncatingIfNeeded: offset), UInt32(offset >> 32), UInt32(count)]).data
    }

    private func readWhole(_ handle: UInt32, into file: FileHandle, progress: @escaping (UInt64) -> Void) throws -> UInt64 {
        var done: UInt64 = 0
        _ = try run(MTPOperation.getObject, [handle], sink: { data in
            try file.write(contentsOf: data)
            done += UInt64(data.count)
            progress(done)
        })
        return done
    }

    /// Copies a file to the phone and returns its handle. If it fails or is cancelled, the half-written file is removed.
    @discardableResult
    public nonisolated func upload(_ url: URL, name: String, storage: UInt32, parent: UInt32,
                                   progress: @escaping (UInt64) -> Void = { _ in }) async throws -> UInt32 {
        let attributes = try FileManager.default.attributesOfItem(atPath: url.path)
        let size = (attributes[.size] as? NSNumber)?.uint64Value ?? 0
        let modified = attributes[.modificationDate] as? Date
        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }

        // Editing in place allows going in chunks, which leaves room for other requests and for cancelling.
        let inChunks = size > UInt64(Self.chunk) && canWriteInPieces
        guard inChunks else {
            return try await uploadWhole(file, size: size, name: name, storage: storage, parent: parent, modified: modified, progress: progress)
        }
        let handle = try await createEmpty(name: name, storage: storage, parent: parent, modified: modified)
        do {
            try await beginEdit(handle)
            var done: UInt64 = 0
            while done < size {
                try Task.checkCancellation()
                guard let data = try file.read(upToCount: Int(min(UInt64(Self.chunk), size - done))), !data.isEmpty else { break }
                try await write(handle, offset: done, data: data)
                done += UInt64(data.count)
                progress(done)
            }
            try await endEdit(handle)
            guard done == size else { throw MTPError.sizeMismatch(expected: size, got: done) }
            let stored = try await object(handle).size
            guard stored == size else { throw MTPError.sizeMismatch(expected: size, got: stored) }
            return handle
        } catch {
            try? await endEdit(handle)
            try? await delete(handle)
            throw error
        }
    }

    // For writing something whose bytes arrive little by little: createEmpty, beginEdit, write…, endEdit.
    public nonisolated var canWriteInPieces: Bool {
        supports(MTPOperation.sendPartialObject) && supports(MTPOperation.beginEditObject) && supports(MTPOperation.endEditObject)
    }
    public func createEmpty(name: String, storage: UInt32, parent: UInt32, modified: Date?) throws -> UInt32 {
        let handle = try sendInfo(name: name, storage: storage, parent: parent, format: MTPFormat.undefined, size: 0, modified: modified)
        _ = try run(MTPOperation.sendObject, [], send: Data())
        return handle
    }
    public func beginEdit(_ handle: UInt32) throws { _ = try run(MTPOperation.beginEditObject, [handle]) }
    public func endEdit(_ handle: UInt32) throws { _ = try run(MTPOperation.endEditObject, [handle], timeout: Self.slowTimeout) }
    public func write(_ handle: UInt32, offset: UInt64, data: Data) throws {
        _ = try run(MTPOperation.sendPartialObject,
                    [handle, UInt32(truncatingIfNeeded: offset), UInt32(offset >> 32), UInt32(data.count)], send: data)
    }

    private func uploadWhole(_ file: FileHandle, size: UInt64, name: String, storage: UInt32, parent: UInt32,
                             modified: Date?, progress: @escaping (UInt64) -> Void) throws -> UInt32 {
        let handle = try sendInfo(name: name, storage: storage, parent: parent, format: MTPFormat.undefined, size: size, modified: modified)
        var done: UInt64 = 0
        do {
            _ = try run(MTPOperation.sendObject, [], sendSize: size, source: { count in
                guard let d = try file.read(upToCount: count), !d.isEmpty else { throw MTPError.usb("file changed while copying") }
                done += UInt64(d.count)
                progress(done)
                return d
            }, timeout: Self.slowTimeout)
        } catch {
            if failure == nil { try? delete(handle) }
            throw error
        }
        return handle
    }

    // MARK: Transactions

    private func run(_ op: UInt16, _ params: [UInt32], send: Data? = nil, sendSize: UInt64? = nil,
                     source: ((Int) throws -> Data)? = nil, timeout: TimeInterval = MTPSession.timeout,
                     sink: ((Data) throws -> Void)? = nil) throws -> Wire.Result {
        if let failure { throw failure }
        transaction = transaction >= 0xFFFF_FFFE ? 1 : transaction + 1
        do {
            return try Wire(transport: transport).run(op, params, id: transaction, send: send, sendSize: sendSize,
                                                      source: source, timeout: timeout, sink: sink)
        } catch let e as MTPError where e.isFatal {
            failure = e
            eventsEnd.finish()
            transport.close()
            throw e
        }
    }
}

/// One command, its optional data phase and its response.
struct Wire {
    struct Result { var params: [UInt32]; var data: Data }
    let transport: MTPTransport

    func run(_ op: UInt16, _ params: [UInt32], id: UInt32, send: Data? = nil, sendSize: UInt64? = nil,
             source: ((Int) throws -> Data)? = nil, timeout: TimeInterval, sink: ((Data) throws -> Void)? = nil) throws -> Result {
        var command = MTPHeader(length: UInt32(MTPHeader.size + params.count * 4), type: .command, code: op, transaction: id).encoded
        var w = ByteWriter()
        params.forEach { w.u32($0) }
        command.append(w.data)
        try transport.write(command, timeout: timeout)

        if let send {
            var offset = send.startIndex
            try sendData(op, id: id, size: UInt64(send.count), timeout: timeout) { n in
                let end = min(offset + n, send.endIndex)
                defer { offset = end }
                return send[offset..<end]
            }
        } else if let sendSize, let source {
            try sendData(op, id: id, size: sendSize, timeout: timeout, source: source)
        }

        var collected = Data()
        var sinkError: Error?
        while true {
            let first = try transport.read(length: 1 << 16, timeout: timeout)
            if first.isEmpty { continue } // zero-length packet closing the previous phase
            let header = try MTPHeader(parsing: first)
            let isOurs = header.transaction == id
            var body = first.dropFirst(MTPHeader.size)

            if header.type == MTPContainerType.data.rawValue {
                func take(_ d: Data) {
                    guard isOurs, sinkError == nil else { return }
                    if let sink { do { try sink(d) } catch { sinkError = error } } else { collected.append(d) }
                }
                let packet = transport.maxPacketSize
                if header.length == 0xFFFF_FFFF { // over 4 GB: ends with a short packet
                    var last = first.count
                    take(body)
                    while last > 0, last % packet == 0 {
                        let d = try transport.read(length: 1 << 20, timeout: timeout)
                        last = d.count
                        take(d)
                    }
                } else {
                    var left = Int(header.length) - first.count
                    guard left >= 0 else { throw MTPError.badData("container length") }
                    if sink == nil { collected.reserveCapacity(Int(header.length)) }
                    take(body)
                    while left > 0 {
                        let d = try transport.read(length: min(left, 1 << 20), timeout: timeout)
                        guard !d.isEmpty, d.count <= left else { throw MTPError.badData("data phase") }
                        left -= d.count
                        take(d)
                    }
                }
                continue
            }
            guard header.type == MTPContainerType.response.rawValue else { throw MTPError.badData("container type \(header.type)") }
            guard isOurs else { continue } // answer to something interrupted earlier
            if let sinkError { throw sinkError }
            guard header.code == MTPResponse.ok else { throw MTPError.response(header.code) }
            body = body.prefix(max(0, Int(header.length) - MTPHeader.size))
            var r = ByteReader(Data(body)), out: [UInt32] = []
            while r.remaining >= 4 { out.append(try r.u32()) }
            return Result(params: out, data: collected)
        }
    }

    /// Header and payload travel as one stream: only the last transfer may end in a short packet.
    private func sendData(_ op: UInt16, id: UInt32, size: UInt64, timeout: TimeInterval, source: (Int) throws -> Data) throws {
        let total = size + UInt64(MTPHeader.size)
        let length = total >= 0xFFFF_FFFF ? 0xFFFF_FFFF : UInt32(total)
        var pending = MTPHeader(length: length, type: .data, code: op, transaction: id).encoded
        var left = size
        let block = 1 << 20
        while true {
            while pending.count < block, left > 0 {
                let d = try source(Int(min(UInt64(block - pending.count), left)))
                pending.append(d)
                left -= UInt64(d.count)
            }
            try transport.write(pending, timeout: timeout)
            pending.removeAll(keepingCapacity: true)
            if left == 0 { break }
        }
        if total % UInt64(transport.maxPacketSize) == 0 { try transport.write(Data(), timeout: timeout) }
    }
}
