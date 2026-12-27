import AppKit
import CryptoKit
import Observation

/// Asks GitHub for a newer version, tells the user and, if they want, installs it and opens the app again.
@MainActor @Observable
final class Updater: NSObject {
    struct Release: Equatable, Sendable { var version: String, zip: URL, sums: URL }
    struct Problem: LocalizedError { var errorDescription: String? }

    private(set) var available: Release?
    private(set) var isInstalling = false
    @ObservationIgnored private var isAsking = false
    @ObservationIgnored private let isCopying: () -> Bool
    private static let page = URL(string: "https://github.com/\(AppInfo.repository)/releases/latest")!

    init(isCopying: @escaping () -> Bool) { self.isCopying = isCopying }

    // MARK: Looking

    /// On opening and once a day. By the clock: a long sleep would not count the time the Mac is asleep.
    func start() {
        guard Demo.requested == nil else { return }
        Task {
            var last = Date.distantPast
            while true {
                if Settings.checkForUpdates, Date().timeIntervalSince(last) >= 86_400, let latest = try? await Self.latest() {
                    last = Date()
                    available = latest.isNewer(than: AppInfo.version) ? latest : nil
                    // Told once per version; afterwards it stays in the window and in the menu bar panel.
                    if let release = available, Settings.toldVersion != release.version {
                        while isCopying() { try? await Task.sleep(for: .seconds(5)) }
                        Settings.toldVersion = release.version
                        ask()
                    }
                }
                try? await Task.sleep(for: .seconds(last == .distantPast ? 600 : 3600))
            }
        }
    }

    /// From the menu: always answers something.
    @objc func checkNow() {
        Task {
            do {
                let latest = try await Self.latest()
                available = latest.isNewer(than: AppInfo.version) ? latest : nil
                if available != nil { return ask() }
                show(L("You have the latest version"), "\(AppInfo.name) \(AppInfo.version)")
            } catch { show(L("Couldn't check for updates"), L("Check your internet connection and try again.")) }
        }
    }

    // MARK: Asking

    func ask() {
        guard let release = available, !isInstalling, !isAsking else { return }
        isAsking = true
        modal { [self] in
            defer { isAsking = false }
            let alert = NSAlert()
            alert.messageText = L("Version %@ is available", release.version)
            alert.informativeText = L("You have %@. It takes a few seconds and the app opens again by itself.", AppInfo.version)
            alert.addButton(withTitle: L("Update now"))
            alert.addButton(withTitle: L("Later"))
            if alert.runModal() == .alertFirstButtonReturn { install(release) }
        }
    }

    private func show(_ title: String, _ text: String) {
        modal {
            let alert = NSAlert()
            alert.messageText = title
            alert.informativeText = text
            alert.runModal()
        }
    }

    /// From the run loop and not from a task: a modal inside a task would stop every other task, copies included.
    private func modal(_ body: @escaping @MainActor () -> Void) {
        RunLoop.main.perform { MainActor.assumeIsolated { NSApp.activate(ignoringOtherApps: true); body() } }
    }

    // MARK: Installing

    private func install(_ release: Release) {
        isInstalling = true
        Task {
            do {
                try await Self.install(release, over: Bundle.main.bundleURL)
                while isCopying() { try? await Task.sleep(for: .seconds(1)) }
                try Self.openAfterQuitting(Bundle.main.bundleURL)
                NSApp.terminate(nil)
            } catch {
                isInstalling = false
                modal {
                    let alert = NSAlert()
                    alert.messageText = L("Couldn't update")
                    alert.informativeText = error.localizedDescription + "\n" + L("Your version still works. You can also download the new one by hand.")
                    alert.addButton(withTitle: L("Download by hand"))
                    alert.addButton(withTitle: L("Cancel"))
                    if alert.runModal() == .alertFirstButtonReturn { NSWorkspace.shared.open(Self.page) }
                }
            }
        }
    }

    private static func openAfterQuitting(_ app: URL) throws {
        let p = Process()
        p.executableURL = URL(fileURLWithPath: "/bin/sh")
        p.arguments = ["-c", #"while kill -0 "$0" 2>/dev/null; do sleep 0.2; done; open "$1""#, String(getpid()), app.path]
        try p.run()
    }

    nonisolated static func latest() async throws -> Release {
        try parse(await get(URL(string: "https://api.github.com/repos/\(AppInfo.repository)/releases/latest")!))
    }

    nonisolated static func parse(_ json: Data) throws -> Release {
        struct Answer: Decodable {
            struct Asset: Decodable { var name: String, browser_download_url: URL }
            var tag_name: String, assets: [Asset]
        }
        let answer = try JSONDecoder().decode(Answer.self, from: json)
        func asset(_ name: String) throws -> URL {
            guard let a = answer.assets.first(where: { $0.name == name }) else { throw Problem(errorDescription: "\(name)?") }
            return a.browser_download_url
        }
        return Release(version: answer.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "v")), zip: try asset("\(AppInfo.name).zip"), sums: try asset("SHA256SUMS"))
    }

    nonisolated private static func get(_ url: URL) async throws -> Data {
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30))
        if let status = (response as? HTTPURLResponse)?.statusCode, status != 200 { throw URLError(.badServerResponse) }
        return data
    }

    /// Nothing is touched until the new app is whole, signed, and the version it says it is.
    nonisolated static func install(_ release: Release, over app: URL) async throws {
        let files = FileManager.default
        // Opened from the .dmg or from Downloads, macOS runs a read-only copy.
        guard !app.path.contains("/AppTranslocation/"), files.isWritableFile(atPath: app.path), files.isWritableFile(atPath: app.deletingLastPathComponent().path) else {
            throw Problem(errorDescription: L("Move the app to the Applications folder first."))
        }
        async let zipData = get(release.zip)
        async let sumsData = get(release.sums)
        let (zip, sums) = try await (zipData, sumsData)
        let hash = SHA256.hash(data: zip).map { String(format: "%02x", $0) }.joined()
        let damaged = Problem(errorDescription: L("The download is damaged."))
        guard String(decoding: sums, as: UTF8.self).split(separator: "\n").contains("\(hash)  \(AppInfo.name).zip") else { throw damaged }

        // On the same disk as the app, so that the swap is a single step.
        let folder = try files.url(for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: app, create: true)
        defer { try? files.removeItem(at: folder) }
        let packed = folder.appendingPathComponent("new.zip")
        try zip.write(to: packed)
        let ditto = Process()
        ditto.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
        ditto.arguments = ["-x", "-k", packed.path, folder.path]
        try ditto.run()
        ditto.waitUntilExit()
        let new = folder.appendingPathComponent("\(AppInfo.name).app")
        let info = NSDictionary(contentsOf: new.appendingPathComponent("Contents/Info.plist"))
        guard ditto.terminationStatus == 0, info?["CFBundleIdentifier"] as? String == "com.gonzalo.cabletomac",
              info?["CFBundleShortVersionString"] as? String == release.version, isSigned(new) else { throw damaged }
        _ = try files.replaceItemAt(app, withItemAt: new)
    }

    nonisolated private static func isSigned(_ app: URL) -> Bool {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(app as CFURL, [], &code) == errSecSuccess, let code else { return false }
        return SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSCheckAllArchitectures | kSecCSStrictValidate), nil) == errSecSuccess
    }
}

extension Updater.Release {
    func isNewer(than other: String) -> Bool { version.compare(other, options: .numeric) == .orderedDescending }
}
