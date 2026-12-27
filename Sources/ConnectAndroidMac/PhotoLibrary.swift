import Foundation
import MTPKit
import Observation

/// Every photo and video found in the usual places, newest first, grouped by month.
@MainActor @Observable
final class PhotoLibrary {
    enum Filter: Hashable { case all, photos, videos }
    struct Section: Identifiable { var id: String; var title: String; var items: [PhoneItem] }

    private(set) var items: [PhoneItem] = []
    private(set) var sections: [Section] = []
    private(set) var albums: [String] = []
    private(set) var isLoading = false
    private(set) var newItems: [PhoneItem] = []
    private(set) var newSize: UInt64 = 0
    private(set) var totalSize: UInt64 = 0
    var filter: Filter = .all { didSet { regroup() } }
    var album: String? { didSet { regroup() } }

    @ObservationIgnored weak var store: DeviceStore?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var log = ImportLog(serial: "")

    func clear() {
        task?.cancel(); task = nil
        items = []; sections = []; albums = []; newItems = []; newSize = 0; totalSize = 0
        isLoading = false; album = nil
    }

    func reload() {
        guard let store, let session = store.session else { return }
        task?.cancel()
        isLoading = true
        log = ImportLog(serial: store.serial)
        let storages = store.storages
        task = Task {
            var found: [PhoneItem] = []
            do {
                for storage in storages {
                    let root = try await session.list(storage: storage.id, parent: 0)
                    var folders: [PhoneItem] = []
                    for name in ["DCIM", "Pictures", "Movies"] {
                        folders += root.filter { $0.isFolder && $0.name == name }.map { PhoneItem(object: $0, folder: []) }
                    }
                    if let whatsApp = try await Self.whatsApp(session, storage.id, root) { folders += whatsApp }
                    var depth = 0
                    while !folders.isEmpty, depth < 5 {
                        var next: [PhoneItem] = []
                        for folder in folders {
                            let children = try await session.list(storage: storage.id, parent: folder.id)
                                .filter { !$0.name.hasPrefix(".") }.map { PhoneItem(object: $0, folder: folder.path) }
                            try Task.checkCancellation()
                            let media = children.filter { $0.kind == .image || $0.kind == .video }
                            next += children.filter { $0.kind == .folder }
                            if !media.isEmpty {
                                found += media
                                // On the first load, show things as they come.
                                if items.count < found.count { show(found) }
                            }
                        }
                        folders = next
                        depth += 1
                    }
                }
                show(found)
                isLoading = false
            } catch is CancellationError {
            } catch {
                isLoading = false
                store.report(error)
            }
        }
    }

    private static func whatsApp(_ s: MTPSession, _ storage: UInt32, _ root: [MTPObject]) async throws -> [PhoneItem]? {
        var level = root, folder: [String] = []
        for name in ["Android", "media", "com.whatsapp", "WhatsApp", "Media"] {
            guard let next = level.first(where: { $0.isFolder && $0.name == name }) else { return nil }
            folder.append(name)
            level = try await s.list(storage: storage, parent: next.id)
        }
        return level.filter { $0.isFolder && ["WhatsApp Images", "WhatsApp Video"].contains($0.name) }.map { PhoneItem(object: $0, folder: folder) }
    }

    private func show(_ found: [PhoneItem]) {
        items = found.sorted { ($0.date ?? .distantPast, $0.name) > ($1.date ?? .distantPast, $1.name) }
        albums = Dictionary(grouping: items, by: { $0.folder.last ?? "" }).sorted { $0.value.count > $1.value.count }.map(\.key)
        if let album, !albums.contains(album) { self.album = nil }
        totalSize = items.reduce(0) { $0 + $1.object.size }
        refreshNew()
        regroup()
    }

    /// "Import new" is about what the camera took, not every WhatsApp picture.
    private func refreshNew() {
        newItems = items.filter { $0.folder.first == "DCIM" && !log.contains($0) }
        newSize = newItems.reduce(0) { $0 + $1.object.size }
    }

    func markImported(_ done: [PhoneItem]) {
        log.add(done)
        refreshNew()
    }

    private func regroup() {
        let shown = items.filter {
            (album == nil || $0.folder.last == album)
                && (filter == .all || (filter == .photos) == ($0.kind == .image))
        }
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate("MMMM yyyy")
        var result: [Section] = []
        let calendar = Calendar.current
        var current: DateComponents?
        for item in shown {
            let month = item.date.map { calendar.dateComponents([.year, .month], from: $0) } ?? DateComponents()
            if month != current || result.isEmpty {
                current = month
                let title = item.date.map { formatter.string(from: $0) } ?? L("No date")
                result.append(Section(id: "\(month.year ?? 0)-\(month.month ?? 0)", title: title.prefix(1).uppercased() + title.dropFirst(), items: []))
            }
            result[result.count - 1].items.append(item)
        }
        sections = result
    }
}

/// What has already been copied from each phone, so that "Import new" never repeats.
struct ImportLog {
    private let url: URL
    private var keys: Set<String>

    /// The demo and the tests keep theirs apart.
    static var directory = Demo.requested == nil
        ? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(AppInfo.name)
        : FileManager.default.temporaryDirectory.appendingPathComponent("demo-\(UUID().uuidString)")

    init(serial: String, directory: URL? = nil) {
        let base = directory ?? Self.directory
        url = base.appendingPathComponent("imported-\(stableHash(serial)).json")
        keys = (try? JSONDecoder().decode(Set<String>.self, from: Data(contentsOf: url))) ?? []
    }
    func contains(_ item: PhoneItem) -> Bool { keys.contains(item.key) }
    mutating func add(_ items: [PhoneItem]) {
        keys.formUnion(items.map(\.key))
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(keys).write(to: url, options: .atomic)
    }
}
