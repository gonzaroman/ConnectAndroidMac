import Foundation

/// A phone made of a dictionary, for tests and for the app's demo mode. It answers with the same byte stream as a real one.
public final class SimulatedPhone: MTPTransport {
    public let maxPacketSize = 512
    public var maker = "Acme", model = "Phone"
    public var storageName: String? = "Internal storage"
    public var capacity: UInt64 = 256_000_000_000, free: UInt64 = 96_000_000_000
    public var battery: UInt8 = 82
    var files: [UInt32: (object: MTPObject, data: Data)] = [:]
    var operations: [UInt16]
    var next: UInt32 = 100
    var unplugAfterReads: Int?
    var staleResponse = false
    var fakeSize: [UInt32: UInt64] = [:]
    private var out: [Data] = []
    private var incoming = Data()
    private var command: (op: UInt16, id: UInt32, params: [UInt32])?
    private var expecting: UInt64?
    private var pendingObject: UInt32?
    private(set) var closed = false

    public init(android: Bool = true) {
        operations = [0x1001, 0x1002, 0x1003, 0x1004, 0x1005, 0x1015, 0x1007, 0x1008, 0x1009, 0x100B, 0x100C, 0x100D, 0x1019, 0x9803, 0x9804]
        if android { operations += [0x9805, 0x95C1, 0x95C2, 0x95C3, 0x95C4, 0x95C5] }
    }

    public func close() { closed = true }
    public func startEvents(_ handler: @escaping (Data) -> Void) {}

    public func read(length: Int, timeout: TimeInterval) throws -> Data {
        if let n = unplugAfterReads { if n == 0 { throw MTPError.disconnected }; unplugAfterReads = n - 1 }
        guard !out.isEmpty else { throw MTPError.timeout }
        let cap = (length + 511) / 512 * 512
        if out[0].count <= cap {
            let d = out.removeFirst()
            // A transfer that fills the request exactly leaves the zero-length packet for the next read.
            if d.count == cap, d.count > 0 { out.insert(Data(), at: 0) }
            return d
        }
        let d = Data(out[0].prefix(cap))
        out[0] = out[0].dropFirst(cap) // a slice: copying the rest every time is slow
        return d
    }

    public func write(_ data: Data, timeout: TimeInterval) throws {
        if command == nil {
            let h = try MTPHeader(parsing: data)
            var r = ByteReader(Data(data.dropFirst(12))), params: [UInt32] = []
            while r.remaining > 0 { params.append(try r.u32()) }
            command = (h.code, h.transaction, params)
            if [0x100C, 0x100D, 0x9804, 0x95C2].contains(h.code) { incoming = Data(); return }
            try answer(Data())
        } else {
            incoming.append(data)
            if data.count % 512 != 0 || data.isEmpty { try answer(Data(incoming.dropFirst(12))) }
        }
    }

    private func answer(_ sent: Data) throws {
        let c = command!
        command = nil
        if staleResponse {
            staleResponse = false
            out.append(MTPHeader(length: 12, type: .response, code: 0x2001, transaction: 9999).encoded)
        }
        func reply(_ data: Data? = nil, code: UInt16 = 0x2001, _ params: [UInt32] = []) {
            if let data {
                out.append(MTPHeader(length: UInt32(12 + data.count), type: .data, code: c.op, transaction: c.id).encoded + data)
            }
            var w = ByteWriter()
            params.forEach { w.u32($0) }
            out.append(MTPHeader(length: UInt32(12 + params.count * 4), type: .response, code: code, transaction: c.id).encoded + w.data)
        }
        var w = ByteWriter()
        switch c.op {
        case 0x1001:
            w.u16(100); w.u32(6); w.u16(100); w.string("android.com: 1.0;"); w.u16(0)
            w.u32(UInt32(operations.count)); operations.forEach { w.u16($0) }
            w.u32(0); w.u32(1); w.u16(0x5001); w.u32(0); w.u32(0)
            [maker, model, "1", "demo"].forEach { w.string($0) }
            reply(w.data)
        case 0x1004: w.u32(storageName == nil ? 0 : 1); if storageName != nil { w.u32(1) }; reply(w.data)
        case 0x1005:
            w.u16(3); w.u16(2); w.u16(0); w.u64(capacity); w.u64(free); w.u32(0); w.string(storageName ?? ""); w.string("")
            reply(w.data)
        case 0x1015: w.u8(battery); reply(w.data)
        case 0x1007:
            let ids = files.values.filter { $0.object.parent == (c.params[2] == 0xFFFF_FFFF ? 0 : c.params[2]) }.map(\.object.id).sorted()
            w.u32(UInt32(ids.count)); ids.forEach { w.u32($0) }
            reply(w.data)
        case 0x1008:
            guard let f = files[c.params[0]] else { return reply(code: 0x2009) }
            reply(MTPObject.infoDataset(storage: 1, parent: f.object.parent, name: f.object.name, format: f.object.format,
                                        size: fakeSize[f.object.id] ?? UInt64(f.data.count), modified: f.object.modified))
        case 0x9803:
            w.u64(fakeSize[c.params[0]] ?? UInt64(files[c.params[0]]!.data.count)); reply(w.data)
        case 0x9805:
            let list = files.values.filter { $0.object.parent == c.params[0] || $0.object.id == c.params[0] }.sorted { $0.object.id < $1.object.id }
            w.u32(UInt32(list.count))
            for f in list {
                w.u32(f.object.id); w.u16(UInt16(c.params[2]))
                switch c.params[2] {
                case 0xDC01: w.u16(6); w.u32(1)
                case 0xDC02: w.u16(4); w.u16(f.object.format)
                case 0xDC04: w.u16(8); w.u64(fakeSize[f.object.id] ?? UInt64(f.data.count))
                case 0xDC07: w.u16(0xFFFF); w.string(f.object.name)
                case 0xDC09: w.u16(0xFFFF); w.string(f.object.modified.map(MTPDate.format) ?? "")
                default: w.u16(6); w.u32(f.object.parent)
                }
            }
            reply(w.data)
        case 0x1009: reply(files[c.params[0]]!.data)
        case 0x95C1:
            let d = files[c.params[0]]!.data, start = min(d.count, Int(c.params[1])), end = min(d.count, start + Int(c.params[3]))
            reply(Data(d[start..<end]), [UInt32(end - start)])
        case 0x100B: reply(code: files.removeValue(forKey: c.params[0]) == nil ? 0x2009 : 0x2001)
        case 0x100C:
            var o = try MTPObject(id: next, parsingInfo: sent)
            o.parent = c.params[1] == 0xFFFF_FFFF ? 0 : c.params[1]
            files[next] = (o, Data()); pendingObject = next; next += 1
            reply(nil, [1, o.parent, o.id])
        case 0x100D: files[pendingObject!]!.data = sent; reply()
        case 0x95C2:
            guard files[c.params[0]]!.data.count == Int(c.params[1]) else { return reply(code: 0x2002) }
            files[c.params[0]]!.data.append(sent); reply(nil, [UInt32(sent.count)])
        case 0x1019: files[c.params[0]]!.object.parent = c.params[2]; reply()
        case 0x9804: var r = ByteReader(sent); files[c.params[0]]!.object.name = try r.string(); reply()
        default: reply()
        }
    }

    public var contents: [MTPObject] { files.values.map(\.object) }

    @discardableResult
    public func add(_ name: String, _ data: Data, parent: UInt32 = 0, folder: Bool = false, modified: Date? = nil) -> MTPObject {
        let o = MTPObject(id: next, storage: 1, parent: parent, name: name, format: folder ? 0x3001 : 0x3000, size: UInt64(data.count), modified: modified)
        files[next] = (o, data); next += 1
        return o
    }
}
