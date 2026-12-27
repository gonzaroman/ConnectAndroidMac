import AppKit
import Observation
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate, NSPopoverDelegate {
    let store = DeviceStore()
    let navigation = Navigation()
    let updates = UpdateChecker()
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var window: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.mainMenu = MainMenu.make()
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.target = self
        statusItem.button?.action = #selector(togglePopover)
        popover.behavior = .transient
        popover.delegate = self
        followPhase()

        // Opened at login: stay quiet until there is a phone.
        let atLogin = NSAppleEventManager.shared().currentAppleEvent?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
        store.onReady = { [weak self] in if Settings.openOnConnect { self?.showWindow(activate: true) } }
        store.start()
        if let demo = Demo.section { navigation.section = demo }
        if !atLogin { showWindow(activate: true) }
        updates.check()
    }

    private func followPhase() {
        withObservationTracking {
            let ready = store.isReady, busy = store.transfers.isBusy
            let symbol = busy ? "arrow.triangle.2.circlepath" : "smartphone"
            let image = NSImage(systemSymbolName: symbol, accessibilityDescription: AppInfo.name)
            image?.isTemplate = true
            statusItem.button?.image = image
            statusItem.button?.appearsDisabled = store.phase == .noPhone
            statusItem.button?.imagePosition = .imageLeading
            statusItem.button?.title = ready ? store.battery.map { " \($0)%" } ?? "" : store.phase == .noPhone ? "" : " …"
            statusItem.button?.toolTip = StatusText(store.phase, name: store.name).title
        } onChange: { [weak self] in
            Task { @MainActor in self?.followPhase() }
        }
    }

    @objc private func togglePopover() {
        if popover.isShown { popover.performClose(nil); return }
        guard let button = statusItem.button else { return }
        let panel = MenuPanel(open: { [weak self] section in
            self?.popover.performClose(nil)
            if let section { self?.navigation.section = section }
            self?.showWindow(activate: true)
        }).environment(store).environment(updates)
        let host = NSHostingController(rootView: panel)
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func popoverDidClose(_ notification: Notification) { popover.contentViewController = nil }

    func showWindow(activate: Bool) {
        if window == nil {
            let root = RootView().environment(store).environment(navigation).environment(updates).tint(.brand)
            let w = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 1040, height: 700),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
            w.title = AppInfo.name
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.contentViewController = NSHostingController(rootView: root)
            w.setContentSize(NSSize(width: 1040, height: 700))
            w.contentMinSize = NSSize(width: 820, height: 560)
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            w.setFrameAutosaveName("main")
            window = w
        }
        NSApp.setActivationPolicy(.regular)
        window?.makeKeyAndOrderFront(nil)
        if activate { NSApp.activate(ignoringOtherApps: true) }
    }

    func applicationWillTerminate(_ notification: Notification) { store.unmountDisk() }

    /// Without its window, it goes on in the menu bar only.
    func windowWillClose(_ notification: Notification) { NSApp.setActivationPolicy(.accessory) }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showWindow(activate: true)
        return true
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard store.transfers.isBusy else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = L("Files are still being copied")
        alert.informativeText = L("If you quit now, the copy will be left unfinished.")
        alert.addButton(withTitle: L("Keep copying"))
        alert.addButton(withTitle: L("Quit anyway"))
        if alert.runModal() == .alertFirstButtonReturn { return .terminateCancel }
        store.transfers.cancelAll()
        // Time to remove the half-written file from the phone.
        Task {
            for _ in 0..<30 where store.transfers.isBusy { try? await Task.sleep(for: .milliseconds(100)) }
            sender.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}

@MainActor @Observable
final class Navigation {
    enum Section: Hashable { case overview, photos, files(UInt32) }
    var section: Section = .overview
    /// Folder open in Files, from the root of the storage.
    var folders: [PhoneItem] = []
    var preview: Preview?
    struct Preview { var items: [PhoneItem]; var index: Int }
}

enum MainMenu {
    @MainActor static func make() -> NSMenu {
        let main = NSMenu()
        func add(_ title: String, _ items: [(String, Selector, String)?]) {
            let item = NSMenuItem(), menu = NSMenu(title: title)
            for i in items {
                if let i { menu.addItem(withTitle: i.0, action: i.1, keyEquivalent: i.2) } else { menu.addItem(.separator()) }
            }
            item.submenu = menu
            main.addItem(item)
        }
        add(AppInfo.name, [
            (L("About %@", AppInfo.name), #selector(NSApplication.orderFrontStandardAboutPanel(_:)), ""), nil,
            (L("Hide %@", AppInfo.name), #selector(NSApplication.hide(_:)), "h"), nil,
            (L("Quit %@", AppInfo.name), #selector(NSApplication.terminate(_:)), "q"),
        ])
        add(L("Edit"), [
            (L("Undo"), Selector(("undo:")), "z"), nil,
            (L("Cut"), #selector(NSText.cut(_:)), "x"), (L("Copy"), #selector(NSText.copy(_:)), "c"),
            (L("Paste"), #selector(NSText.paste(_:)), "v"), (L("Select All"), #selector(NSText.selectAll(_:)), "a"),
        ])
        add(L("Window"), [
            (L("Close"), #selector(NSWindow.performClose(_:)), "w"),
            (L("Minimize"), #selector(NSWindow.performMiniaturize(_:)), "m"),
        ])
        return main
    }
}

@MainActor @Observable
final class UpdateChecker {
    private(set) var newVersion: String?
    let page = URL(string: "https://github.com/\(AppInfo.repository)/releases/latest")!

    func check() {
        guard Demo.requested == nil else { return }
        Task {
            while true {
                if let v = await Self.latest(), v.compare(AppInfo.version, options: .numeric) == .orderedDescending { newVersion = v }
                try? await Task.sleep(for: .seconds(86_400))
            }
        }
    }

    private static func latest() async -> String? {
        struct Release: Decodable { var tag_name: String }
        let url = URL(string: "https://api.github.com/repos/\(AppInfo.repository)/releases/latest")!
        guard let (data, response) = try? await URLSession.shared.data(from: url), (response as? HTTPURLResponse)?.statusCode == 200,
              let r = try? JSONDecoder().decode(Release.self, from: data) else { return nil }
        return r.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "v"))
    }
}
