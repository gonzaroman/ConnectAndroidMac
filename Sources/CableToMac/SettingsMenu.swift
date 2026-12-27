import ServiceManagement
import SwiftUI

struct SettingsMenu: View {
    @State private var openOnConnect = Settings.openOnConnect
    @Environment(DeviceStore.self) private var store
    @State private var showInFinder = Settings.showInFinder
    @State private var notify = Settings.notify
    @Environment(Updater.self) private var updater
    @State private var checkForUpdates = Settings.checkForUpdates
    @State private var atLogin = SMAppService.mainApp.status == .enabled

    var body: some View {
        Menu {
            Toggle(L("Open at login"), isOn: Binding(get: { atLogin }, set: { on in
                do { if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } }
                catch { NSAlert(error: error).runModal() }
                atLogin = SMAppService.mainApp.status == .enabled
            }))
            Toggle(L("Show the window when a phone is connected"), isOn: $openOnConnect)
            Toggle(L("Show the phone in Finder"), isOn: $showInFinder)
            Toggle(L("Notify when connected and disconnected"), isOn: $notify)
            Divider()
            Button(L("Folder for photos: %@…", Settings.photoFolderName)) {
                if let url = Panels.folder(L("Choose where to keep the photos")) { Settings.photoFolder = url }
            }
            Divider()
            Toggle(L("Look for updates automatically"), isOn: $checkForUpdates)
            Button(L("Check for updates…")) { updater.checkNow() }
            Text(L("Installed version: %@", AppInfo.version))
            Divider()
            Link(destination: AppInfo.page) { Label(L("Star or share on GitHub"), systemImage: "star") }
        } label: { Image(systemName: "gearshape") }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(L("Settings"))
        .accessibilityLabel(L("Settings"))
        .onChange(of: openOnConnect) { Settings.openOnConnect = openOnConnect }
        .onChange(of: showInFinder) {
            Settings.showInFinder = showInFinder
            if showInFinder { Task { try? await store.mountDisk() } } else { store.unmountDisk() }
        }
        .onChange(of: checkForUpdates) { Settings.checkForUpdates = checkForUpdates }
        .onChange(of: notify) { Settings.notify = notify }
    }
}

@MainActor enum Panels {
    static func folder(_ message: String) -> URL? {
        let p = NSOpenPanel()
        p.canChooseDirectories = true; p.canChooseFiles = false; p.canCreateDirectories = true
        p.message = message; p.prompt = L("Choose")
        return p.runModal() == .OK ? p.url : nil
    }
    static func anything(_ message: String) -> [URL] {
        let p = NSOpenPanel()
        p.canChooseDirectories = true; p.canChooseFiles = true; p.allowsMultipleSelection = true
        p.message = message; p.prompt = L("Send")
        return p.runModal() == .OK ? p.urls : []
    }
}
