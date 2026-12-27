import Foundation
import IOKit
import IOKit.usb
import IOUSBHost

/// The three pipes of an MTP interface. The session is written against this so that tests can fake a phone.
public protocol MTPTransport: AnyObject {
    var maxPacketSize: Int { get }
    /// One bulk transfer. No zero-length packet is added.
    func write(_ data: Data, timeout: TimeInterval) throws
    /// One bulk transfer, ended by a short packet or by reaching `length`.
    func read(length: Int, timeout: TimeInterval) throws -> Data
    func startEvents(_ handler: @escaping (Data) -> Void)
    func close()
}

public final class USBTransport: MTPTransport {
    private let interface: IOUSBHostInterface
    private let bulkIn: IOUSBHostPipe
    private let bulkOut: IOUSBHostPipe
    private let interrupt: IOUSBHostPipe?
    private var closed = false
    private var eventHandler: ((Data) -> Void)?
    public let maxPacketSize: Int
    /// Biggest single transfer.
    public static let transferSize = 1 << 20

    /// `service` is the IOUSBHostInterface with the MTP pipes. Fails with `.busy` if another program has it.
    public init(service: io_service_t) throws {
        do {
            interface = try IOUSBHostInterface(__ioService: service, options: [], queue: nil, interestHandler: nil)
        } catch {
            throw USBTransport.translate(error, owner: USBRegistry.owner(of: service))
        }
        do {
            var input: (Int, Int)?, output: (Int, Int)?, event: Int?
            let config = interface.configurationDescriptor, desc = interface.interfaceDescriptor
            var current: UnsafePointer<IOUSBDescriptorHeader>?
            while let ep = IOUSBGetNextEndpointDescriptor(config, desc, current) {
                let address = Int(ep.pointee.bEndpointAddress)
                let size = Int(ep.pointee.wMaxPacketSize & 0x7FF)
                switch (ep.pointee.bmAttributes & 3, address & 0x80 != 0) {
                case (2, true): input = (address, size)
                case (2, false): output = (address, size)
                case (3, true): event = address
                default: break
                }
                current = UnsafeRawPointer(ep).assumingMemoryBound(to: IOUSBDescriptorHeader.self)
            }
            guard let input, let output else { throw MTPError.usb("no bulk endpoints") }
            bulkIn = try interface.copyPipe(withAddress: input.0)
            bulkOut = try interface.copyPipe(withAddress: output.0)
            if let event { interrupt = try interface.copyPipe(withAddress: event) } else { interrupt = nil }
            maxPacketSize = max(input.1, output.1, 64)
        } catch {
            interface.destroy()
            throw USBTransport.translate(error, owner: nil)
        }
    }

    deinit { close() }

    public func write(_ data: Data, timeout: TimeInterval) throws {
        guard !closed else { throw MTPError.disconnected }
        var offset = 0
        repeat {
            let n = min(data.count - offset, USBTransport.transferSize)
            let start = data.startIndex + offset
            let chunk = n == 0 ? nil : NSMutableData(data: data[start..<start + n])
            var sent = 0
            do {
                try bulkOut.__sendIORequest(with: chunk, bytesTransferred: &sent, completionTimeout: timeout)
            } catch { throw USBTransport.translate(error, owner: nil) }
            guard sent == n else { throw MTPError.usb("short write") }
            offset += n
        } while offset < data.count
    }

    public func read(length: Int, timeout: TimeInterval) throws -> Data {
        guard !closed else { throw MTPError.disconnected }
        // A transfer has to ask for whole packets.
        let packets = (max(length, 1) + maxPacketSize - 1) / maxPacketSize
        let n = min(packets * maxPacketSize, USBTransport.transferSize / maxPacketSize * maxPacketSize)
        guard let buffer = NSMutableData(length: n) else { throw MTPError.usb("no memory") }
        var got = 0
        do {
            try bulkIn.__sendIORequest(with: buffer, bytesTransferred: &got, completionTimeout: timeout)
        } catch { throw USBTransport.translate(error, owner: nil) }
        return Data(bytes: buffer.bytes, count: got)
    }

    public func startEvents(_ handler: @escaping (Data) -> Void) {
        eventHandler = handler
        listen()
    }

    private func listen() {
        guard let interrupt, !closed, let data = NSMutableData(length: 64) else { return }
        try? interrupt.enqueueIORequest(with: data, completionTimeout: 0) { [weak self] status, count in
            guard let self, status == kIOReturnSuccess else { return }
            self.eventHandler?(Data(bytes: data.bytes, count: count))
            self.listen()
        }
    }

    public func close() {
        guard !closed else { return }
        closed = true
        eventHandler = nil
        interface.destroy()
    }

    static func translate(_ error: Error, owner: String?) -> MTPError {
        if let error = error as? MTPError { return error }
        let code = IOReturn(truncatingIfNeeded: (error as NSError).code)
        switch code {
        case kIOReturnExclusiveAccess, kIOReturnBusy: return .busy(owner: owner)
        case kIOReturnNoDevice, kIOReturnNotAttached, kIOReturnNotResponding, kIOReturnOffline, kIOReturnAborted:
            return .disconnected
        case kIOReturnTimeout, IOReturn(bitPattern: 0xE000_4051): return .timeout // kIOUSBTransactionTimeout
        default:
            if let owner { return .busy(owner: owner) }
            return .usb(String(format: "0x%08x", UInt32(bitPattern: code)))
        }
    }
}
