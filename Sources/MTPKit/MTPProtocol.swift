import Foundation

// Codes, containers and datasets of the Media Transfer Protocol. Everything on the wire is little-endian.

public enum MTPOperation {
    public static let getDeviceInfo: UInt16 = 0x1001
    public static let openSession: UInt16 = 0x1002
    public static let closeSession: UInt16 = 0x1003
    public static let getStorageIDs: UInt16 = 0x1004
    public static let getStorageInfo: UInt16 = 0x1005
    public static let getObjectHandles: UInt16 = 0x1007
    public static let getObjectInfo: UInt16 = 0x1008
    public static let getObject: UInt16 = 0x1009
    public static let getThumb: UInt16 = 0x100A
    public static let deleteObject: UInt16 = 0x100B
    public static let sendObjectInfo: UInt16 = 0x100C
    public static let sendObject: UInt16 = 0x100D
    public static let getDevicePropValue: UInt16 = 0x1015
    public static let moveObject: UInt16 = 0x1019
    public static let getObjectPropValue: UInt16 = 0x9803
    public static let setObjectPropValue: UInt16 = 0x9804
    public static let getObjectPropList: UInt16 = 0x9805
    // Android extensions.
    public static let getPartialObject64: UInt16 = 0x95C1
    public static let sendPartialObject: UInt16 = 0x95C2
    public static let truncateObject: UInt16 = 0x95C3
    public static let beginEditObject: UInt16 = 0x95C4
    public static let endEditObject: UInt16 = 0x95C5
}

public enum MTPResponse {
    public static let ok: UInt16 = 0x2001
    public static let sessionNotOpen: UInt16 = 0x2003
    public static let operationNotSupported: UInt16 = 0x2005
    public static let invalidObjectHandle: UInt16 = 0x2009
    public static let storeFull: UInt16 = 0x200C
    public static let writeProtected: UInt16 = 0x200D
    public static let storeReadOnly: UInt16 = 0x200E
    public static let accessDenied: UInt16 = 0x200F
    public static let deviceBusy: UInt16 = 0x2019
    public static let sessionAlreadyOpen: UInt16 = 0x201E
}

public enum MTPEvent {
    public static let objectAdded: UInt16 = 0x4002
    public static let objectRemoved: UInt16 = 0x4003
    public static let storeAdded: UInt16 = 0x4004
    public static let storeRemoved: UInt16 = 0x4005
}

public enum MTPFormat {
    public static let undefined: UInt16 = 0x3000
    public static let folder: UInt16 = 0x3001
    public static let jpeg: UInt16 = 0x3801
}

enum MTPProperty {
    static let storageID: UInt16 = 0xDC01
    static let format: UInt16 = 0xDC02
    static let size: UInt16 = 0xDC04
    static let name: UInt16 = 0xDC07
    static let created: UInt16 = 0xDC08
    static let modified: UInt16 = 0xDC09
    static let parent: UInt16 = 0xDC0B
}

public enum MTPError: Error, Equatable {
    case busy(owner: String?)
    case disconnected
    case timeout
    case usb(String)
    case response(UInt16)
    case badData(String)
    case sizeMismatch(expected: UInt64, got: UInt64)
    case nameNotAllowed

    /// After these the conversation with the phone is out of step and has to be opened again.
    public var isFatal: Bool {
        switch self {
        case .disconnected, .timeout, .usb, .badData, .busy: return true
        case .response(let code): return code == MTPResponse.sessionNotOpen
        case .sizeMismatch, .nameNotAllowed: return false
        }
    }
}

public enum MTPContainerType: UInt16 { case command = 1, data = 2, response = 3, event = 4 }

public struct MTPHeader: Equatable {
    public static let size = 12
    public var length: UInt32
    public var type: UInt16
    public var code: UInt16
    public var transaction: UInt32

    public init(length: UInt32, type: MTPContainerType, code: UInt16, transaction: UInt32) {
        self.length = length; self.type = type.rawValue; self.code = code; self.transaction = transaction
    }

    public init(parsing data: Data) throws {
        var r = ByteReader(data)
        length = try r.u32(); type = try r.u16(); code = try r.u16(); transaction = try r.u32()
    }

    public var encoded: Data {
        var w = ByteWriter()
        w.u32(length); w.u16(type); w.u16(code); w.u32(transaction)
        return w.data
    }
}

public struct ByteWriter {
    public private(set) var data = Data()
    public init() {}
    public mutating func u8(_ v: UInt8) { data.append(v) }
    public mutating func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
    public mutating func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
    public mutating func u64(_ v: UInt64) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
    /// Length in UTF-16 units including the final null, then UTF-16LE. The empty string is a single 0.
    public mutating func string(_ s: String) {
        let units = Array(s.utf16.prefix(254))
        if units.isEmpty { u8(0); return }
        u8(UInt8(units.count + 1))
        for u in units { u16(u) }
        u16(0)
    }
}

public struct ByteReader {
    private let data: Data
    private var pos: Int
    public init(_ data: Data) { self.data = data; pos = data.startIndex }
    public var remaining: Int { data.endIndex - pos }

    private mutating func int<T: FixedWidthInteger>(_: T.Type) throws -> T {
        let n = MemoryLayout<T>.size
        guard remaining >= n else { throw MTPError.badData("short dataset") }
        var v: T = 0
        for i in 0..<n { v |= T(truncatingIfNeeded: data[pos + i]) << T(i * 8) }
        pos += n
        return v
    }
    public mutating func u8() throws -> UInt8 { try int(UInt8.self) }
    public mutating func u16() throws -> UInt16 { try int(UInt16.self) }
    public mutating func u32() throws -> UInt32 { try int(UInt32.self) }
    public mutating func u64() throws -> UInt64 { try int(UInt64.self) }

    public mutating func skip(_ n: Int) throws {
        guard n >= 0, remaining >= n else { throw MTPError.badData("short dataset") }
        pos += n
    }
    public mutating func string() throws -> String {
        let count = Int(try u8())
        guard remaining >= count * 2 else { throw MTPError.badData("short string") }
        var units: [UInt16] = []
        for _ in 0..<count { units.append(try u16()) }
        if units.last == 0 { units.removeLast() }
        return String(decoding: units, as: UTF16.self)
    }
    public mutating func array16() throws -> [UInt16] {
        let n = Int(try u32())
        guard remaining >= n * 2 else { throw MTPError.badData("short array") }
        return try (0..<n).map { _ in try u16() }
    }
    public mutating func array32() throws -> [UInt32] {
        let n = Int(try u32())
        guard remaining >= n * 4 else { throw MTPError.badData("short array") }
        return try (0..<n).map { _ in try u32() }
    }

    enum Value { case number(UInt64), text(String), other }

    /// A property value preceded by its data type, as in object property lists.
    mutating func value(type: UInt16) throws -> Value {
        if type == 0xFFFF { return .text(try string()) }
        let widths: [UInt16: Int] = [1: 1, 2: 1, 3: 2, 4: 2, 5: 4, 6: 4, 7: 8, 8: 8, 9: 16, 10: 16]
        if type & 0x4000 != 0, let w = widths[type & 0x3FFF] {
            let n = Int(try u32())
            guard n <= remaining else { throw MTPError.badData("short array") }
            try skip(n * w)
            return .other
        }
        switch widths[type] {
        case 1: return .number(UInt64(try u8()))
        case 2: return .number(UInt64(try u16()))
        case 4: return .number(UInt64(try u32()))
        case 8: return .number(try u64())
        case 16: try skip(16); return .other
        default: throw MTPError.badData("unknown data type \(type)")
        }
    }
}

public enum MTPDate {
    /// "YYYYMMDDThhmmss", optionally followed by ".s" and "Z" or "+hhmm". Without a zone it is the phone's local time.
    public static func parse(_ s: String) -> Date? {
        let c = Array(s.utf8)
        guard c.count >= 15, c[8] == UInt8(ascii: "T") else { return nil }
        func num(_ r: Range<Int>) -> Int? { Int(String(decoding: c[r], as: UTF8.self)) }
        guard let y = num(0..<4), let mo = num(4..<6), let d = num(6..<8),
              let h = num(9..<11), let mi = num(11..<13), let se = num(13..<15),
              y > 1970, (1...12).contains(mo), (1...31).contains(d) else { return nil }
        var zone = TimeZone.current
        if c.last == UInt8(ascii: "Z") {
            zone = TimeZone(identifier: "GMT")!
        } else if c.count >= 20, let hm = num(c.count - 4..<c.count) {
            let sign = c[c.count - 5]
            let secs = (hm / 100 * 60 + hm % 100) * 60
            if sign == UInt8(ascii: "+") { zone = TimeZone(secondsFromGMT: secs) ?? zone }
            if sign == UInt8(ascii: "-") { zone = TimeZone(secondsFromGMT: -secs) ?? zone }
        }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = zone
        return cal.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi, second: se))
    }

    public static func format(_ date: Date) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let c = cal.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        return String(format: "%04d%02d%02dT%02d%02d%02d", c.year!, c.month!, c.day!, c.hour!, c.minute!, c.second!)
    }
}

// MARK: - Datasets

public struct MTPDeviceInfo {
    public var vendorExtension: String
    public var operations: Set<UInt16>
    public var deviceProperties: Set<UInt16>
    public var manufacturer: String
    public var model: String
    public var version: String
    public var serial: String

    public init(parsing data: Data) throws {
        var r = ByteReader(data)
        try r.skip(8) // standard version, vendor extension id, vendor extension version
        vendorExtension = try r.string()
        _ = try r.u16() // functional mode
        operations = Set(try r.array16())
        _ = try r.array16() // events
        deviceProperties = Set(try r.array16())
        _ = try r.array16() // capture formats
        _ = try r.array16() // image formats
        manufacturer = try r.string()
        model = try r.string()
        version = try r.string()
        serial = try r.string()
    }
}

public struct MTPStorage: Identifiable, Hashable {
    public var id: UInt32
    public var name: String
    public var capacity: UInt64
    public var free: UInt64
    public var isRemovable: Bool

    public init(id: UInt32, name: String, capacity: UInt64, free: UInt64, isRemovable: Bool) {
        self.id = id; self.name = name; self.capacity = capacity; self.free = free; self.isRemovable = isRemovable
    }

    public init(id: UInt32, parsing data: Data) throws {
        var r = ByteReader(data)
        self.id = id
        let kind = try r.u16()
        isRemovable = kind == 2 || kind == 4
        try r.skip(4) // file system type, access capability
        capacity = try r.u64()
        free = try r.u64()
        try r.skip(4) // free space in objects
        let description = try r.string()
        let volume = (try? r.string()) ?? ""
        name = description.isEmpty ? volume : description
    }
}

public struct MTPObject: Identifiable, Hashable {
    /// The handle. Only valid while the session is open.
    public var id: UInt32
    public var storage: UInt32
    public var parent: UInt32
    public var name: String
    public var format: UInt16
    public var size: UInt64
    public var modified: Date?
    public var created: Date?

    public var isFolder: Bool { format == MTPFormat.folder }

    public init(id: UInt32, storage: UInt32 = 0, parent: UInt32 = 0, name: String = "", format: UInt16 = MTPFormat.undefined,
                size: UInt64 = 0, modified: Date? = nil, created: Date? = nil) {
        self.id = id; self.storage = storage; self.parent = parent; self.name = name
        self.format = format; self.size = size; self.modified = modified; self.created = created
    }

    /// GetObjectInfo dataset. Sizes over 4 GB come as 0xFFFFFFFF and have to be asked for separately.
    public init(id: UInt32, parsingInfo data: Data) throws {
        var r = ByteReader(data)
        self.init(id: id)
        storage = try r.u32()
        format = try r.u16()
        _ = try r.u16()
        size = UInt64(try r.u32())
        try r.skip(2 + 4 * 6) // thumbnail and image details
        parent = try r.u32()
        try r.skip(2 + 4 + 4)
        name = try r.string()
        created = MTPDate.parse(try r.string())
        modified = MTPDate.parse(try r.string())
    }

    /// GetObjectPropList dataset: a flat list of (handle, property, type, value).
    public static func parsePropList(_ data: Data) throws -> [MTPObject] {
        var r = ByteReader(data)
        let count = try r.u32()
        var order: [UInt32] = []
        var objects: [UInt32: MTPObject] = [:]
        for _ in 0..<count {
            let handle = try r.u32(), property = try r.u16(), type = try r.u16()
            let value = try r.value(type: type)
            if objects[handle] == nil { objects[handle] = MTPObject(id: handle); order.append(handle) }
            switch (property, value) {
            case (MTPProperty.storageID, .number(let n)): objects[handle]!.storage = UInt32(truncatingIfNeeded: n)
            case (MTPProperty.format, .number(let n)): objects[handle]!.format = UInt16(truncatingIfNeeded: n)
            case (MTPProperty.size, .number(let n)): objects[handle]!.size = n
            case (MTPProperty.parent, .number(let n)): objects[handle]!.parent = UInt32(truncatingIfNeeded: n)
            case (MTPProperty.name, .text(let s)): objects[handle]!.name = s
            case (MTPProperty.created, .text(let s)): objects[handle]!.created = MTPDate.parse(s)
            case (MTPProperty.modified, .text(let s)): objects[handle]!.modified = MTPDate.parse(s)
            default: break
            }
        }
        return order.map { objects[$0]! }
    }

    static func infoDataset(storage: UInt32, parent: UInt32, name: String, format: UInt16, size: UInt64, modified: Date?) -> Data {
        var w = ByteWriter()
        w.u32(storage)
        w.u16(format)
        w.u16(0)
        w.u32(size >= 0xFFFF_FFFF ? 0xFFFF_FFFF : UInt32(size))
        w.u16(0)
        for _ in 0..<6 { w.u32(0) }
        w.u32(parent)
        w.u16(format == MTPFormat.folder ? 1 : 0)
        w.u32(0)
        w.u32(0)
        w.string(name)
        let date = modified.map(MTPDate.format) ?? ""
        w.string(date)
        w.string(date)
        w.string("")
        return w.data
    }
}
