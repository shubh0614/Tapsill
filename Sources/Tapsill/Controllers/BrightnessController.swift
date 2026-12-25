import AppKit
import IOKit

/// Brightness of the display under the pointer, falling back to the built-in one.
enum BrightnessController {
    private typealias Get = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias Set = @convention(c) (CGDirectDisplayID, Float) -> Int32
    private typealias CanChange = @convention(c) (CGDirectDisplayID) -> Bool
    private static let get = privateSymbol("DisplayServices", "DisplayServicesGetBrightness", as: Get.self)
    private static let set = privateSymbol("DisplayServices", "DisplayServicesSetBrightness", as: Set.self)
    private static let canChange = privateSymbol("DisplayServices", "DisplayServicesCanChangeBrightness", as: CanChange.self)

    enum Target: Equatable { case native(CGDirectDisplayID), ddc }

    static func target(allowDDC: Bool) -> Target? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), count: UInt32 = 0
        CGGetActiveDisplayList(16, &ids, &count)
        let active = ids.prefix(Int(count))
        let pointer = CGEvent(source: nil)?.location ?? .zero
        let under = active.first { CGDisplayBounds($0).contains(pointer) }
        if let under, canChange?(under) == true { return .native(under) }
        if allowDDC, under != nil, DDC.shared.isConnected { return .ddc }
        return active.first { canChange?($0) == true }.map { .native($0) }
    }

    static func brightness(_ target: Target) -> Float? {
        switch target {
        case .native(let id):
            var value: Float = 0
            return get?(id, &value) == 0 ? value : nil
        case .ddc: return DDC.shared.brightness()
        }
    }

    @discardableResult
    static func setBrightness(_ value: Float, _ target: Target) -> Bool {
        switch target {
        case .native(let id): return set?(id, value) == 0
        case .ddc: DDC.shared.setBrightness(value); return true
        }
    }
}

/// Monitor brightness over DDC/CI on Apple silicon (VCP code 0x10).
// shortcut: drives the first external monitor found, match by EDID when two or more must be told apart.
final class DDC {
    static let shared = DDC()

    private typealias Create = @convention(c) (CFAllocator?, io_service_t) -> Unmanaged<CFTypeRef>?
    private typealias Transfer = @convention(c) (CFTypeRef, UInt32, UInt32, UnsafeMutableRawPointer, UInt32) -> IOReturn
    private static func symbol<T>(_ name: String, as type: T.Type) -> T? {
        dlsym(UnsafeMutableRawPointer(bitPattern: -2), name).map { unsafeBitCast($0, to: type) }   // RTLD_DEFAULT
    }
    private let create = DDC.symbol("IOAVServiceCreateWithService", as: Create.self)
    private let write = DDC.symbol("IOAVServiceWriteI2C", as: Transfer.self)
    private let read = DDC.symbol("IOAVServiceReadI2C", as: Transfer.self)

    private let queue = DispatchQueue(label: "ddc", qos: .userInitiated)
    private let lock = NSLock()
    private var pending: Float?
    private var last: Float?
    private var maximum: Float = 100

    private func service() -> CFTypeRef? {
        guard let create else { return nil }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iterator) }
        while case let entry = IOIteratorNext(iterator), entry != 0 {
            defer { IOObjectRelease(entry) }
            let location = IORegistryEntryCreateCFProperty(entry, "Location" as CFString, nil, 0)?.takeRetainedValue() as? String
            if location == "External", let service = create(nil, entry)?.takeRetainedValue() { return service }
        }
        return nil
    }

    var isConnected: Bool { service() != nil }

    func brightness() -> Float? {
        if let known = lock.withLock({ pending ?? last }) { return known }
        return queue.sync {
            guard let service = service(), let write, let read else { return nil }
            var request: [UInt8] = [0x82, 0x01, 0x10, 0x6E ^ 0x82 ^ 0x01 ^ 0x10]
            guard write(service, 0x37, 0x51, &request, 4) == 0 else { return nil }
            usleep(50_000)
            var reply = [UInt8](repeating: 0, count: 12)
            guard read(service, 0x37, 0x51, &reply, 12) == 0, reply[2] == 0x02, reply[4] == 0x10 else { return nil }
            let top = Float(UInt16(reply[6]) << 8 | UInt16(reply[7])), now = Float(UInt16(reply[8]) << 8 | UInt16(reply[9]))
            guard top > 0 else { return nil }
            lock.withLock { maximum = top; last = now / top }
            return now / top
        }
    }

    /// Monitors accept only a few writes a second, so intermediate values are dropped.
    func setBrightness(_ value: Float) {
        let idle = lock.withLock { defer { pending = value }; return pending == nil }
        guard idle else { return }
        queue.async { [self] in
            guard let service = service(), let write else { return lock.withLock { pending = nil } }
            while let next = lock.withLock({ pending }) {
                let level = UInt16(next * lock.withLock { maximum })
                var data: [UInt8] = [0x84, 0x03, 0x10, UInt8(level >> 8), UInt8(level & 0xFF)]
                data.append(data.reduce(0x6E ^ 0x51, ^))
                _ = write(service, 0x37, 0x51, &data, 6)
                usleep(50_000)
                lock.withLock { last = next; if pending == next { pending = nil } }
            }
        }
    }

    /// Forget the cached level so the next gesture re-reads it (the monitor's own buttons may have changed it).
    func invalidate() { lock.withLock { last = nil } }
}
