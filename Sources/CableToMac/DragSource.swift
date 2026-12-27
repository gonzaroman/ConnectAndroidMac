import AppKit
import SwiftUI
import UniformTypeIdentifiers

/// Clicks and drags for a cell. SwiftUI can only drag one item at a time and needs the file beforehand;
/// AppKit's file promises let Finder choose the place and the copy start when dropping.
struct DragSource: NSViewRepresentable {
    var items: () -> [PhoneItem]
    var click: (NSEvent.ModifierFlags, Int) -> Void
    @Environment(DeviceStore.self) private var store

    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ view: DragView, context: Context) {
        view.items = items
        view.click = click
        view.store = store
    }
}

final class DragView: NSView, NSDraggingSource, NSFilePromiseProviderDelegate {
    var items: () -> [PhoneItem] = { [] }
    var click: (NSEvent.ModifierFlags, Int) -> Void = { _, _ in }
    weak var store: DeviceStore?
    private var origin: NSPoint?
    private let promises = OperationQueue()

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    // Dragging a photo must not drag the window.
    override var mouseDownCanMoveWindow: Bool { false }
    override func mouseDown(with event: NSEvent) { origin = event.locationInWindow }

    override func mouseUp(with event: NSEvent) {
        if origin != nil { click(event.modifierFlags, event.clickCount) }
        origin = nil
    }

    override func mouseDragged(with event: NSEvent) {
        guard let origin, hypot(event.locationInWindow.x - origin.x, event.locationInWindow.y - origin.y) > 5 else { return }
        self.origin = nil
        let point = convert(event.locationInWindow, from: nil)
        let dragged = items().enumerated().map { i, item in
            let type = item.object.isFolder ? UTType.folder : UTType(filenameExtension: item.fileExtension) ?? .data
            let provider = NSFilePromiseProvider(fileType: type.identifier, delegate: self)
            provider.userInfo = item
            let d = NSDraggingItem(pasteboardWriter: provider)
            let icon = store?.thumbnails.cached(item) ?? NSWorkspace.shared.icon(for: type)
            let side: CGFloat = 64, scale = side / max(icon.size.width, icon.size.height, 1), shift = CGFloat(min(i, 4)) * 5
            d.setDraggingFrame(NSRect(x: point.x - side / 2 + shift, y: point.y - side / 2 - shift, width: icon.size.width * scale, height: icon.size.height * scale), contents: icon)
            return d
        }
        guard !dragged.isEmpty else { return }
        beginDraggingSession(with: dragged, event: event, source: self)
    }

    func draggingSession(_ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext) -> NSDragOperation {
        context == .outsideApplication ? .copy : []
    }

    func filePromiseProvider(_ provider: NSFilePromiseProvider, fileNameForType type: String) -> String {
        safeName((provider.userInfo as? PhoneItem)?.name ?? "file")
    }
    func operationQueue(for provider: NSFilePromiseProvider) -> OperationQueue { promises }

    func filePromiseProvider(_ provider: NSFilePromiseProvider, writePromiseTo url: URL, completionHandler: @escaping (Error?) -> Void) {
        let item = provider.userInfo as? PhoneItem
        Task { @MainActor [store] in
            guard let item, let store else { return completionHandler(Problem(L("The phone was disconnected."))) }
            store.transfers.save(item, exactly: url) { completionHandler($0.map(Problem.init)) }
        }
    }
}
