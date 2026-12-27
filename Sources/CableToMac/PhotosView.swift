import SwiftUI

struct PhotoCell: View {
    @Environment(DeviceStore.self) private var store
    var item: PhoneItem
    var selected: Bool
    var selecting: Bool
    var dragged: () -> [PhoneItem]
    var open: (NSEvent.ModifierFlags) -> Void
    var toggle: (() -> Void)?
    @State private var image: NSImage?
    @State private var failed = false
    @State private var hovering = false

    var body: some View {
        Color.clear.aspectRatio(1, contentMode: .fit)
            .overlay {
                if let image { Image(nsImage: image).resizable().scaledToFill() } else {
                    Rectangle().fill(.quaternary)
                    if failed { Image(systemName: item.kind == .video ? "film" : "photo").font(.title2).foregroundStyle(.secondary) }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(alignment: .bottomTrailing) {
                if item.kind == .video { Image(systemName: "play.fill").font(.callout).foregroundStyle(.white).shadow(radius: 3).padding(8) }
            }
            .overlay { if selected { RoundedRectangle(cornerRadius: 8).strokeBorder(Color.brand, lineWidth: 4) } }
            .contentShape(Rectangle())
            .overlay { DragSource(items: dragged) { flags, _ in open(flags) } }
            .overlay(alignment: .topLeading) {
                if let toggle, hovering || selecting {
                    Button(action: toggle) {
                        Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                            .font(.title2).symbolRenderingMode(.palette)
                            .foregroundStyle(.white, selected ? Color.brand : .white).shadow(radius: 2).padding(7).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain).help(L("Select"))
                }
            }
            .onHover { hovering = $0 }
            .task(id: item.id) {
                image = store.thumbnails.cached(item)
                if image == nil { image = await store.thumbnails.load(item); failed = image == nil && !Task.isCancelled }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(item.name)
            .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            .accessibilityAction { open([]) }
    }
}

struct PhotosView: View {
    @Environment(DeviceStore.self) private var store
    @Environment(Navigation.self) private var navigation
    @State private var selection: Set<UInt32> = []
    @State private var anchor: UInt32?
    @State private var deleting = false
    @State private var problem: String?
    @AppStorage("photoSize") private var size = 150.0

    private var shown: [PhoneItem] { store.library.sections.flatMap(\.items) }
    private var chosen: [PhoneItem] { shown.filter { selection.contains($0.id) } }

    var body: some View {
        @Bindable var library = store.library
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                if selection.isEmpty {
                    Text(L("Photos")).font(.title.bold())
                    if library.isLoading { ProgressView().controlSize(.small) }
                    Spacer()
                    Picker("", selection: $library.album) {
                        Text(L("All albums")).tag(String?.none)
                        Divider()
                        ForEach(library.albums, id: \.self) { Text(Self.albumName($0)).tag(String?.some($0)) }
                    }
                    .frame(maxWidth: 180)
                    Picker("", selection: $library.filter) {
                        Text(L("All")).tag(PhotoLibrary.Filter.all)
                        Text(L("Photos")).tag(PhotoLibrary.Filter.photos)
                        Text(L("Videos")).tag(PhotoLibrary.Filter.videos)
                    }
                    .pickerStyle(.segmented).fixedSize()
                    Slider(value: $size, in: 100...260).frame(width: 90).accessibilityLabel(L("Size of the photos"))
                } else {
                    let total = chosen.reduce(UInt64(0)) { $0 + $1.object.size }
                    Text(L("%d selected", selection.count)).font(.title2.bold())
                    Text(total.asSize).foregroundStyle(.secondary)
                    Spacer()
                    Button(L("Cancel")) { selection = [] }.keyboardShortcut(.cancelAction)
                    Button(role: .destructive) { deleting = true } label: { Label(L("Delete"), systemImage: "trash") }
                    Button { store.transfers.importPhotos(chosen); selection = [] } label: { Label(L("Save to Mac"), systemImage: "square.and.arrow.down") }
                        .buttonStyle(.borderedProminent)
                }
            }
            .labelsHidden()
            .labelStyle(.titleAndIcon)
            .controlSize(.large)
            .frame(height: 36)
            .padding(.horizontal, 24).padding(.top, 22).padding(.bottom, 12)

            if library.sections.isEmpty, !library.isLoading {
                ContentUnavailableView(L("No photos here"), systemImage: "photo.on.rectangle.angled")
            } else {
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: size), spacing: 6)], alignment: .leading, spacing: 6) {
                        ForEach(library.sections) { section in
                            Section {
                                ForEach(section.items) { item in
                                    PhotoCell(item: item, selected: selection.contains(item.id), selecting: !selection.isEmpty,
                                              dragged: { selection.contains(item.id) ? chosen : [item] },
                                              open: { click(item, $0) }, toggle: { toggle(item) })
                                        .contextMenu { menu(item) }
                                }
                            } header: { header(section) }
                        }
                    }
                    .padding(.horizontal, 24).padding(.bottom, 24)
                }
            }
        }
        .onChange(of: library.items) { selection.formIntersection(library.items.map(\.id)) }
        .onChange(of: library.album) { selection = [] }
        .onChange(of: library.filter) { selection = [] }
        .confirmDelete(items: chosen, isPresented: $deleting, problem: $problem) { selection = [] }
    }

    static func albumName(_ s: String) -> String {
        ["Camera": L("Camera"), "Screenshots": L("Screenshots")][s] ?? s
    }

    private func header(_ section: PhotoLibrary.Section) -> some View {
        let ids = Set(section.items.map(\.id)), all = ids.isSubset(of: selection)
        return HStack {
            Text(section.title).font(.title3.bold())
            Text("\(section.items.count)").foregroundStyle(.secondary)
            Spacer()
            Button(all ? L("Deselect") : L("Select")) { if all { selection.subtract(ids) } else { selection.formUnion(ids) } }.buttonStyle(.borderless).tint(.brand)
        }
        .padding(.top, 14)
    }

    @ViewBuilder private func menu(_ item: PhoneItem) -> some View {
        let items = selection.contains(item.id) ? chosen : [item]
        Button(L("Save to Mac")) { store.transfers.importPhotos(items) }
        Button(L("Save to…")) { if let url = Panels.folder(L("Choose where to save them")) { store.transfers.save(items, to: url) } }
        Divider()
        Button(L("Delete…"), role: .destructive) { selection = Set(items.map(\.id)); deleting = true }
    }

    private func toggle(_ item: PhoneItem) {
        if selection.remove(item.id) == nil { selection.insert(item.id) }
        anchor = item.id
    }

    private func click(_ item: PhoneItem, _ flags: NSEvent.ModifierFlags) {
        let all = shown
        if flags.contains(.shift), let anchor, let a = all.firstIndex(where: { $0.id == anchor }), let b = all.firstIndex(of: item) {
            selection.formUnion(all[min(a, b)...max(a, b)].map(\.id))
        } else if flags.contains(.command) || !selection.isEmpty {
            toggle(item)
        } else if let i = all.firstIndex(of: item) {
            navigation.preview = .init(items: all, index: i)
        }
    }
}

extension View {
    /// Android has no trash over USB, so deleting always asks.
    func confirmDelete(items: [PhoneItem], isPresented: Binding<Bool>, problem: Binding<String?>, done: @escaping () -> Void) -> some View {
        modifier(ConfirmDelete(items: items, isPresented: isPresented, problem: problem, done: done))
    }
}

private struct ConfirmDelete: ViewModifier {
    @Environment(DeviceStore.self) private var store
    var items: [PhoneItem]
    @Binding var isPresented: Bool
    @Binding var problem: String?
    var done: () -> Void

    func body(content: Content) -> some View {
        content
            .alert(items.count == 1 ? L("Delete “%@” from the phone?", items[0].name) : L("Delete %d items from the phone?", items.count), isPresented: $isPresented) {
                Button(L("Delete"), role: .destructive) {
                    let doomed = items
                    done()
                    Task { problem = await store.delete(doomed) }
                }
                Button(L("Cancel"), role: .cancel) {}
            } message: { Text(L("They are deleted for good: they don't go to the trash.")) }
            .alert(L("Something went wrong"), isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
                Button(L("OK")) {}
            } message: { Text(problem ?? "") }
    }
}
