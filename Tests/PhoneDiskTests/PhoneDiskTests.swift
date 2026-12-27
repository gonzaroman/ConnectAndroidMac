import XCTest
@testable import MTPKit
@testable import PhoneDisk

final class ServerTests: XCTestCase {
    var phone: SimulatedPhone!
    var server: WebDAVServer!
    var base: URL!

    override func setUp() async throws {
        phone = SimulatedPhone()
        let s = try MTPSession(transport: phone)
        server = WebDAVServer(session: s, storages: try await s.storages(), name: "Mi móvil")
        try await server.start()
        base = server.url!
    }
    override func tearDown() { server.stop() }

    @discardableResult
    func send(_ method: String, _ path: String, _ headers: [String: String] = [:], body: Data? = nil) async throws -> (status: Int, data: Data) {
        var r = URLRequest(url: path.isEmpty ? base : URL(string: path, relativeTo: base)!, cachePolicy: .reloadIgnoringLocalCacheData)
        r.httpMethod = method
        headers.forEach { r.setValue($1, forHTTPHeaderField: $0) }
        let (d, resp) = body == nil ? try await URLSession.shared.data(for: r) : try await URLSession.shared.upload(for: r, from: body!)
        return ((resp as! HTTPURLResponse).statusCode, d)
    }
    func names() -> [String] { phone.contents.map(\.name).sorted() }

    func testNeedsTheSecretAddress() async throws {
        let port = base.port!
        for p in ["/", "/x/Mi%20m%C3%B3vil/", "/\(WebDAVServer.marker)/"] {
            let (_, r) = try await URLSession.shared.data(from: URL(string: "http://127.0.0.1:\(port)\(p)")!)
            XCTAssertEqual((r as! HTTPURLResponse).statusCode, 404)
        }
    }

    func testPutGetRangeDelete() async throws {
        let data = Data((0..<5_000_000).map { UInt8(truncatingIfNeeded: $0 / 7) })
        var r = try await send("PUT", "a%20%C3%B1.bin", body: data)
        XCTAssertEqual(r.status, 201)
        XCTAssertEqual(names(), ["a ñ.bin"])
        r = try await send("GET", "a%20n%CC%83.bin") // decomposed, as Finder may ask
        XCTAssertEqual(r.data, data)
        r = try await send("GET", "a%20%C3%B1.bin", ["Range": "bytes=1000000-2999999"])
        XCTAssertEqual(r.status, 206)
        XCTAssertEqual(r.data, data[1_000_000..<3_000_000])
        r = try await send("PUT", "a%20%C3%B1.bin", body: Data("short".utf8))
        XCTAssertEqual(r.status, 204)
        XCTAssertEqual(names(), ["a ñ.bin"])
        r = try await send("GET", "a%20%C3%B1.bin")
        XCTAssertEqual(r.data, Data("short".utf8))
        r = try await send("DELETE", "a%20%C3%B1.bin")
        XCTAssertEqual(r.status, 204)
        r = try await send("GET", "a%20%C3%B1.bin")
        XCTAssertEqual(r.status, 404)
    }

    func testFinderFilesNeverReachThePhone() async throws {
        for n in ["._foto.jpg", ".DS_Store"] {
            let put = try await send("PUT", n, body: Data("x".utf8)).status
            XCTAssertEqual(put, 201)
            let got = try await send("GET", n).data
            XCTAssertEqual(got, Data("x".utf8))
        }
        XCTAssertEqual(names(), [])
    }

    func testFoldersAndMoves() async throws {
        var s = try await send("MKCOL", "uno").status
        XCTAssertEqual(s, 201)
        s = try await send("MKCOL", "uno").status
        XCTAssertEqual(s, 405)
        s = try await send("MKCOL", "no/existe").status
        XCTAssertEqual(s, 409)
        try await send("PUT", "a", body: Data("A".utf8))
        try await send("PUT", "b", body: Data("B".utf8))
        s = try await send("MOVE", "a", ["Destination": base.absoluteString + "b", "Overwrite": "F"]).status
        XCTAssertEqual(s, 412)
        s = try await send("MOVE", "a", ["Destination": base.absoluteString + "b"]).status
        XCTAssertEqual(s, 204)
        let d = try await send("GET", "b").data
        XCTAssertEqual(d, Data("A".utf8))
        s = try await send("MOVE", "b", ["Destination": base.absoluteString + "uno/c"]).status
        XCTAssertEqual(s, 201)
        let xml = String(decoding: try await send("PROPFIND", "uno/", ["Depth": "1"]).data, as: UTF8.self)
        XCTAssertTrue(xml.contains("/uno/c</D:href>"))
        XCTAssertEqual(names(), ["c", "uno"])
        s = try await send("DELETE", "").status
        XCTAssertEqual(s, 403) // never the whole phone
        XCTAssertEqual(names(), ["c", "uno"])
    }

    func testPathsCannotClimb() {
        XCTAssertThrowsError(try HTTPConnection.split("/a/%2e%2e/b"))
        XCTAssertThrowsError(try HTTPConnection.split("/a/x%2Fy"))
        XCTAssertEqual(try HTTPConnection.split("http://h:1/a%20b/c/?q"), ["a b", "c"])
    }

    /// The real thing: macOS mounts it and ordinary programs use it.
    func testMount() async throws {
        let s = try MTPSession(transport: SimulatedPhone())
        let disk = PhoneDisk(session: s, storages: try await s.storages(), name: "ConnectAndroidMac test \(UInt16.random(in: 0...999))")
        let path = try await disk.mount()
        defer { disk.unmount() }
        XCTAssertTrue(disk.isMounted)
        let dir = URL(fileURLWithPath: path).appendingPathComponent("carpeta ñ")
        let file = dir.appendingPathComponent("datos.bin"), data = Data((0..<3_000_000).map { UInt8(truncatingIfNeeded: $0 / 3) })
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
        try data.write(to: file)
        XCTAssertEqual(try Data(contentsOf: file), data)
        try FileManager.default.moveItem(at: file, to: dir.appendingPathComponent("otro.bin"))
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path).filter { !$0.hasPrefix(".") }, ["otro.bin"])
        try FileManager.default.removeItem(at: dir)
        disk.unmount()
        XCTAssertFalse(PhoneDisk.mounts().contains { $0.path == path })
    }
}
