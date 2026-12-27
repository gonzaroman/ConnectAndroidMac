import SwiftUI

/// What to tell the user in every situation, and what to do about it.
struct StatusText {
    var title: String, detail: String, steps: [String] = [], symbol: String, canRetry = false, waiting = false

    init(_ phase: DeviceStore.Phase, name: String) {
        switch phase {
        case .noPhone:
            title = L("Connect your Android")
            detail = L("Plug it into the Mac with a USB cable. It will show up here by itself.")
            symbol = "cable.connector"; waiting = true
        case .chargeOnly(let n):
            title = L("%@ is only charging", n)
            detail = L("Tell the phone to share its files:")
            steps = [L("Swipe down from the top of the phone's screen."), L("Tap the USB notification (“Charging this device via USB”)."), L("Choose “File transfer”.")]
            symbol = "bolt.fill"; waiting = true
        case .connecting(let n):
            title = L("Connecting to %@…", n); detail = L("Just a moment."); symbol = "smartphone"; waiting = true
        case .locked(let n):
            title = L("Unlock %@", n)
            detail = L("As soon as you unlock it, your photos and files will appear.")
            steps = [L("Unlock the phone's screen."), L("If it asks about using USB, choose “File transfer” or “Allow”.")]
            symbol = "lock.fill"; waiting = true
        case .busy(let n, let owner):
            title = owner.map { L("%@ is using the phone", $0) } ?? L("Another app is using the phone")
            detail = L("Only one app at a time can talk to %@. Close the other one and try again.", n)
            symbol = "exclamationmark.triangle.fill"; canRetry = true
        case .failed(let n, let message):
            title = L("Couldn't connect to %@", n); detail = message
            steps = [L("Unlock the phone."), L("Unplug the cable and plug it in again.")]
            symbol = "exclamationmark.triangle.fill"; canRetry = true
        case .ready:
            title = L("%@ connected", name); detail = ""; symbol = "checkmark.circle.fill"
        }
    }
}

/// Full window guide shown until the phone is ready.
struct ConnectGuide: View {
    @Environment(DeviceStore.self) private var store

    var body: some View {
        let s = StatusText(store.phase, name: store.name)
        VStack(spacing: 22) {
            PhoneDrawing(symbol: s.symbol)
                .frame(width: 118, height: 226)
                .background {
                    if s.waiting {
                        // Driven by the clock: a repeating animation would also catch the first layout and fly in.
                        TimelineView(.animation(minimumInterval: 1 / 30)) { t in
                            let x = t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2) / 2
                            RoundedRectangle(cornerRadius: 34).stroke(Color.brand, lineWidth: 2)
                                .padding(-8).scaleEffect(1 + 0.14 * x).opacity(0.7 * (1 - x))
                        }
                    }
                }
                .padding(.bottom, 8)
            VStack(spacing: 8) {
                Text(s.title).font(.largeTitle.bold())
                Text(s.detail).font(.title3).foregroundStyle(.secondary)
            }
            .multilineTextAlignment(.center)
            if !s.steps.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    ForEach(Array(s.steps.enumerated()), id: \.offset) { i, step in
                        HStack(spacing: 12) {
                            Text("\(i + 1)").font(.callout.bold()).foregroundStyle(.white)
                                .frame(width: 24, height: 24).background(Color.brand, in: Circle())
                            Text(step).font(.body).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(18)
                .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 14))
            }
            if s.canRetry { Button(L("Try again")) { store.retry() }.buttonStyle(.borderedProminent).controlSize(.large) }
            if store.phase == .noPhone {
                Text(L("Nothing happens? Some cables only charge: try another one, or another port."))
                    .font(.callout).foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: 560)
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct PhoneDrawing: View {
    var symbol: String?
    var wallpaper: Image?

    var body: some View {
        GeometryReader { g in
            let r = g.size.width * 0.19
            ZStack {
                RoundedRectangle(cornerRadius: r).fill(Color(white: 0.12))
                RoundedRectangle(cornerRadius: r * 0.82)
                    .fill(LinearGradient(colors: [Color(red: 0.30, green: 0.68, blue: 1.00), Color(red: 0.08, green: 0.27, blue: 0.72)], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .overlay { if let wallpaper { wallpaper.resizable().scaledToFill() } }
                    .clipShape(RoundedRectangle(cornerRadius: r * 0.82))
                    .padding(g.size.width * 0.04)
                Circle().fill(Color(white: 0.08)).frame(width: g.size.width * 0.075)
                    .frame(maxHeight: .infinity, alignment: .top).padding(.top, g.size.width * 0.10)
                if let symbol {
                    Image(systemName: symbol).font(.system(size: g.size.width * 0.34, weight: .medium)).foregroundStyle(.white)
                }
            }
        }
        .shadow(color: .black.opacity(0.22), radius: 12, y: 6)
        .accessibilityHidden(true)
    }
}

/// Only there when there is a new version.
struct UpdateButton: View {
    @Environment(Updater.self) private var updater

    var body: some View {
        if updater.isInstalling {
            HStack(spacing: 8) { ProgressView().controlSize(.small); Text(L("Updating…")) }.font(.callout)
        } else if let v = updater.available?.version {
            Button { updater.ask() } label: { Label(L("Update to %@", v), systemImage: "arrow.down.circle.fill") }
                .buttonStyle(.borderless).tint(.brand).font(.callout)
        }
    }
}

/// Under the menu bar icon.
struct MenuPanel: View {
    @Environment(DeviceStore.self) private var store
    var open: (Navigation.Section?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if store.isReady { ready } else { status }
            if store.transfers.isBusy { TransferSummary() }
            UpdateButton()
            Divider()
            HStack {
                Button(L("Open window")) { open(nil) }
                Spacer()
                SettingsMenu()
                Button(L("Quit")) { NSApp.terminate(nil) }
            }
            .buttonStyle(.borderless)
        }
        .padding(16)
        .frame(width: 320)
        .tint(.brand)
    }

    private var status: some View {
        let s = StatusText(store.phase, name: store.name)
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: s.symbol).font(.title).foregroundStyle(s.canRetry ? .orange : .secondary).frame(width: 34)
            VStack(alignment: .leading, spacing: 5) {
                Text(s.title).font(.headline)
                Text(s.detail).font(.callout).foregroundStyle(.secondary)
                ForEach(Array(s.steps.enumerated()), id: \.offset) { Text("\($0 + 1). \($1)").font(.callout) }
                if s.canRetry { Button(L("Try again")) { store.retry() } }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var ready: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                PhoneDrawing().frame(width: 30, height: 58)
                VStack(alignment: .leading, spacing: 3) {
                    Text(store.name).font(.headline)
                    Label(L("Connected"), systemImage: "checkmark.circle.fill").font(.callout).foregroundStyle(Color.brand)
                }
                Spacer()
                if let b = store.battery { BatteryLabel(level: b) }
            }
            ForEach(store.storages) { StorageBar(storage: $0, photos: 0, compact: true) }
            HStack {
                Button { open(.photos) } label: { Label(L("Photos"), systemImage: "photo.on.rectangle.angled").frame(maxWidth: .infinity) }
                Button { if let s = store.storages.first { open(.files(s.id)) } } label: { Label(L("Files"), systemImage: "folder.fill").frame(maxWidth: .infinity) }
            }
            .controlSize(.large)
            Button { Task { _ = await store.openInFinder() } } label: { Label(L("Open in Finder"), systemImage: "macwindow").frame(maxWidth: .infinity) }
                .controlSize(.large)
        }
    }
}

struct BatteryLabel: View {
    var level: Int
    var body: some View {
        let step = level > 87 ? 100 : level > 62 ? 75 : level > 37 ? 50 : level > 12 ? 25 : 0
        Label("\(level)%", systemImage: "battery.\(step)percent").foregroundStyle(.secondary).monospacedDigit()
            .accessibilityLabel(L("Battery at %d%%", level))
    }
}

import MTPKit

struct StorageBar: View {
    var storage: MTPStorage
    var photos: UInt64
    var compact = false

    var body: some View {
        let used = storage.capacity - min(storage.free, storage.capacity)
        let pics = min(photos, used)
        VStack(alignment: .leading, spacing: 8) {
            if !compact {
                HStack {
                    Label(storage.name, systemImage: storage.isRemovable ? "sdcard" : "internaldrive").font(.headline)
                    Spacer()
                    Text(L("%@ free of %@", storage.free.asSize, storage.capacity.asSize)).foregroundStyle(.secondary)
                }
            }
            GeometryReader { g in
                let total = max(1, Double(storage.capacity))
                HStack(spacing: 1) {
                    if pics > 0 { Rectangle().fill(Color.orange.gradient).frame(width: g.size.width * Double(pics) / total) }
                    Rectangle().fill(Color.brand.gradient).frame(width: g.size.width * Double(used - pics) / total)
                    Rectangle().fill(.quaternary)
                }
            }
            .frame(height: compact ? 8 : 16)
            .clipShape(Capsule())
            if compact {
                Text(L("%@ free of %@", storage.free.asSize, storage.capacity.asSize)).font(.caption).foregroundStyle(.secondary)
            } else {
                HStack(spacing: 16) {
                    if pics > 0 { legend(.orange, L("Photos and videos"), pics) }
                    legend(.brand, pics > 0 ? L("Apps and everything else") : L("Used"), used - pics)
                }
            }
        }
    }

    private func legend(_ color: Color, _ text: String, _ size: UInt64) -> some View {
        HStack(spacing: 5) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text)
            Text(size.asSize).foregroundStyle(.secondary)
        }
        .font(.caption)
    }
}
