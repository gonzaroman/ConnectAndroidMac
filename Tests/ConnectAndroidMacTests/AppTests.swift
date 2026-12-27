import XCTest
import MTPKit
@testable import ConnectAndroidMac

final class AppTests: XCTestCase {
    func testNames() {
        XCTAssertEqual(freeName("a.jpg") { _ in false }, "a.jpg")
        XCTAssertEqual(freeName("a.jpg") { ["a.jpg", "a (2).jpg"].contains($0) }, "a (3).jpg")
        XCTAssertEqual(freeName("folder") { $0 == "folder" }, "folder (2)")
        XCTAssertEqual(safeName("../../etc"), ".._.._etc")
        XCTAssertEqual(safeName(".."), "_")
    }

    func testImportLogRemembers() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let a = PhoneItem(object: MTPObject(id: 1, name: "a.jpg", size: 5), folder: ["DCIM"])
        var log = ImportLog(serial: "x", directory: dir)
        log.add([a])
        var sameLater = a
        sameLater.object.id = 77 // another connection, another handle
        XCTAssertTrue(ImportLog(serial: "x", directory: dir).contains(sameLater))
        XCTAssertFalse(ImportLog(serial: "y", directory: dir).contains(a))
        sameLater.object.size = 6
        XCTAssertFalse(ImportLog(serial: "x", directory: dir).contains(sameLater))
    }
}
