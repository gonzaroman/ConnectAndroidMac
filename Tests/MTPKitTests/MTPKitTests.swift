import XCTest
@testable import MTPKit

func pattern(_ n: Int) -> Data {
    let words = (0..<UInt32(n / 4 + 1)).map { $0 &* 2_654_435_761 }
    return words.withUnsafeBytes { Data($0.prefix(n)) }
}

final class DatasetTests: XCTestCase {
    func testHeader() throws {
        let h = MTPHeader(length: 16, type: .command, code: 0x1002, transaction: 7)
        XCTAssertEqual(Array(h.encoded), [16, 0, 0, 0, 1, 0, 2, 0x10, 7, 0, 0, 0])
        XCTAssertEqual(try MTPHeader(parsing: h.encoded), h)
        XCTAssertThrowsError(try MTPHeader(parsing: Data([1, 2])))
    }
    func testStrings() throws {
        for s in ["", "a", "Vídeo ñ 📷.mp4"] {
            var w = ByteWriter(); w.string(s)
            var r = ByteReader(w.data)
            XCTAssertEqual(try r.string(), s)
            XCTAssertEqual(r.remaining, 0)
        }
        var bad = ByteReader(Data([200, 1]))
        XCTAssertThrowsError(try bad.string())
    }
    func testArrayLongerThanData() {
        var r = ByteReader(Data([0xFF, 0xFF, 0xFF, 0xFF, 1]))
        XCTAssertThrowsError(try r.array32())
    }
    func testDates() {
        let utc = MTPDate.parse("20260102T030405Z")!
        XCTAssertEqual(utc.timeIntervalSince1970, 1_767_323_045)
        XCTAssertEqual(MTPDate.parse("20260102T040405+0100"), utc)
        XCTAssertEqual(MTPDate.parse("20260102T030405.0Z"), utc)
        let local = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertEqual(MTPDate.parse(MTPDate.format(local)), local)
        for s in ["", "2026", "garbage-garbage!", "20261302T000000"] { XCTAssertNil(MTPDate.parse(s)) }
    }
    func testPropListOver4GB() throws {
        var w = ByteWriter()
        w.u32(3)
        w.u32(5); w.u16(0xDC04); w.u16(8); w.u64(6_000_000_000)
        w.u32(5); w.u16(0xDC41); w.u16(10); w.u64(1); w.u64(2) // 128-bit identifier, ignored
        w.u32(5); w.u16(0xDC07); w.u16(0xFFFF); w.string("big.mp4")
        let o = try MTPObject.parsePropList(w.data)
        XCTAssertEqual(o.count, 1)
        XCTAssertEqual(o[0].size, 6_000_000_000)
        XCTAssertEqual(o[0].name, "big.mp4")
    }
    func testOwner() {
        XCTAssertEqual(USBRegistry.parseOwner("pid 5271, adb")?.name, "adb")
        XCTAssertEqual(USBRegistry.parseOwner("pid 5271, adb")?.pid, 5271)
        XCTAssertNil(USBRegistry.parseOwner("nonsense"))
    }
}

final class DetectionTests: XCTestCase {
    private func mode(_ vendor: Int, _ i: [(Int, Int, Int, String)]) -> USBPhone.Mode? {
        DeviceSnapshot(vendorID: vendor, product: "x", vendor: "y",
                       interfaces: i.enumerated().map { .init(id: UInt64($0.offset), cls: $0.element.0, sub: $0.element.1, proto: $0.element.2, name: $0.element.3) }).mode
    }
    func testModes() {
        XCTAssertEqual(mode(0x2717, [(6, 1, 1, "MTP"), (255, 66, 1, "ADB Interface")]), .transfer(interfaceID: 0))
        XCTAssertEqual(mode(0x2717, [(255, 66, 1, "ADB Interface")]), .chargeOnly)
        XCTAssertEqual(mode(0x2717, []), .chargeOnly)
        XCTAssertEqual(mode(0x9999, [(255, 255, 0, "MTP")]), .transfer(interfaceID: 0)) // unknown brand
    }
    func testNotPhones() {
        XCTAssertNil(mode(0x05AC, [(6, 1, 1, "PTP")])) // iPhone
        XCTAssertNil(mode(0x04A9, [(6, 1, 1, "")]))    // Canon camera
        XCTAssertNil(mode(0x04E8, [(8, 6, 80, "")]))   // Samsung disk
        XCTAssertNil(mode(0x17EF, [(3, 1, 1, "")]))    // Lenovo keyboard
    }
}

final class SessionTests: XCTestCase {
    var dir: URL!
    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    func testListing() async throws {
        for android in [true, false] {
            let phone = SimulatedPhone(android: android)
            let folder = phone.add("DCIM", Data(), folder: true)
            _ = phone.add("a.jpg", pattern(10), parent: folder.id)
            _ = phone.add("huge.mp4", Data(), parent: folder.id)
            phone.fakeSize[102] = 5_000_000_000
            let s = try MTPSession(transport: phone)
            let root = try await s.list(storage: 1, parent: 0)
            XCTAssertEqual(root.map(\.name), ["DCIM"])
            XCTAssertTrue(root[0].isFolder)
            let files = try await s.list(storage: 1, parent: folder.id).sorted { $0.name < $1.name }
            XCTAssertEqual(files.map(\.name), ["a.jpg", "huge.mp4"])
            XCTAssertEqual(files.map(\.size), [10, 5_000_000_000])
        }
    }

    /// Sizes around packet, transfer and chunk limits, where zero-length packets matter.
    func testRoundTrip() async throws {
        let sizes = [0, 1, 499, 500, 501, 512, 65524, 65536, (1 << 20) - 12, 1 << 20, 4 << 20, (4 << 20) + 1, 9_000_000]
        for android in [true, false] {
            let phone = SimulatedPhone(android: android)
            let s = try MTPSession(transport: phone)
            for size in sizes {
                let src = dir.appendingPathComponent("src"), dst = dir.appendingPathComponent("dst")
                try pattern(size).write(to: src)
                let h = try await s.upload(src, name: "f\(size)", storage: 1, parent: 0)
                XCTAssertEqual(phone.files[h]?.data, pattern(size), "upload \(size)")
                let o = try await s.object(h)
                try await s.download(o, to: dst)
                XCTAssertEqual(try Data(contentsOf: dst), pattern(size), "download \(size)")
                try FileManager.default.removeItem(at: dst)
            }
        }
    }

    func testUnplugLeavesNothingBehind() async throws {
        let phone = SimulatedPhone()
        let o = phone.add("v.mp4", pattern(9_000_000))
        let s = try MTPSession(transport: phone)
        phone.unplugAfterReads = 4
        do { try await s.download(o, to: dir.appendingPathComponent("v.mp4")); XCTFail("should fail") }
        catch { XCTAssertEqual(error as? MTPError, .disconnected) }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), [])
        XCTAssertTrue(phone.closed)
        do { _ = try await s.storages(); XCTFail("should fail") } catch { XCTAssertEqual(error as? MTPError, .disconnected) }
    }

    func testWrongSizeIsNotAccepted() async throws {
        let phone = SimulatedPhone()
        var o = phone.add("v.mp4", pattern(100))
        o.size = 200
        let s = try MTPSession(transport: phone)
        do { try await s.download(o, to: dir.appendingPathComponent("v")); XCTFail("should fail") }
        catch { XCTAssertEqual(error as? MTPError, .sizeMismatch(expected: 200, got: 100)) }
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: dir.path), [])
    }

    func testCancelledUploadIsRemovedFromPhone() async throws {
        let phone = SimulatedPhone()
        let s = try MTPSession(transport: phone)
        let src = dir.appendingPathComponent("src")
        try pattern(20_000_000).write(to: src)
        var task: Task<UInt32, Error>!
        let started = expectation(description: "started")
        started.assertForOverFulfill = false
        task = Task { try await s.upload(src, name: "x", storage: 1, parent: 0) { _ in started.fulfill(); Thread.sleep(forTimeInterval: 0.05) } }
        await fulfillment(of: [started], timeout: 10)
        task.cancel()
        do { _ = try await task.value; XCTFail("should fail") } catch { XCTAssertTrue(error is CancellationError) }
        XCTAssertTrue(phone.files.isEmpty)
        XCTAssertFalse(phone.closed)
    }

    func testDeviceErrorsKeepTheSession() async throws {
        let phone = SimulatedPhone()
        let s = try MTPSession(transport: phone)
        do { try await s.delete(1); XCTFail("should fail") } catch { XCTAssertEqual(error as? MTPError, .response(0x2009)) }
        phone.staleResponse = true
        let h = try await s.createFolder(name: "new", storage: 1, parent: 0)
        try await s.rename(h, to: "renamed ñ")
        XCTAssertEqual(phone.files[h]?.object.name, "renamed ñ")
        do { try await s.rename(h, to: "a/b"); XCTFail("should fail") } catch { XCTAssertEqual(error as? MTPError, .nameNotAllowed) }
    }
}
