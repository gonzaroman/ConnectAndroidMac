import Foundation
import MTPKit
import Network

/// Shows a phone as a WebDAV server that only this Mac can reach, so that Finder can mount it like a disk.
/// The address carries a random word: without it (a web page poking at local ports, say) nothing is answered.
public final class WebDAVServer {
    public let name: String
    public private(set) var url: URL?
    /// Called after something changed on the phone through Finder.
    public var onChange: () -> Void = {}

    /// "http://127.0.0.1:port/marker-xxxxxxxx", enough to recognise a mount.
    static func start(of url: String) -> String {
        guard let r = url.range(of: marker) else { return url }
        return String(url[..<(url.index(r.upperBound, offsetBy: 8, limitedBy: url.endIndex) ?? url.endIndex)])
    }

    static let marker = "connectandroid-"
    private let token = marker + UUID().uuidString.lowercased()
    private let queue = DispatchQueue(label: "phone.disk")
    private let tree: PhoneTree
    private var listener: NWListener?
    private var connections: [ObjectIdentifier: HTTPConnection] = [:]

    public init(session: MTPSession, storages: [MTPStorage], name: String) {
        self.name = name.replacingOccurrences(of: "/", with: "-").replacingOccurrences(of: ":", with: "-")
        tree = PhoneTree(session: session, storages: storages)
    }

    public func start() async throws {
        let parameters = NWParameters.tcp
        parameters.requiredLocalEndpoint = .hostPort(host: "127.0.0.1", port: .any)
        let l = try NWListener(using: parameters)
        listener = l
        l.newConnectionHandler = { [weak self] in self?.accept($0) }
        let port: UInt16 = try await withCheckedThrowingContinuation { c in
            nonisolated(unsafe) var pending: CheckedContinuation<UInt16, Error>? = c // only touched on `queue`
            l.stateUpdateHandler = { state in
                switch state {
                case .ready: pending?.resume(returning: l.port!.rawValue); pending = nil
                case .failed(let e): pending?.resume(throwing: e); pending = nil
                case .cancelled: pending?.resume(throwing: ConnectionClosed()); pending = nil
                default: break
                }
            }
            l.start(queue: queue)
        }
        url = URL(string: "http://127.0.0.1:\(port)/\(token)/\(Self.encode(self.name))/")!
    }

    public func stop() {
        listener?.cancel()
        listener = nil
        queue.async { self.connections.values.forEach { $0.cancel() }; self.connections = [:] }
    }

    /// What is known about the folders may be old.
    public func refresh() { Task { await tree.forget() } }
    public func update(storages: [MTPStorage]) { Task { await tree.set(storages: storages) } }

    private func accept(_ c: NWConnection) {
        let http = HTTPConnection(c), id = ObjectIdentifier(http)
        connections[id] = http
        http.start(on: queue)
        Task { [weak self] in
            await self?.serve(http)
            http.cancel()
            self?.queue.async { self?.connections[id] = nil }
        }
    }

    private func serve(_ http: HTTPConnection) async {
        while true {
            do {
                let request = try await http.readRequest()
                var body = HTTPConnection.Body(request)
                let t = Date()
                defer { Self.trace("\(request.method) \(request.path.dropFirst(2)) \(request.headers.filter { ["depth", "range", "content-length", "transfer-encoding", "expect"].contains($0.key) }) \(String(format: "%.3f s", Date().timeIntervalSince(t)))") }
                do {
                    try await answer(request, &body, http)
                } catch let e as HTTPError {
                    try await drain(&body, http)
                    try await respond(http, e.status)
                } catch let e as MTPError {
                    try await drain(&body, http)
                    try await respond(http, Self.status(e))
                }
                if request.headers["connection"]?.lowercased() == "close" { return }
            } catch let e as HTTPError { // the request itself made no sense
                try? await respond(http, e.status)
                return
            } catch { return }
        }
    }

    private func drain(_ body: inout HTTPConnection.Body, _ http: HTTPConnection) async throws { while try await http.next(&body) != nil {} }

    private static func status(_ e: MTPError) -> Int {
        switch e {
        case .response(MTPResponse.invalidObjectHandle): return 404
        case .response(MTPResponse.storeFull): return 507
        case .response(MTPResponse.operationNotSupported): return 501
        case .response, .nameNotAllowed: return 403
        default: return 503
        }
    }

    private static let tracing = ProcessInfo.processInfo.environment["PHONEDISK_TRACE"] != nil
    /// PHONEDISK_TRACE=1 prints every request with the time it took.
    private static func trace(_ s: @autoclosure () -> String) {
        if tracing { FileHandle.standardError.write(Data("\(String(format: "%.2f", Date().timeIntervalSince1970.truncatingRemainder(dividingBy: 1000))) \(s())\n".utf8)) }
    }

    // MARK: Answers

    private func answer(_ r: HTTPRequest, _ body: inout HTTPConnection.Body, _ http: HTTPConnection) async throws {
        guard r.path.count >= 2, r.path[0] == token, r.path[1] == name else {
            // The system looks at the parents while mounting.
            if r.method == "OPTIONS", r.path.first == token { return try await options(http) }
            throw HTTPError(status: 404)
        }
        let path = Array(r.path.dropFirst(2))
        switch r.method {
        case "OPTIONS": try await drain(&body, http); try await options(http)
        case "PROPFIND": try await drain(&body, http); try await propfind(path, depth: r.headers["depth"] ?? "1", http)
        case "GET", "HEAD": try await get(path, r, http)
        case "PUT": try await put(path, r, &body, http)
        case "MKCOL": try await drain(&body, http); try await tree.makeFolder(path); onChange(); try await respond(http, 201)
        case "DELETE": try await drain(&body, http); if try await tree.delete(path) { onChange() }; try await respond(http, 204)
        case "MOVE":
            try await drain(&body, http)
            guard let to = r.headers["destination"], case let target = try HTTPConnection.split(to), target.count > 2, target[0] == token, target[1] == name
            else { throw HTTPError(status: 400) }
            let replaced = try await tree.move(path, to: Array(target.dropFirst(2)), overwrite: r.headers["overwrite"]?.uppercased() != "F")
            onChange()
            try await respond(http, replaced ? 204 : 201)
        case "LOCK": try await drain(&body, http); try await lock(r, http)
        case "UNLOCK": try await drain(&body, http); try await respond(http, 204)
        case "PROPPATCH":
            // Dates and Finder labels can't be kept on the phone; saying no would make the whole copy fail.
            try await drain(&body, http)
            let xml = "<D:response><D:href>\(href(path, folder: false))</D:href><D:propstat><D:prop/><D:status>HTTP/1.1 200 OK</D:status></D:propstat></D:response>"
            try await multistatus(xml, http)
        default: throw HTTPError(status: 501)
        }
    }

    private func options(_ http: HTTPConnection) async throws {
        // Class 2 (locks) is what makes macOS mount it for writing.
        try await respond(http, 200, ["DAV": "1, 2", "Allow": "OPTIONS, PROPFIND, GET, HEAD, PUT, MKCOL, DELETE, MOVE, LOCK, UNLOCK, PROPPATCH"])
    }

    private func respond(_ http: HTTPConnection, _ status: Int, _ headers: [String: String] = [:], _ body: Data = Data()) async throws {
        var h = headers
        if h["Content-Length"] == nil { h["Content-Length"] = String(body.count) }
        let reason = HTTPURLResponse.localizedString(forStatusCode: status)
        var text = "HTTP/1.1 \(status) \(reason.allSatisfy(\.isASCII) ? reason : "Status")\r\n"
        for (k, v) in h.sorted(by: { $0.key < $1.key }) { text += "\(k): \(v)\r\n" }
        try await http.send(Data((text + "\r\n").utf8) + body)
    }

    private func multistatus(_ inside: String, _ http: HTTPConnection) async throws {
        let xml = "<?xml version=\"1.0\" encoding=\"utf-8\"?>\n<D:multistatus xmlns:D=\"DAV:\">\(inside)</D:multistatus>"
        try await respond(http, 207, ["Content-Type": "application/xml; charset=utf-8"], Data(xml.utf8))
    }

    static func encode(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~"))!
    }

    private func href(_ path: [String], folder: Bool) -> String {
        "/" + ([token, name] + path).map(Self.encode).joined(separator: "/") + (folder ? "/" : "")
    }

    private func propfind(_ path: [String], depth: String, _ http: HTTPConnection) async throws {
        let entry = try await tree.find(path)
        var xml = describe(entry, path)
        if entry.isFolder, depth != "0" {
            for child in try await tree.children(path) { xml += describe(child, path + [child.name]) }
        }
        if path.isEmpty {
            let (free, used) = await tree.space()
            xml = xml.replacingOccurrences(of: "<D:quota/>", with: "<D:quota-available-bytes>\(free)</D:quota-available-bytes><D:quota-used-bytes>\(used)</D:quota-used-bytes>")
        }
        try await multistatus(xml, http)
    }

    private func describe(_ e: PhoneTree.Entry, _ path: [String]) -> String {
        let date = Self.httpDate.string(from: e.modified ?? Date(timeIntervalSince1970: 0))
        var p = "<D:getlastmodified>\(date)</D:getlastmodified>"
        if e.isFolder { p += "<D:resourcetype><D:collection/></D:resourcetype>" + (path.isEmpty ? "<D:quota/>" : "") }
        else { p += "<D:resourcetype/><D:getcontentlength>\(e.size)</D:getcontentlength><D:getetag>\"\(Self.tag(e))\"</D:getetag>" }
        return "<D:response><D:href>\(href(path, folder: e.isFolder))</D:href><D:propstat><D:prop>\(p)</D:prop><D:status>HTTP/1.1 200 OK</D:status></D:propstat></D:response>"
    }

    private static func tag(_ e: PhoneTree.Entry) -> String { "\(e.handle)-\(e.size)-\(Int(e.modified?.timeIntervalSince1970 ?? 0))" }

    static let httpDate: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(identifier: "GMT")
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        return f
    }()

    private func get(_ path: [String], _ r: HTTPRequest, _ http: HTTPConnection) async throws {
        let e = try await tree.find(path)
        guard !e.isFolder else { throw HTTPError(status: 405) }
        var start: UInt64 = 0, end = e.size, status = 200
        var headers = ["Accept-Ranges": "bytes", "Content-Type": "application/octet-stream", "ETag": "\"\(Self.tag(e))\"",
                       "Last-Modified": Self.httpDate.string(from: e.modified ?? Date(timeIntervalSince1970: 0))]
        if let range = r.headers["range"], range.hasPrefix("bytes="), !range.contains(",") {
            let bounds = range.dropFirst(6).split(separator: "-", maxSplits: 1, omittingEmptySubsequences: false).map { UInt64($0) }
            guard bounds.count == 2 else { throw HTTPError(status: 400) }
            if let from = bounds[0] { start = from; if let to = bounds[1], to < end { end = to + 1 } }
            else if let last = bounds[1] { start = e.size - min(last, e.size) }
            guard start < end else { return try await respond(http, 416, ["Content-Range": "bytes */\(e.size)"]) }
            status = 206
            headers["Content-Range"] = "bytes \(start)-\(end - 1)/\(e.size)"
        }
        headers["Content-Length"] = String(end - start)
        // The first bytes before the headers: if the phone says no, there is still time to say so.
        var part = r.method == "HEAD" || start == end ? Data() : try await tree.read(e, start, Int(min(end - start, 1 << 20)))
        try await respond(http, status, headers)
        guard r.method == "GET" else { return }
        do {
            while start < end {
                guard !part.isEmpty else { throw ConnectionClosed() }
                try await http.send(part)
                start += UInt64(part.count)
                if start < end { part = try await tree.read(e, start, Int(min(end - start, 1 << 20))) }
            }
        } catch { throw ConnectionClosed() } // too late for an error status: cut the connection
    }

    private func put(_ path: [String], _ r: HTTPRequest, _ body: inout HTTPConnection.Body, _ http: HTTPConnection) async throws {
        guard r.headers["content-range"] == nil else { throw HTTPError(status: 501) }
        if r.headers["expect"]?.lowercased() == "100-continue" { try await http.send(Data("HTTP/1.1 100 Continue\r\n\r\n".utf8)) }
        let writer = try await tree.startWriting(path)
        do {
            while let d = try await http.next(&body) { try await tree.write(writer, d) }
            // A connection cut halfway throws above, so what gets here is complete.
            try await tree.finish(writer)
        } catch {
            await tree.abandon(writer)
            throw error
        }
        if !writer.isVirtual { onChange() }
        try await respond(http, writer.replaces == nil ? 201 : 204)
    }

    private func lock(_ r: HTTPRequest, _ http: HTTPConnection) async throws {
        // There is one client, so any lock is granted.
        let given = r.headers["if"].flatMap { $0.range(of: "opaquelocktoken:[^>]+", options: .regularExpression).map { r.headers["if"]!.self[$0] } }.map(String.init)
        let lock = given ?? "opaquelocktoken:\(UUID().uuidString.lowercased())"
        let xml = """
        <?xml version="1.0" encoding="utf-8"?>
        <D:prop xmlns:D="DAV:"><D:lockdiscovery><D:activelock><D:locktype><D:write/></D:locktype><D:lockscope><D:exclusive/></D:lockscope>\
        <D:depth>0</D:depth><D:timeout>Second-600</D:timeout><D:locktoken><D:href>\(lock)</D:href></D:locktoken></D:activelock></D:lockdiscovery></D:prop>
        """
        try await respond(http, 200, ["Lock-Token": "<\(lock)>", "Content-Type": "application/xml; charset=utf-8"], Data(xml.utf8))
    }
}
