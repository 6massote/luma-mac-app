import Foundation
import IOKit
import CoreGraphics

/// VCP codes from the MCCS standard.
enum VCP: UInt8 {
    case brightness = 0x10
    case contrast = 0x12
}

// MARK: - Private Apple Silicon I2C API (resolved at runtime, so the app still runs if Apple removes it)

private typealias AVCreateFn = @convention(c) (OpaquePointer?, io_service_t) -> OpaquePointer?
private typealias AVI2CFn = @convention(c) (OpaquePointer, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn

private enum AVApi {
    static let handle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW)
    static let create: AVCreateFn? = sym("IOAVServiceCreateWithService")
    static let read: AVI2CFn? = sym("IOAVServiceReadI2C")
    static let write: AVI2CFn? = sym("IOAVServiceWriteI2C")

    static func sym<T>(_ name: String) -> T? {
        guard let h = handle, let p = dlsym(h, name) else { return nil }
        return unsafeBitCast(p, to: T.self)
    }
}

/// One external monitor reachable over DDC/CI (Apple Silicon).
final class DDCService {
    private let ref: OpaquePointer
    private let lock = NSLock()

    let vendor: UInt32?
    let product: UInt32?
    let serial: UInt32?

    private init(ref: OpaquePointer, vendor: UInt32?, product: UInt32?, serial: UInt32?) {
        self.ref = ref
        self.vendor = vendor
        self.product = product
        self.serial = serial
    }

    deinit {
        Unmanaged<AnyObject>.fromOpaque(UnsafeRawPointer(ref)).release()
    }

    /// Walks the IORegistry. Each framebuffer entry (AppleCLCD2) is followed by its
    /// DCPAVServiceProxy, so we remember the last seen display attributes and pair them.
    static func externalServices() -> [DDCService] {
        guard let create = AVApi.create else { return [] }
        var result: [DDCService] = []
        var iterator = io_iterator_t()
        guard IORegistryCreateIterator(kIOMainPortDefault, kIOServicePlane,
                                       IOOptionBits(kIORegistryIterateRecursively), &iterator) == KERN_SUCCESS
        else { return [] }
        defer { IOObjectRelease(iterator) }

        var pending: (UInt32?, UInt32?, UInt32?) = (nil, nil, nil)
        var entry = IOIteratorNext(iterator)
        while entry != 0 {
            var nameBuf = [CChar](repeating: 0, count: 128)
            IORegistryEntryGetName(entry, &nameBuf)
            let name = String(cString: nameBuf)

            if name == "AppleCLCD2" || name == "IOMobileFramebufferShim" {
                let attrs = IORegistryEntryCreateCFProperty(entry, "DisplayAttributes" as CFString,
                                                            kCFAllocatorDefault, 0)?.takeRetainedValue() as? [String: Any]
                let product = attrs?["ProductAttributes"] as? [String: Any]
                pending = ((product?["LegacyManufacturerID"] as? NSNumber)?.uint32Value,
                           (product?["ProductID"] as? NSNumber)?.uint32Value,
                           (product?["SerialNumber"] as? NSNumber)?.uint32Value)
            } else if name == "DCPAVServiceProxy" {
                let location = IORegistryEntryCreateCFProperty(entry, "Location" as CFString,
                                                               kCFAllocatorDefault, 0)?.takeRetainedValue() as? String
                if location == "External", let ref = create(nil, entry) {
                    result.append(DDCService(ref: ref, vendor: pending.0, product: pending.1, serial: pending.2))
                }
                pending = (nil, nil, nil)
            }
            IOObjectRelease(entry)
            entry = IOIteratorNext(iterator)
        }
        return result
    }

    /// Writes a VCP value. Returns true when the I2C transaction succeeded.
    @discardableResult
    func write(_ vcp: VCP, value: UInt16) -> Bool {
        guard let avWrite = AVApi.write else { return false }
        var data: [UInt8] = [0x84, 0x03, vcp.rawValue, UInt8(value >> 8), UInt8(value & 0xFF), 0]
        data[5] = 0x6E ^ 0x51 ^ data[0] ^ data[1] ^ data[2] ^ data[3] ^ data[4]

        lock.lock(); defer { lock.unlock() }
        for _ in 0..<3 {
            let r = data.withUnsafeMutableBytes { avWrite(ref, 0x37, 0x51, $0.baseAddress!, UInt32($0.count)) }
            usleep(15_000)
            if r == kIOReturnSuccess { return true }
        }
        return false
    }

    /// Reads a VCP value. Many monitors answer slowly or not at all, so this retries.
    func read(_ vcp: VCP) -> (current: UInt16, max: UInt16)? {
        guard let avWrite = AVApi.write, let avRead = AVApi.read else { return nil }
        lock.lock(); defer { lock.unlock() }
        for _ in 0..<4 {
            var request: [UInt8] = [0x82, 0x01, vcp.rawValue, 0]
            request[3] = 0x6E ^ 0x51 ^ request[0] ^ request[1] ^ request[2]
            _ = request.withUnsafeMutableBytes { avWrite(ref, 0x37, 0x51, $0.baseAddress!, UInt32($0.count)) }
            usleep(50_000)

            var reply = [UInt8](repeating: 0, count: 12)
            let r = reply.withUnsafeMutableBytes { avRead(ref, 0x37, 0x51, $0.baseAddress!, UInt32($0.count)) }
            if r == kIOReturnSuccess, let parsed = Self.parse(reply, vcp: vcp.rawValue) { return parsed }
            usleep(30_000)
        }
        return nil
    }

    /// Reply layout: [src] [len] 0x02 [result] [vcp] [type] [maxH] [maxL] [curH] [curL] [chk]
    private static func parse(_ b: [UInt8], vcp: UInt8) -> (current: UInt16, max: UInt16)? {
        guard b.count >= 8 else { return nil }
        for i in 0..<(b.count - 7) where b[i] == 0x02 && b[i + 2] == vcp {
            guard b[i + 1] == 0x00 else { return nil }
            let maxValue = UInt16(b[i + 4]) << 8 | UInt16(b[i + 5])
            let current = UInt16(b[i + 6]) << 8 | UInt16(b[i + 7])
            guard maxValue > 0 else { return nil }
            return (min(current, maxValue), maxValue)
        }
        return nil
    }
}

// MARK: - Built-in display brightness (private DisplayServices framework)

enum BuiltInDisplay {
    private typealias GetFn = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetFn = @convention(c) (UInt32, Float) -> Int32

    private static let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
    private static let getFn: GetFn? = {
        guard let h = handle, let p = dlsym(h, "DisplayServicesGetBrightness") else { return nil }
        return unsafeBitCast(p, to: GetFn.self)
    }()
    private static let setFn: SetFn? = {
        guard let h = handle, let p = dlsym(h, "DisplayServicesSetBrightness") else { return nil }
        return unsafeBitCast(p, to: SetFn.self)
    }()

    static var isAvailable: Bool { getFn != nil && setFn != nil }

    static func brightness(_ id: CGDirectDisplayID) -> Float? {
        guard let getFn else { return nil }
        var value: Float = 0
        return getFn(id, &value) == 0 ? value : nil
    }

    static func setBrightness(_ id: CGDirectDisplayID, _ value: Float) {
        _ = setFn?(id, max(0, min(1, value)))
    }
}

// MARK: - Coalescing worker: DDC is slow, so only the latest slider value is sent

final class Throttle {
    private let queue: DispatchQueue
    private let lock = NSLock()
    private var pending: (() -> Void)?
    private var running = false

    init(queue: DispatchQueue) { self.queue = queue }

    func submit(_ work: @escaping () -> Void) {
        lock.lock()
        pending = work
        let start = !running
        if start { running = true }
        lock.unlock()
        if start { queue.async { self.drain() } }
    }

    private func drain() {
        while true {
            lock.lock()
            guard let work = pending else { running = false; lock.unlock(); return }
            pending = nil
            lock.unlock()
            work()
        }
    }
}
