import Darwin
import FinderSidebar
import Foundation
import MTPKit

/// The phone as a disk in Finder: the local server plus the system's mount.
public final class PhoneDisk {
    public let server: WebDAVServer
    public private(set) var path: String?
    private let inSidebar: Bool

    /// Outside /Volumes, Finder only lists a disk in its sidebar if it is added to its locations.
    public init(session: MTPSession, storages: [MTPStorage], name: String, inSidebar: Bool = false) {
        self.inSidebar = inSidebar
        server = WebDAVServer(session: session, storages: storages, name: name)
    }

    public var isMounted: Bool {
        guard let path, let url = server.url?.absoluteString else { return false }
        // The system cuts long addresses short, but not before the random word.
        return Self.mounts().contains { $0.path == path && $0.source.hasPrefix(WebDAVServer.start(of: url)) }
    }

    /// Mounts it, unless it already is, and returns where.
    public func mount() async throws -> String {
        if isMounted, let path { return path }
        if server.url == nil { try await server.start() }
        // -S (no system dialogs) matters: without it, as with NetFSMountURLSync, macOS 27 blocks the disk for
        // 90 s after mounting. The price is that macOS doesn't ask for the free space, and Finder can't show it.
        // Finder names the disk after the folder.
        let folder = Self.folder.appendingPathComponent(server.name)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // Before mounting: afterwards it is a network disk, and macOS doesn't let an app opened normally add it.
        var listed = false
        if inSidebar {
            let name = server.name
            listed = await MainActor.run { FinderSidebarAdd(folder as CFURL, name as CFString) }
            if !listed { NSLog("The phone could not be added to Finder's sidebar") }
        }
        // nobrowse: with our own entry in the sidebar, Finder must not add another one called “127.0.0.1”.
        let tool = Process()
        tool.executableURL = URL(fileURLWithPath: "/sbin/mount_webdav")
        tool.arguments = ["-S"] + (listed ? ["-o", "nobrowse"] : []) + ["-v", server.name, server.url!.absoluteString, folder.path]
        tool.standardOutput = FileHandle.nullDevice
        tool.standardError = FileHandle.nullDevice
        let status: Int32 = try await withCheckedThrowingContinuation { c in
            tool.terminationHandler = { c.resume(returning: $0.terminationStatus) }
            do { try tool.run() } catch { tool.terminationHandler = nil; c.resume(throwing: error) }
        }
        guard status == 0 else {
            if inSidebar { FinderSidebarRemoveInside(Self.folder.path + "/" as CFString) }
            rmdir(folder.path)
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(status))
        }
        path = folder.path
        return folder.path
    }

    static let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("ConnectAndroidMac/Disks")

    /// Always by force: the phone may be gone, and Finder must not be left waiting for it.
    public func unmount() {
        if let path {
            if inSidebar { FinderSidebarRemoveInside(Self.folder.path + "/" as CFString) }
            if isMounted { Darwin.unmount(path, MNT_FORCE) }
            rmdir(path) // only goes if empty
        }
        path = nil
        server.stop()
    }

    static func mounts() -> [(path: String, source: String)] {
        var list: UnsafeMutablePointer<statfs>?
        let n = getmntinfo(&list, MNT_NOWAIT)
        guard n > 0, let list else { return [] }
        func text<T>(_ t: T) -> String { withUnsafeBytes(of: t) { String(decoding: $0.prefix { $0 != 0 }, as: UTF8.self) } }
        return (0..<Int(n)).map { (text(list[$0].f_mntonname), text(list[$0].f_mntfromname)) }
    }

    /// Disks left behind if the app was killed.
    public static func removeLeftovers() {
        FinderSidebarRemoveInside(folder.path + "/" as CFString)
        for m in mounts() where m.source.hasPrefix("http://127.0.0.1:") && m.source.contains("/\(WebDAVServer.marker)") {
            Darwin.unmount(m.path, MNT_FORCE)
            rmdir(m.path)
        }
    }
}
