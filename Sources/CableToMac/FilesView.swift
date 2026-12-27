import MTPKit
import SwiftUI
import UniformTypeIdentifiers

struct FilesView: View {
    enum Order: String, CaseIterable { case name, date, size }

    @Environment(DeviceStore.self) private var store
    @Environment(Navigation.self) private var navigation
    var storageID: UInt32
    @State private var items: [PhoneItem] = []
    @State private var loading = false
    @State private var failure: String?
    @State private var selection: Set<UInt32> = []
    @State private var anchor: UInt32?
    @State private var search = ""
    @State private var deleting = false
    @State private var renaming: PhoneItem?
    @State private var creating = false
    @State private var newName = ""
    @State private var problem: String?
    @AppStorage("fileOrder") private var order = Order.name
    @AppStorage("showHidden") private var showHidden = false

    private var parent: UInt32 { navigation.folders.last?.id ?? 0 }
    private var shown: [PhoneItem] {
        items.filter { (showHidden || !$0.name.hasPrefix(".")) && (search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)) }
            .sorted { a, b in
                if a.object.isFolder != b.object.isFolder { return a.object.isFolder }
                switch order {
                case .date where a.date != b.date: return (a.date ?? .distantPast) > (b.date ?? .distantPast)
                case .size where a.object.size != b.object.size: return a.object.size > b.object.size
                default: return a.name.localizedStandardCompare(b.name) == .orderedAscending
                }
            }
    }
    private var chosen: [PhoneItem] { shown.filter { selection.contains($0.id) } }

    var body: some View {
        VStack(spacing: 0) {
            header
            breadcrumbs
            Divider()
            content
        }
        .task(id: "\(storageID)/\(parent)/\(store.contentVersion)") { await load() }
        .onChange(of: parent) { items = []; selection = []; search = ""; anchor = nil }
        .confirmDelete(items: chosen, isPresented: $deleting, problem: $problem) { selection = [] }
        .alert(L("New folder"), isPresented: $creating) {
            TextField(L("Name"), text: $newName)
            Button(L("Create")) { let n = newName; Task { problem = await store.createFolder(n, storage: storageID, parent: parent) } }
            Button(L("Cancel"), role: .cancel) {}
        }
        .alert(L("Rename"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(L("Name"), text: $newName)
            Button(L("Rename")) { if let item = renaming { let n = newName; Task { problem = await store.rename(item, to: n) } } }
            Button(L("Cancel"), role: .cancel) {}
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            if selection.isEmpty {
                Button { navigation.folders.removeLast() } label: { Image(systemName: "chevron.left") }
                    .disabled(navigation.folders.isEmpty).keyboardShortcut(.upArrow, modifiers: .command).accessibilityLabel(L("Back"))
                Text(navigation.folders.last?.name ?? L("Files")).font(.title.bold()).lineLimit(1)
                if loading { ProgressView().controlSize(.small) }
                Spacer()
                TextField(L("Search this folder"), text: $search).textFieldStyle(.roundedBorder).frame(width: 170)
                Menu {
                    Picker(L("Sort by"), selection: $order) {
                        Text(L("Name")).tag(Order.name); Text(L("Date")).tag(Order.date); Text(L("Size")).tag(Order.size)
                    }
                    .pickerStyle(.inline)
                    Toggle(L("Show hidden files"), isOn: $showHidden)
                } label: { Image(systemName: "arrow.up.arrow.down") }
                .fixedSize().help(L("Sort by"))
                Button { newName = ""; creating = true } label: { Image(systemName: "folder.badge.plus") }.help(L("New folder")).accessibilityLabel(L("New folder"))
                Button {
                    let urls = Panels.anything(L("Choose what to send to the phone"))
                    store.transfers.send(urls, storage: storageID, parent: parent)
                } label: { Label(L("Send to phone"), systemImage: "arrow.up.circle.fill") }
                .buttonStyle(.borderedProminent)
            } else {
                Text(L("%d selected", selection.count)).font(.title2.bold())
                Spacer()
                Button(L("Cancel")) { selection = [] }.keyboardShortcut(.cancelAction)
                if chosen.count == 1 { Button(L("Rename")) { startRename(chosen[0]) } }
                Button(role: .destructive) { deleting = true } label: { Label(L("Delete"), systemImage: "trash") }.keyboardShortcut(.delete, modifiers: .command)
                Button { save(chosen) } label: { Label(L("Save to Mac…"), systemImage: "square.and.arrow.down") }.buttonStyle(.borderedProminent)
            }
        }
        .labelStyle(.titleAndIcon)
        .controlSize(.large)
        .frame(height: 36)
        .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 8)
    }

    private var breadcrumbs: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                Button(store.storages.first { $0.id == storageID }?.name ?? "") { navigation.folders = [] }
                ForEach(Array(navigation.folders.enumerated()), id: \.element.id) { i, f in
                    Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
                    Button(f.name) { navigation.folders = Array(navigation.folders.prefix(i + 1)) }
                }
            }
            .buttonStyle(.plain).foregroundStyle(.secondary).font(.callout)
        }
        .padding(.horizontal, 24).padding(.bottom, 10)
    }

    @ViewBuilder private var content: some View {
        let list = shown
        if let failure {
            ContentUnavailableView { Label(L("Couldn't open this folder"), systemImage: "exclamationmark.triangle") } description: { Text(failure) } actions: {
                Button(L("Try again")) { Task { await load() } }
            }
        } else if list.isEmpty, !loading {
            if search.isEmpty {
                ContentUnavailableView(L("Empty folder"), systemImage: "folder", description: Text(L("Drag files here to send them to the phone.")))
            } else { ContentUnavailableView.search(text: search) }
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(list) { item in
                        FileRow(item: item, selected: selection.contains(item.id))
                            .overlay { DragSource(items: { selection.contains(item.id) ? chosen : [item] }) { click(item, $0, $1) } }
                            .contextMenu { menu(item) }
                            .accessibilityElement(children: .combine)
                            .accessibilityAddTraits(selection.contains(item.id) ? [.isButton, .isSelected] : .isButton)
                            .accessibilityAction { open(item) }
                    }
                }
                .padding(.horizontal, 14).padding(.vertical, 8)
            }
        }
    }

    @ViewBuilder private func menu(_ item: PhoneItem) -> some View {
        let targets = selection.contains(item.id) ? chosen : [item]
        Button(L("Open")) { open(item) }
        Button(L("Save to Mac…")) { save(targets) }
        Divider()
        Button(L("Rename…")) { startRename(item) }
        Button(L("Delete…"), role: .destructive) { selection = Set(targets.map(\.id)); deleting = true }
    }

    private func load() async {
        guard let session = store.session else { return }
        loading = true
        defer { if !Task.isCancelled { loading = false } }
        do {
            let folder = navigation.folders.map(\.name)
            let found = try await session.list(storage: storageID, parent: parent).map { PhoneItem(object: $0, folder: folder) }
            try Task.checkCancellation()
            items = found
            selection.formIntersection(found.map(\.id))
            failure = nil
        } catch is CancellationError {
        } catch {
            guard !Task.isCancelled else { return }
            failure = describe(error)
            store.report(error)
        }
    }

    private func startRename(_ item: PhoneItem) { newName = item.name; renaming = item }

    private func save(_ items: [PhoneItem]) {
        guard let url = Panels.folder(L("Choose where to save them")) else { return }
        store.transfers.save(items, to: url)
        selection = []
    }

    private func click(_ item: PhoneItem, _ flags: NSEvent.ModifierFlags, _ count: Int) {
        if count == 2 { return open(item) }
        if flags.contains(.shift), let anchor {
            let all = shown
            if let a = all.firstIndex(where: { $0.id == anchor }), let b = all.firstIndex(of: item) {
                selection.formUnion(all[min(a, b)...max(a, b)].map(\.id))
                return
            }
        }
        anchor = item.id
        if flags.contains(.command) {
            if selection.remove(item.id) == nil { selection.insert(item.id) }
        } else {
            selection = selection == [item.id] ? [] : [item.id]
        }
    }

    private func open(_ item: PhoneItem) {
        selection = []
        switch item.kind {
        case .folder: navigation.folders.append(item)
        case .image, .video:
            let media = shown.filter { $0.kind == .image || $0.kind == .video }
            navigation.preview = .init(items: media, index: media.firstIndex(of: item) ?? 0)
        default:
            // Other files are opened with the Mac's app from a temporary copy.
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent("\(AppInfo.name)-\(UUID().uuidString)")
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            let url = folder.appendingPathComponent(safeName(item.name))
            store.transfers.save(item, exactly: url) { error in
                guard error == nil else { return }
                // As with anything downloaded, macOS has to check it before running it.
                var file = url, values = URLResourceValues()
                values.quarantineProperties = [kLSQuarantineAgentNameKey as String: AppInfo.name, kLSQuarantineTypeKey as String: kLSQuarantineTypeOtherDownload as String]
                guard (try? file.setResourceValues(values)) != nil else { return NSWorkspace.shared.activateFileViewerSelecting([url]) }
                NSWorkspace.shared.open(url)
            }
        }
    }
}

private struct FileRow: View {
    @Environment(DeviceStore.self) private var store
    var item: PhoneItem
    var selected: Bool
    @State private var image: NSImage?

    var body: some View {
        HStack(spacing: 12) {
            Group {
                if let image { Image(nsImage: image).resizable().scaledToFill() }
                else if item.kind == .folder { Image(systemName: "folder.fill").font(.title2).foregroundStyle(Color.brand) }
                else { Image(nsImage: NSWorkspace.shared.icon(for: UTType(filenameExtension: item.fileExtension) ?? .data)).resizable().scaledToFit() }
            }
            .frame(width: 32, height: 32).clipShape(RoundedRectangle(cornerRadius: 5))
            Text(item.name).lineLimit(1).truncationMode(.middle)
            Spacer()
            Text(item.date?.formatted(date: .abbreviated, time: .shortened) ?? "").foregroundStyle(.secondary).frame(width: 170, alignment: .trailing)
            Text(item.object.isFolder ? "" : item.object.size.asSize).foregroundStyle(.secondary).frame(width: 80, alignment: .trailing)
        }
        .monospacedDigit()
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(selected ? Color.brand.opacity(0.25) : .clear, in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
        .task(id: item.id) { if item.kind == .image || item.kind == .video { image = await store.thumbnails.load(item) } }
    }
}
