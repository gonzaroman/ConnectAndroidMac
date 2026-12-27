import MTPKit
import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    @Environment(DeviceStore.self) private var store
    @Environment(Navigation.self) private var navigation
    @State private var dropping = false

    var body: some View {
        Group {
            if store.isReady { main } else { ConnectGuide() }
        }
        .frame(minWidth: 820, minHeight: 560)
        .background(.background)
        .overlay(alignment: .topTrailing) { if !store.isReady { SettingsMenu().padding(14) } }
        .animation(.smooth(duration: 0.35), value: store.phase)
        .onChange(of: store.isReady) { if !store.isReady { navigation.section = .overview; navigation.folders = []; navigation.preview = nil } }
    }

    private var main: some View {
        HStack(spacing: 0) {
            Sidebar()
            Divider().ignoresSafeArea()
            VStack(spacing: 0) {
                Group {
                    switch navigation.section {
                    case .overview: OverviewView()
                    case .photos: PhotosView()
                    case .files(let id): FilesView(storageID: id)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                TransferBar()
            }
            .overlay { if dropping { DropHint(place: dropPlace) } }
            .onDrop(of: [.fileURL], isTargeted: $dropping, perform: drop)
        }
        .overlay { if navigation.preview != nil { PreviewView() } }
    }

    // MARK: Files dropped from Finder

    /// The open folder, or Download from any other place.
    private var dropPlace: String {
        if case .files(let id) = navigation.section {
            return navigation.folders.last?.name ?? store.storages.first { $0.id == id }?.name ?? ""
        }
        return "Download"
    }

    private func drop(_ providers: [NSItemProvider]) -> Bool {
        Task {
            var urls: [URL] = []
            for p in providers {
                if let url = await withCheckedContinuation({ (c: CheckedContinuation<URL?, Never>) in
                    _ = p.loadObject(ofClass: URL.self) { url, _ in c.resume(returning: url) }
                }), url.isFileURL { urls.append(url) }
            }
            if case .files(let id) = navigation.section {
                store.transfers.send(urls, storage: id, parent: navigation.folders.last?.id ?? 0)
            } else if let storage = store.storages.first, let session = store.session {
                do {
                    let found = try await session.list(storage: storage.id, parent: 0).first { $0.isFolder && $0.name == "Download" }?.id
                    let folder: UInt32
                    if let found { folder = found } else { folder = try await session.createFolder(name: "Download", storage: storage.id, parent: 0) }
                    store.transfers.send(urls, storage: storage.id, parent: folder)
                } catch { store.report(error) }
            }
        }
        return true
    }
}

private struct DropHint: View {
    var place: String
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "arrow.down.to.line.circle.fill").font(.system(size: 52)).foregroundStyle(Color.brand)
            Text(L("Drop to send to “%@”", place)).font(.title2.bold())
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.ultraThinMaterial)
        .overlay { RoundedRectangle(cornerRadius: 16).strokeBorder(Color.brand, style: StrokeStyle(lineWidth: 3, dash: [10])).padding(12) }
        .allowsHitTesting(false)
    }
}

private struct Sidebar: View {
    @Environment(DeviceStore.self) private var store
    @Environment(Navigation.self) private var navigation
    @Environment(UpdateChecker.self) private var updates

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                PhoneDrawing().frame(width: 22, height: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(store.name).font(.headline).lineLimit(1)
                    HStack(spacing: 5) {
                        Circle().fill(Color.brand).frame(width: 7, height: 7)
                        Text(L("Connected")).font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .padding(.horizontal, 10).padding(.bottom, 14)
            row(L("Overview"), "smartphone", .overview)
            row(L("Photos"), "photo.on.rectangle.angled", .photos)
            ForEach(store.storages) { s in
                row(store.storages.count == 1 ? L("Files") : s.name, s.isRemovable ? "sdcard" : "folder.fill", .files(s.id))
            }
            Spacer()
            if let v = updates.newVersion {
                Link(destination: updates.page) { Label(L("Version %@ is available", v), systemImage: "arrow.down.circle.fill") }
                    .font(.callout).padding(10)
            }
            SettingsMenu().padding(10)
        }
        .padding(.horizontal, 10).padding(.top, 18)
        .frame(width: 210)
        .background(.quaternary.opacity(0.35))
    }

    private func row(_ title: String, _ symbol: String, _ section: Navigation.Section) -> some View {
        let selected = navigation.section == section
        return Button {
            if selected { navigation.folders = [] } else { navigation.folders = []; navigation.section = section }
        } label: {
            Label { Text(title).lineLimit(1) } icon: { Image(systemName: symbol).frame(width: 22).foregroundStyle(selected ? .white : Color.brand) }
                .foregroundStyle(selected ? .white : .primary)
                .padding(.vertical, 7).padding(.horizontal, 10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(selected ? Color.brand : .clear, in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The page you land on after plugging the phone in.
struct OverviewView: View {
    @Environment(DeviceStore.self) private var store
    @Environment(Navigation.self) private var navigation
    @State private var problem: String?

    var body: some View {
        let library = store.library
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(spacing: 22) {
                    PhoneDrawing().frame(width: 62, height: 122)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(store.name).font(.system(size: 30, weight: .bold))
                        HStack(spacing: 14) {
                            if store.model != store.name, !store.model.isEmpty { Text(store.model).foregroundStyle(.secondary) }
                            if let b = store.battery { BatteryLabel(level: b) }
                        }
                    }
                    Spacer()
                    Button { Task { problem = await store.openInFinder() } } label: { Label(L("Open in Finder"), systemImage: "macwindow") }
                        .controlSize(.large)
                }
                importCard(library)
                card {
                    VStack(spacing: 18) {
                        ForEach(Array(store.storages.enumerated()), id: \.element.id) { i, s in
                            StorageBar(storage: s, photos: library.items.reduce(0) { $1.object.storage == s.id ? $0 + $1.object.size : $0 })
                        }
                    }
                }
                if !library.items.isEmpty {
                    HStack {
                        Text(L("Latest photos")).font(.title2.bold())
                        Spacer()
                        Button(L("See all")) { navigation.section = .photos }.buttonStyle(.borderless).tint(.brand)
                    }
                    let recent = Array(library.items.prefix(12))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], spacing: 8) {
                        ForEach(Array(recent.enumerated()), id: \.element.id) { i, item in
                            PhotoCell(item: item, selected: false, selecting: false, dragged: { [item] },
                                      open: { _ in navigation.preview = .init(items: library.items, index: i) }, toggle: nil)
                        }
                    }
                }
                Label(L("Drag files from Finder onto this window to send them to the phone."), systemImage: "hand.draw")
                    .font(.callout).foregroundStyle(.secondary)
            }
            .padding(28).padding(.top, 8)
        }
        .alert(L("Something went wrong"), isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button(L("OK")) {}
        } message: { Text(problem ?? "") }
    }

    private func importCard(_ library: PhotoLibrary) -> some View {
        card {
            HStack(spacing: 16) {
                Image(systemName: "square.and.arrow.down.on.square").font(.system(size: 28)).foregroundStyle(Color.brand).frame(width: 40)
                VStack(alignment: .leading, spacing: 3) {
                    if library.isLoading, library.items.isEmpty {
                        Text(L("Looking for your photos…")).font(.headline)
                    } else if library.newItems.isEmpty {
                        Text(L("All the photos from the camera are on this Mac")).font(.headline)
                    } else {
                        Text(library.newItems.count == 1 ? L("1 new photo or video") : L("%d new photos and videos", library.newItems.count)).font(.headline)
                        Text(L("%@ · They will be saved in “%@”", library.newSize.asSize, Settings.photoFolderName)).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if library.isLoading { ProgressView().controlSize(.small) }
                Button(L("Import new")) { store.transfers.importPhotos(library.newItems) }
                    .buttonStyle(.borderedProminent).controlSize(.large)
                    .disabled(library.newItems.isEmpty || library.isLoading || store.transfers.isBusy)
            }
        }
    }

    private func card(@ViewBuilder _ content: () -> some View) -> some View {
        content().padding(18).frame(maxWidth: .infinity)
            .background(.quaternary.opacity(0.4), in: RoundedRectangle(cornerRadius: 14))
    }
}

// MARK: - Transfers

struct TransferBar: View {
    @Environment(DeviceStore.self) private var store

    var body: some View {
        let jobs = store.transfers.jobs
        if !jobs.isEmpty {
            VStack(spacing: 0) {
                Divider()
                ScrollView {
                    VStack(spacing: 10) { ForEach(jobs) { JobRow(job: $0) } }.padding(14)
                }
                .frame(height: min(CGFloat(jobs.count) * 50 + 18, 170))
            }
            .background(.bar)
            .transition(.move(edge: .bottom))
        }
    }
}

private struct JobRow: View {
    @Environment(DeviceStore.self) private var store
    var job: TransferJob

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol).font(.title2).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 4) {
                Text(job.title).lineLimit(1).truncationMode(.middle)
                if job.state == .running { ProgressView(value: job.fraction) }
                Text(detail).font(.caption).foregroundStyle(.secondary).monospacedDigit().lineLimit(2)
            }
            Spacer(minLength: 0)
            if case .finished = job.state, let first = job.result.first {
                Button(L("Show in Finder")) { NSWorkspace.shared.activateFileViewerSelecting(job.result.count > 50 ? [first] : job.result) }
            }
            if job.canRetry { Button(L("Try again")) { store.transfers.retry(job) } }
            Button { job.isOver ? store.transfers.dismiss(job) : store.transfers.cancel(job) } label: { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.plain).foregroundStyle(.secondary)
                .help(job.isOver ? L("Close") : L("Cancel")).accessibilityLabel(job.isOver ? L("Close") : L("Cancel"))
        }
    }

    private var symbol: String {
        switch job.state {
        case .finished: return "checkmark.circle.fill"
        case .failed: return "exclamationmark.triangle.fill"
        default: return job.direction == .toMac ? "arrow.down.circle.fill" : "arrow.up.circle.fill"
        }
    }
    private var color: Color { if case .failed = job.state { return .orange }; return .brand }
    private var detail: String {
        switch job.state {
        case .waiting: return L("Waiting")
        case .running:
            let speed = store.transfers.speed
            let left = speed > 0 ? Double(job.total - min(job.done, job.total)) / speed : 0
            var text = L("%@ of %@", job.done.asSize, job.total.asSize)
            if speed > 0 { text += " · \(UInt64(speed).asSize)/s" }
            if left > 5, let t = Self.remaining.string(from: left) { text += " · " + L("%@ left", t) }
            return text
        case .finished: return job.direction == .toMac ? L("Saved on the Mac") : L("Sent to the phone")
        case .failed(let m): return m
        case .cancelled: return L("Cancelled")
        }
    }
    private static let remaining: DateComponentsFormatter = {
        let f = DateComponentsFormatter()
        f.unitsStyle = .short; f.maximumUnitCount = 1; f.allowedUnits = [.hour, .minute, .second]
        return f
    }()
}

struct TransferSummary: View {
    @Environment(DeviceStore.self) private var store
    var body: some View {
        if let job = store.transfers.jobs.first(where: { $0.state == .running }) {
            VStack(alignment: .leading, spacing: 4) {
                Text(L("Copying %@", job.title)).font(.callout).lineLimit(1).truncationMode(.middle)
                ProgressView(value: job.fraction)
            }
        }
    }
}
