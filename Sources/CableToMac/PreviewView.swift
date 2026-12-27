import AVKit
import SwiftUI

/// A photo or video filling the window. Videos play straight from the phone.
struct PreviewView: View {
    @Environment(DeviceStore.self) private var store
    @Environment(Navigation.self) private var navigation
    @State private var image: NSImage?
    @State private var player: AVPlayer?
    @State private var video: PhoneVideo?
    @State private var failure: String?
    @State private var loading = true
    @State private var deleting = false
    @State private var problem: String?
    @State private var keys: Any?

    private var item: PhoneItem? {
        guard let p = navigation.preview, p.items.indices.contains(p.index) else { return nil }
        return p.items[p.index]
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.94).ignoresSafeArea()
            Group {
                if let player { PlayerView(player: player) }
                else if let image { Image(nsImage: image).resizable().scaledToFit() }
            }
            .padding(.top, 62).padding(.bottom, 24).padding(.horizontal, 70)
            if loading { ProgressView().controlSize(.large).colorScheme(.dark) }
            if let failure { ContentUnavailableView(L("Can't be shown here"), systemImage: "eye.slash", description: Text(failure)).colorScheme(.dark) }
            HStack {
                arrow("chevron.left", -1, L("Previous"))
                Spacer()
                arrow("chevron.right", 1, L("Next"))
            }
            .padding(16)
            VStack { bar; Spacer() }
        }
        .task(id: item?.id) { await load() }
        .onAppear(perform: watchKeys)
        .onDisappear { player?.pause(); if let keys { NSEvent.removeMonitor(keys) } }
        .confirmDelete(items: item.map { [$0] } ?? [], isPresented: $deleting, problem: $problem) {
            guard var p = navigation.preview else { return }
            p.items.remove(at: p.index)
            p.index = min(p.index, p.items.count - 1)
            navigation.preview = p.items.isEmpty ? nil : p
        }
    }

    private var bar: some View {
        HStack(spacing: 14) {
            Button { navigation.preview = nil } label: { Image(systemName: "xmark") }.accessibilityLabel(L("Close"))
            VStack(alignment: .leading, spacing: 1) {
                Text(item?.name ?? "").font(.headline).lineLimit(1)
                if let item { Text([item.date?.formatted(date: .long, time: .shortened), item.object.size.asSize].compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer()
            Button { deleting = true } label: { Label(L("Delete"), systemImage: "trash") }
            Button { if let item { store.transfers.importPhotos([item]) } } label: { Label(L("Save to Mac"), systemImage: "square.and.arrow.down") }
                .buttonStyle(.borderedProminent)
        }
        .labelStyle(.titleAndIcon)
        .controlSize(.large)
        .padding(.leading, 84).padding(.trailing, 18).padding(.top, 14) // leaves room for the window buttons
        .colorScheme(.dark)
    }

    private func arrow(_ symbol: String, _ step: Int, _ label: String) -> some View {
        let target = (navigation.preview?.index ?? 0) + step
        return Button { move(step) } label: {
            Image(systemName: symbol).font(.title2.bold()).foregroundStyle(.white).frame(width: 40, height: 40)
                .background(.white.opacity(0.14), in: Circle()).contentShape(Circle())
        }
        .buttonStyle(.plain).accessibilityLabel(label)
        .opacity(navigation.preview?.items.indices.contains(target) == true ? 1 : 0)
    }

    private func move(_ step: Int) {
        guard var p = navigation.preview, p.items.indices.contains(p.index + step) else { return }
        p.index += step
        navigation.preview = p
    }

    private func watchKeys() {
        keys = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard navigation.preview != nil, !deleting, event.window?.attachedSheet == nil, NSApp.modalWindow == nil else { return event }
            switch event.keyCode {
            case 123: move(-1)
            case 124: move(1)
            case 53: navigation.preview = nil
            case 49 where player == nil: navigation.preview = nil // space closes, like Quick Look; on a video it pauses
            case 49: if let player { player.rate == 0 ? player.play() : player.pause() }
            default: return event
            }
            return nil
        }
    }

    private func load() async {
        player?.pause()
        player = nil; video = nil; failure = nil; loading = true
        guard let item, let session = store.session else { return }
        image = store.thumbnails.cached(item) // something to look at meanwhile
        if item.kind == .video {
            if let v = PhoneVideo(item: item, session: session), (try? await v.asset.load(.isPlayable)) == true {
                if Task.isCancelled { return }
                video = v
                let p = AVPlayer(playerItem: AVPlayerItem(asset: v.asset))
                player = p
                p.play()
            } else if !Task.isCancelled {
                image = nil
                failure = L("Save it to the Mac to open it with another app.")
            }
        } else {
            do {
                let data = try await ThumbnailLoader.whole(item, session)
                let big = await Task.detached { ThumbnailLoader.shrink(data, to: 4000) }.value
                if Task.isCancelled { return }
                if let big { image = NSImage(cgImage: big, size: .zero) } else { failure = L("Save it to the Mac to open it with another app.") }
            } catch {
                if Task.isCancelled { return }
                failure = describe(error)
                store.report(error)
            }
        }
        if !Task.isCancelled { loading = false }
    }
}

private struct PlayerView: NSViewRepresentable {
    var player: AVPlayer
    func makeNSView(context: Context) -> AVPlayerView {
        let v = AVPlayerView()
        v.controlsStyle = .floating
        v.player = player
        return v
    }
    func updateNSView(_ v: AVPlayerView, context: Context) { if v.player !== player { v.player = player } }
}
