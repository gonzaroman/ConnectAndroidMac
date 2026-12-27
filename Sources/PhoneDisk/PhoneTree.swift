import Foundation
import MTPKit

/// The phone's folders by path, with a short memory so that Finder's many questions don't all reach the phone.
actor PhoneTree {
    struct Entry {
        var name: String
        var handle: UInt32
        var storage: UInt32
        var isFolder: Bool
        var size: UInt64
        var modified: Date?
        /// Finder's own files (.DS_Store, ._name) stay in the Mac's memory and never reach the phone.
        var content: Data?
    }

    final class Writer {
        let path: [String], isVirtual: Bool, storage: UInt32, parent: UInt32
        let replaces: Entry?
        fileprivate var handle: UInt32?
        fileprivate var editing = false
        fileprivate var pending = Data()
        fileprivate var written: UInt64 = 0
        fileprivate var spool: (URL, FileHandle)?
        init(path: [String], isVirtual: Bool, storage: UInt32, parent: UInt32, replaces: Entry?) {
            self.path = path; self.isVirtual = isVirtual; self.storage = storage; self.parent = parent; self.replaces = replaces
        }
    }

    private let session: MTPSession
    private var storages: [MTPStorage]
    private var known: [[String]: (date: Date, entries: [Entry])] = [:]
    private var virtual: [[String]: Entry] = [:]
    private static let memory: TimeInterval = 15
    private static let piece = 4 << 20

    init(session: MTPSession, storages: [MTPStorage]) { self.session = session; self.storages = storages }

    func forget() { known = [:] }
    func set(storages: [MTPStorage]) { self.storages = storages }
    func space() -> (free: UInt64, used: UInt64) {
        (storages.reduce(0) { $0 + $1.free }, storages.reduce(0) { $0 + ($1.capacity - min($1.free, $1.capacity)) })
    }

    static func isVirtual(_ name: String) -> Bool {
        name.hasPrefix("._") || [".DS_Store", ".metadata_never_index", ".Spotlight-V100", ".Trashes", ".fseventsd", ".TemporaryItems", ".hidden", ".localized"].contains(name)
    }

    /// With a single storage its contents are the root; with a card, each one is a folder.
    private func root() -> Entry {
        Entry(name: "", handle: 0, storage: storages.count == 1 ? storages[0].id : 0, isFolder: true, size: 0, modified: Date(timeIntervalSince1970: 0))
    }

    func find(_ path: [String]) async throws -> Entry {
        guard let name = path.last else { return root() }
        if Self.isVirtual(name) {
            guard let e = virtual[path] else { throw HTTPError(status: 404) }
            return e
        }
        // == on strings ignores how accents are composed, which Finder and Android do differently.
        guard let e = try await children(Array(path.dropLast())).first(where: { $0.name == name }) else { throw HTTPError(status: 404) }
        return e
    }

    func children(_ path: [String]) async throws -> [Entry] {
        if let k = known[path], Date().timeIntervalSince(k.date) < Self.memory { return k.entries }
        let folder = try await find(path)
        guard folder.isFolder else { throw HTTPError(status: 404) }
        var entries: [Entry]
        if path.isEmpty, storages.count != 1 {
            entries = storages.map { Entry(name: $0.name, handle: 0, storage: $0.id, isFolder: true, size: 0, modified: nil) }
        } else {
            entries = try await session.list(storage: folder.storage, parent: folder.handle).map {
                Entry(name: $0.name, handle: $0.id, storage: folder.storage, isFolder: $0.isFolder, size: $0.size, modified: $0.modified)
            }
        }
        entries.removeAll { $0.name.contains("/") || $0.name.isEmpty || Self.isVirtual($0.name) }
        known[path] = (Date(), entries)
        return entries
    }

    func read(_ e: Entry, _ offset: UInt64, _ count: Int) async throws -> Data {
        if let c = e.content { return Data(c.dropFirst(Int(offset)).prefix(count)) }
        guard session.supports(MTPOperation.getPartialObject64) else { throw HTTPError(status: 501) }
        return try await session.read(e.handle, offset: offset, count: count)
    }

    /// The folder where something is going to be, which must be a real one.
    private func destination(_ path: [String]) async throws -> Entry {
        guard !path.isEmpty else { throw HTTPError(status: 403) }
        let parent: Entry
        do { parent = try await find(Array(path.dropLast())) } catch let e as HTTPError where e.status == 404 { throw HTTPError(status: 409) }
        guard parent.isFolder, parent.storage != 0 else { throw HTTPError(status: 403) }
        return parent
    }

    private func existing(_ path: [String]) async throws -> Entry? {
        do { return try await find(path) } catch let e as HTTPError where e.status == 404 { return nil }
    }

    private func changed(_ path: [String]) {
        known[Array(path.dropLast())] = nil
        known = known.filter { !$0.key.starts(with: path) }
    }

    func makeFolder(_ path: [String]) async throws {
        let parent = try await destination(path)
        guard try await existing(path) == nil else { throw HTTPError(status: 405) }
        defer { changed(path) }
        _ = try await session.createFolder(name: path.last!, storage: parent.storage, parent: parent.handle)
    }

    /// Returns whether the phone changed.
    func delete(_ path: [String]) async throws -> Bool {
        let e = try await find(path)
        if e.content != nil { virtual[path] = nil; return false }
        guard e.handle != 0 else { throw HTTPError(status: 403) } // the disk itself or a whole storage
        defer { changed(path) }
        try await session.delete(e.handle)
        virtual = virtual.filter { !$0.key.starts(with: path) }
        return true
    }

    /// Returns whether it replaced something.
    func move(_ from: [String], to: [String], overwrite: Bool) async throws -> Bool {
        let source = try await find(from)
        if source.content != nil || Self.isVirtual(to.last ?? "") {
            guard source.content != nil, Self.isVirtual(to.last ?? "") else { throw HTTPError(status: 403) }
            virtual[from] = nil
            var e = source
            e.name = to.last!
            return virtual.updateValue(e, forKey: to) != nil
        }
        let parent = try await destination(to)
        guard source.handle != 0, !to.starts(with: from) || to == from else { throw HTTPError(status: 403) }
        if to == from { return false }
        var old = try await existing(to)
        if old?.handle == source.handle { old = nil }
        if old != nil, !overwrite { throw HTTPError(status: 412) }
        defer { changed(from); changed(to) }
        // What is being replaced steps aside first and only goes once the new one is in place.
        if let old { try await session.rename(old.handle, to: "replaced-\(UUID().uuidString.prefix(8))") }
        do {
            if from.dropLast() != to.dropLast() { try await session.move(source.handle, storage: parent.storage, parent: parent.handle) }
            if from.last! != to.last! { try await session.rename(source.handle, to: to.last!) }
        } catch {
            if let old { try? await session.rename(old.handle, to: old.name) }
            throw error
        }
        if let old { try await session.delete(old.handle) }
        return old != nil
    }

    // MARK: Writing

    func startWriting(_ path: [String]) async throws -> Writer {
        guard let name = path.last else { throw HTTPError(status: 405) }
        if Self.isVirtual(name) { return Writer(path: path, isVirtual: true, storage: 0, parent: 0, replaces: virtual[path]) }
        let parent = try await destination(path), old = try await existing(path)
        if old?.isFolder == true { throw HTTPError(status: 405) }
        return Writer(path: path, isVirtual: false, storage: parent.storage, parent: parent.handle, replaces: old)
    }

    /// The new contents take another name while they arrive, so that a failure doesn't spoil the old ones.
    private func begin(_ w: Writer) async throws {
        guard w.handle == nil else { return }
        let name = w.replaces == nil ? w.path.last! : "incoming-\(UUID().uuidString.prefix(8))"
        w.handle = try await session.createEmpty(name: name, storage: w.storage, parent: w.parent, modified: Date())
    }

    func write(_ w: Writer, _ data: Data) async throws {
        if w.isVirtual {
            guard w.pending.count + data.count < 4 << 20 else { throw HTTPError(status: 507) }
            w.pending.append(data)
        } else if session.canWriteInPieces {
            w.pending.append(data)
            if w.pending.count >= Self.piece { try await flush(w) }
        } else {
            if w.spool == nil {
                let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                FileManager.default.createFile(atPath: url.path, contents: nil)
                w.spool = (url, try FileHandle(forWritingTo: url))
            }
            try w.spool!.1.write(contentsOf: data)
        }
    }

    private func flush(_ w: Writer) async throws {
        try await begin(w)
        if !w.editing { try await session.beginEdit(w.handle!); w.editing = true }
        try await session.write(w.handle!, offset: w.written, data: w.pending)
        w.written += UInt64(w.pending.count)
        w.pending = Data()
    }

    func finish(_ w: Writer) async throws {
        if w.isVirtual {
            virtual[w.path] = Entry(name: w.path.last!, handle: 0, storage: 0, isFolder: false, size: UInt64(w.pending.count), modified: Date(), content: w.pending)
            return
        }
        defer { changed(w.path) }
        if let (url, file) = w.spool {
            try file.close()
            let name = w.replaces == nil ? w.path.last! : "incoming-\(UUID().uuidString.prefix(8))"
            w.handle = try await session.upload(url, name: name, storage: w.storage, parent: w.parent)
            try? FileManager.default.removeItem(at: url)
            w.spool = nil
        } else {
            try await begin(w)
            if !w.pending.isEmpty { try await flush(w) }
            if w.editing { try await session.endEdit(w.handle!); w.editing = false }
        }
        if let old = w.replaces {
            try await session.delete(old.handle)
            try await session.rename(w.handle!, to: w.path.last!)
        }
    }

    func abandon(_ w: Writer) async {
        if let (url, file) = w.spool { try? file.close(); try? FileManager.default.removeItem(at: url) }
        if let h = w.handle {
            if w.editing { try? await session.endEdit(h) }
            try? await session.delete(h)
        }
        changed(w.path)
    }
}
