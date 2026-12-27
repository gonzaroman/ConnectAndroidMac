import Foundation
import Network

struct HTTPError: Error { var status: Int }
struct ConnectionClosed: Error {}

struct HTTPRequest {
    var method: String
    /// Decoded, without the query, split by "/".
    var path: [String]
    var headers: [String: String]
}

/// One client connection, read and written with async calls.
final class HTTPConnection {
    private let connection: NWConnection
    private var buffer = Data()

    init(_ c: NWConnection) { connection = c }
    func start(on queue: DispatchQueue) { connection.start(queue: queue) }
    func cancel() { connection.cancel() }

    private func fill() async throws {
        let data: Data = try await withCheckedThrowingContinuation { c in
            connection.receive(minimumIncompleteLength: 1, maximumLength: 1 << 20) { data, _, _, error in
                if let data, !data.isEmpty { c.resume(returning: data) } else { c.resume(throwing: error ?? ConnectionClosed()) }
            }
        }
        buffer.append(data)
    }

    func send(_ data: Data) async throws {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            connection.send(content: data, completion: .contentProcessed { e in if let e { c.resume(throwing: e) } else { c.resume() } })
        }
    }

    private func line(limit: Int = 16_384) async throws -> String {
        while true {
            if let r = buffer.range(of: Data("\r\n".utf8)) {
                let s = String(decoding: buffer[buffer.startIndex..<r.lowerBound], as: UTF8.self)
                buffer = Data(buffer[r.upperBound...])
                return s
            }
            guard buffer.count < limit else { throw HTTPError(status: 431) }
            try await fill()
        }
    }

    func readRequest() async throws -> HTTPRequest {
        var first = try await line()
        while first.isEmpty { first = try await line() }
        let parts = first.split(separator: " ")
        guard parts.count == 3 else { throw HTTPError(status: 400) }
        var headers: [String: String] = [:]
        while true {
            let l = try await line()
            if l.isEmpty { break }
            guard headers.count < 100, let colon = l.firstIndex(of: ":") else { throw HTTPError(status: 400) }
            headers[l[..<colon].lowercased()] = l[l.index(after: colon)...].trimmingCharacters(in: .whitespaces)
        }
        return HTTPRequest(method: String(parts[0]), path: try Self.split(String(parts[1])), headers: headers)
    }

    /// Accepts "/a/b" and "http://host/a/b". Refuses anything that could climb out.
    static func split(_ target: String) throws -> [String] {
        var t = target[...]
        if let scheme = t.range(of: "://") {
            t = t[scheme.upperBound...]
            t = t.firstIndex(of: "/").map { t[$0...] } ?? "/"
        }
        if let q = t.firstIndex(of: "?") { t = t[..<q] }
        return try t.split(separator: "/").map {
            guard let s = String($0).removingPercentEncoding, !s.contains("/"), !s.contains("\0"), s != ".", s != ".." else { throw HTTPError(status: 400) }
            return s
        }
    }

    /// The body of a request, whichever way its length is given.
    struct Body {
        enum Kind { case fixed(Int), chunked(left: Int, started: Bool), done }
        var kind: Kind
        init(_ r: HTTPRequest) {
            if r.headers["transfer-encoding"]?.lowercased().contains("chunked") == true { kind = .chunked(left: 0, started: false) }
            else if let n = r.headers["content-length"].flatMap({ Int($0) }), n > 0 { kind = .fixed(n) }
            else { kind = .done }
        }
    }

    func next(_ body: inout Body) async throws -> Data? {
        func take(_ n: Int) async throws -> Data {
            if buffer.isEmpty { try await fill() }
            let d = Data(buffer.prefix(n))
            buffer = Data(buffer.dropFirst(d.count))
            return d
        }
        switch body.kind {
        case .done: return nil
        case .fixed(let left):
            let d = try await take(left)
            body.kind = d.count == left ? .done : .fixed(left - d.count)
            return d
        case .chunked(var left, let started):
            if left == 0 {
                if started { _ = try await line() } // end of the previous chunk
                guard let n = Int(try await line().split(separator: ";").first ?? "", radix: 16), n >= 0 else { throw HTTPError(status: 400) }
                if n == 0 {
                    while try await !line().isEmpty {}
                    body.kind = .done
                    return nil
                }
                left = n
            }
            let d = try await take(left)
            body.kind = .chunked(left: left - d.count, started: true)
            return d
        }
    }
}
