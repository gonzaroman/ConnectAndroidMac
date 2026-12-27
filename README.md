<p align="center"><img src="docs/icon.png" width="128" alt="CableToMac icon"></p>
<h1 align="center">CableToMac: connect Android to Mac</h1>
<p align="center">Plug your Android phone into your Mac with a USB cable and there it is:<br>transfer photos, manage files, and use it as a disk in Finder.<br><b>Free, open source, and nothing to install on the phone.</b></p>
<p align="center"><a href="https://github.com/gonzaroman/ConnectAndroidMac/releases/latest"><b>Download for Mac</b></a> · <a href="https://gonzaroman.github.io/ConnectAndroidMac/">Website</a> · macOS 14 or later · Apple silicon &amp; Intel · <a href="README.es.md">Español</a></p>

![Android phone connected to a Mac: battery, storage and latest photos](docs/screenshots/connect-android-to-mac.png)

When you connect an iPhone, your Mac shows it. When you connect an Android phone, nothing happens. CableToMac fixes that: a native Mac app that shows your phone as soon as you plug it in.

## Install

**With one line.** Open Terminal, paste this and press Return:

```bash
curl -fsSL https://raw.githubusercontent.com/gonzaroman/ConnectAndroidMac/main/install.sh | bash
```

It downloads the latest version from this page, checks that it arrived intact and copies it to Applications. No password needed. You can read [install.sh](install.sh) first.

**Or by hand.** Download [CableToMac.dmg](https://github.com/gonzaroman/ConnectAndroidMac/releases/latest/download/CableToMac.dmg), open it and drag the app to Applications. The first time, macOS will block it, because the app is not registered in Apple's paid program. To open it: try once, go to **System Settings → Privacy & Security** and click **Open Anyway**. You only do this once.

## How to connect an Android phone to a Mac

1. Open CableToMac and plug the phone in with a USB cable.
2. If it is only charging, the app tells you what to tap: swipe down, tap the USB notification and choose **File transfer**.
3. That's it.

## What you can do

- **Transfer photos from Android to Mac.** “Import new” copies only what you haven't saved yet, sorted by month.
- **Browse the whole gallery**, by month or album. Videos play without copying them first.
- **Manage files.** Create folders, rename, delete, and copy both ways by dragging. Files over 4 GB work too.
- **Open the phone in Finder**, under Locations, and use it from any app.
- **See it in the menu bar**: whether it is connected, and its battery.

| Transfer photos | Manage files | Only charging? It tells you |
| --- | --- | --- |
| ![Android photos on a Mac, sorted by month](docs/screenshots/transfer-photos-from-android-to-mac.png) | ![Android file manager on a Mac](docs/screenshots/android-file-manager-for-mac.png) | ![Steps to turn on File transfer when Android is only charging](docs/screenshots/android-only-charging-on-mac.png) |

## Questions

### Why doesn't my Android phone show up on my Mac?

Finder doesn't support MTP, the protocol Android uses to share files over USB, so it shows nothing. If the phone doesn't show up in CableToMac either:

- Some cables only charge. Try another one.
- Unlock the phone and check that it is set to “File transfer”.
- Quit similar apps: only one can use the phone at a time.

### Does it work with Samsung, Pixel, Xiaomi…?

It should work with any Android phone that offers “File transfer”. So far it is tested with a Xiaomi 14T and a Xiaomi Mi 10 Lite 5G. [Tell me](https://github.com/gonzaroman/ConnectAndroidMac/issues) how it goes with yours.

### Do I need USB debugging, or an app on the phone?

No. Just the cable.

### How fast is it?

About 39 MB/s from phone to Mac and 24 MB/s from Mac to phone, copying a 4.4 GB file with a Xiaomi Mi 10 Lite 5G. It depends on the phone and the cable.

### Can I get back something I deleted?

No. Android has no trash over USB, so deleting is permanent. The app always asks first.

## Guides

- [Android not showing up on Mac](https://gonzaroman.github.io/ConnectAndroidMac/android-not-showing-up-on-mac.html)
- [How to transfer photos from Android to Mac](https://gonzaroman.github.io/ConnectAndroidMac/transfer-photos-from-android-to-mac.html)
- [Android only charging when connected to Mac](https://gonzaroman.github.io/ConnectAndroidMac/android-only-charging-when-connected-to-mac.html)

## Privacy

Everything goes through the cable. No accounts, ads or statistics. It only goes online to ask GitHub whether there is a new version, which you can install with one click, and you can turn that off.

## Build from source

With Xcode installed: `scripts/build-app.sh --install`. Tests: `swift test`. No dependencies.

It speaks MTP, the protocol Android uses for file transfer, directly over Apple's `IOUSBHost`. In Finder, the phone is a WebDAV server that only your Mac can reach.

## License

[MIT](LICENSE)

CableToMac is an independent project, not affiliated with Google or Apple. Android is a trademark of Google LLC. Mac is a trademark of Apple Inc.
