import Foundation
import IOKit
import IOKit.usb

/// A phone as seen on the USB bus, before talking to it.
public struct USBPhone: Identifiable, Equatable {
    public enum Mode: Equatable {
        /// It offers an MTP (or PTP) interface with this registry id.
        case transfer(interfaceID: UInt64)
        /// It is there, but only charging.
        case chargeOnly
    }
    public var id: UInt64
    public var name: String
    public var vendor: String
    public var mode: Mode
}

public enum USBRegistry {
    static func number(_ s: io_registry_entry_t, _ key: String) -> Int? {
        (IORegistryEntryCreateCFProperty(s, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? NSNumber)?.intValue
    }
    static func text(_ s: io_registry_entry_t, _ key: String) -> String? {
        IORegistryEntryCreateCFProperty(s, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String
    }
    static func id(_ s: io_registry_entry_t) -> UInt64 {
        var id: UInt64 = 0
        IORegistryEntryGetRegistryEntryID(s, &id)
        return id
    }

    /// Name of the program holding an interface, from "pid 123, name".
    public static func owner(of interface: io_service_t) -> String? {
        guard let text = text(interface, "UsbExclusiveOwner") else { return nil }
        return parseOwner(text)?.name
    }

    public static func ownerProcess(interfaceID: UInt64) -> (pid: Int32, name: String)? {
        withService(id: interfaceID) { text($0, "UsbExclusiveOwner").flatMap(parseOwner) } ?? nil
    }

    static func parseOwner(_ s: String) -> (pid: Int32, name: String)? {
        let parts = s.split(separator: ",", maxSplits: 1)
        guard parts.count == 2, let pid = Int32(parts[0].replacingOccurrences(of: "pid ", with: "")) else { return nil }
        return (pid, parts[1].trimmingCharacters(in: .whitespaces))
    }

    public static func withService<T>(id: UInt64, _ body: (io_service_t) throws -> T) rethrows -> T? {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IORegistryEntryIDMatching(id))
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }
        return try body(service)
    }

    public static func phones() -> [USBPhone] {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOUSBHostDevice"), &iterator) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(iterator) }
        var result: [USBPhone] = []
        while case let device = IOIteratorNext(iterator), device != 0 {
            defer { IOObjectRelease(device) }
            let info = DeviceSnapshot(
                vendorID: number(device, "idVendor") ?? 0,
                product: text(device, "USB Product Name") ?? "",
                vendor: text(device, "USB Vendor Name") ?? "",
                interfaces: interfaces(of: device))
            if let mode = info.mode {
                result.append(USBPhone(id: id(device), name: info.product, vendor: info.vendor, mode: mode))
            }
        }
        return result
    }

    private static func interfaces(of device: io_service_t) -> [DeviceSnapshot.Interface] {
        var children: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(device, kIOServicePlane, &children) == KERN_SUCCESS else { return [] }
        defer { IOObjectRelease(children) }
        var result: [DeviceSnapshot.Interface] = []
        while case let child = IOIteratorNext(children), child != 0 {
            defer { IOObjectRelease(child) }
            guard let cls = number(child, "bInterfaceClass") else { continue }
            result.append(.init(id: id(child), cls: cls, sub: number(child, "bInterfaceSubClass") ?? 0,
                                proto: number(child, "bInterfaceProtocol") ?? 0, name: text(child, "kUSBString") ?? ""))
        }
        return result
    }
}

/// Decides whether a USB device is an Android phone, and in what mode. Pure, so it can be tested.
struct DeviceSnapshot {
    struct Interface { var id: UInt64; var cls: Int; var sub: Int; var proto: Int; var name: String }
    var vendorID: Int
    var product: String
    var vendor: String
    var interfaces: [Interface]

    /// Brands that make Android phones. Those in `alsoMakeOtherThings` need more evidence when only charging.
    static let phoneVendors: Set<Int> = [
        0x18D1, 0x04E8, 0x2717, 0x12D1, 0x339B, 0x2A70, 0x22D9, 0x2D95, 0x22B8, 0x1004, 0x0FCE, 0x0BB4, 0x0B05,
        0x17EF, 0x19D2, 0x2E04, 0x0E8D, 0x05C6, 0x1BBB, 0x2AE5, 0x2A45, 0x1949,
    ]
    static let alsoMakeOtherThings: Set<Int> = [0x04E8, 0x12D1, 0x1004, 0x0FCE, 0x0BB4, 0x0B05, 0x17EF, 0x19D2, 0x0E8D, 0x05C6, 0x1949, 0x18D1]
    static let apple = 0x05AC

    var mode: USBPhone.Mode? {
        guard vendorID != Self.apple else { return nil }
        let isPhoneVendor = Self.phoneVendors.contains(vendorID)
        let hasADB = interfaces.contains { $0.cls == 0xFF && $0.sub == 0x42 }
        // Digital cameras offer the same interface class: leave them to Photos unless it says MTP.
        if let mtp = interfaces.first(where: { $0.name.uppercased().contains("MTP") && ($0.cls == 6 || $0.cls == 0xFF) })
            ?? interfaces.first(where: { $0.cls == 6 && $0.sub == 1 && $0.proto == 1 && (isPhoneVendor || hasADB) }) {
            return .transfer(interfaceID: mtp.id)
        }
        if hasADB { return .chargeOnly }
        let foreign: Set<Int> = [1, 3, 7, 8, 9, 14, 0xE0] // audio, HID, printer, disk, hub, video, wireless
        guard isPhoneVendor, !Self.alsoMakeOtherThings.contains(vendorID),
              !interfaces.contains(where: { foreign.contains($0.cls) }) else { return nil }
        return .chargeOnly
    }
}

/// Calls back on the main queue whenever the list of phones changes.
public final class USBWatcher {
    private let port = IONotificationPortCreate(kIOMainPortDefault)!
    private var iterators: [io_iterator_t] = []
    private var pending: DispatchWorkItem?
    private var last: [USBPhone]?
    private let onChange: ([USBPhone]) -> Void

    public init(onChange: @escaping ([USBPhone]) -> Void) {
        self.onChange = onChange
        IONotificationPortSetDispatchQueue(port, .main)
        let me = Unmanaged.passUnretained(self).toOpaque()
        for cls in ["IOUSBHostDevice", "IOUSBHostInterface"] {
            for kind in [kIOMatchedNotification, kIOTerminatedNotification] {
                var it: io_iterator_t = 0
                IOServiceAddMatchingNotification(port, kind, IOServiceMatching(cls), { ref, it in
                    USBWatcher.drain(it)
                    Unmanaged<USBWatcher>.fromOpaque(ref!).takeUnretainedValue().scheduleScan()
                }, me, &it)
                USBWatcher.drain(it) // arms the notification
                iterators.append(it)
            }
        }
        scheduleScan()
    }

    deinit {
        iterators.forEach { IOObjectRelease($0) }
        IONotificationPortDestroy(port)
    }

    private static func drain(_ it: io_iterator_t) {
        while case let s = IOIteratorNext(it), s != 0 { IOObjectRelease(s) }
    }

    /// Interfaces appear a moment after their device, and changing mode reconnects it: wait for things to settle.
    private func scheduleScan() {
        pending?.cancel()
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            let now = USBRegistry.phones()
            if now != self.last { self.last = now; self.onChange(now) }
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4, execute: work)
    }
}
