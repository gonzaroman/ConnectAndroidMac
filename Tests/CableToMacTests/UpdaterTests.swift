import CryptoKit
import XCTest
@testable import CableToMac

final class UpdaterTests: XCTestCase {
    private var dir: URL!
    override func setUpWithError() throws {
        dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }
    override func tearDown() { try? FileManager.default.removeItem(at: dir) }

    func testAnswerFromGitHub() throws {
        func json(_ names: [String]) -> Data {
            Data(#"{"tag_name":"v1.10.0","assets":[\#(names.map { #"{"name":"\#($0)","browser_download_url":"https://example.com/\#($0)"}"# }.joined(separator: ","))]}"#.utf8)
        }
        let r = try Updater.parse(json(["CableToMac.dmg", "CableToMac.zip", "SHA256SUMS"]))
        XCTAssertEqual(r.version, "1.10.0")
        XCTAssertEqual(r.zip.lastPathComponent, "CableToMac.zip")
        XCTAssertTrue(r.isNewer(than: "1.9.2"))
        XCTAssertFalse(r.isNewer(than: "1.10.0"))
        XCTAssertFalse(r.isNewer(than: "2.0.0"))
        XCTAssertThrowsError(try Updater.parse(json(["CableToMac.dmg"]))) // still being uploaded
    }

    func testInstallsOnlyWhatIsRight() async throws {
        let app = dir.appendingPathComponent("Apps/CableToMac.app")
        try makeApp(at: app, version: "1.0.0")
        let good = try release("1.1.0")
        var wrongHash = good
        wrongHash.sums = dir.appendingPathComponent("bad")
        try Data("\(String(repeating: "0", count: 64))  CableToMac.zip\n".utf8).write(to: wrongHash.sums)
        var wrongVersion = good
        wrongVersion.version = "1.2.0"
        for bad in [wrongHash, wrongVersion, try release("1.1.0", spoil: true), try release("1.1.0", id: "com.example.other")] {
            do { try await Updater.install(bad, over: app); XCTFail("It should not install") } catch {}
            XCTAssertEqual(version(app), "1.0.0")
        }
        try await Updater.install(good, over: app)
        XCTAssertEqual(version(app), "1.1.0")
        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: app.deletingLastPathComponent().path), ["CableToMac.app"])
    }

    private func version(_ app: URL) -> String? {
        NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))?["CFBundleShortVersionString"] as? String
    }

    private func run(_ tool: String, _ args: String...) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: tool); p.arguments = args; p.standardError = FileHandle.nullDevice
        try p.run(); p.waitUntilExit()
        XCTAssertEqual(p.terminationStatus, 0, tool)
    }

    private func makeApp(at app: URL, version: String, id: String = "com.gonzalo.cabletomac") throws {
        let mac = app.appendingPathComponent("Contents/MacOS")
        try FileManager.default.createDirectory(at: mac, withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: URL(fileURLWithPath: "/usr/bin/true"), to: mac.appendingPathComponent("CableToMac"))
        let info: NSDictionary = ["CFBundleIdentifier": id, "CFBundleShortVersionString": version, "CFBundleExecutable": "CableToMac", "CFBundlePackageType": "APPL"]
        try info.write(to: app.appendingPathComponent("Contents/Info.plist"))
        try run("/usr/bin/codesign", "--force", "--sign", "-", app.path)
    }

    private func release(_ version: String, id: String = "com.gonzalo.cabletomac", spoil: Bool = false) throws -> Updater.Release {
        let d = dir.appendingPathComponent(UUID().uuidString), app = d.appendingPathComponent("CableToMac.app")
        try makeApp(at: app, version: version, id: id)
        if spoil { try Data("x".utf8).write(to: app.appendingPathComponent("Contents/extra")) }
        let zip = d.appendingPathComponent("CableToMac.zip"), sums = d.appendingPathComponent("SHA256SUMS")
        try run("/usr/bin/ditto", "-c", "-k", "--keepParent", app.path, zip.path)
        let hash = SHA256.hash(data: try Data(contentsOf: zip)).map { String(format: "%02x", $0) }.joined()
        try Data("\(hash)  CableToMac.zip\n".utf8).write(to: sums)
        return .init(version: version, zip: zip, sums: sums)
    }
}
