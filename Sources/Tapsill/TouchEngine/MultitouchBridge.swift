import Foundation
import TrackpadCore

/// Loads a symbol from a private framework. Returns nil if a macOS update removes it, so features degrade instead of crashing.
func privateSymbol<T>(_ framework: String, _ name: String, as type: T.Type) -> T? {
    guard let handle = dlopen("/System/Library/PrivateFrameworks/\(framework).framework/\(framework)", RTLD_LAZY),
          let symbol = dlsym(handle, name) else { return nil }
    return unsafeBitCast(symbol, to: type)
}

typealias MTDevice = UnsafeMutableRawPointer
typealias MTFrameCallback = @convention(c) (MTDevice?, UnsafeRawPointer?, Int32, Double, Int32) -> Int32

/// The few MultitouchSupport calls this app needs.
struct MultitouchBridge {
    let createList: @convention(c) () -> Unmanaged<CFArray>?
    let register: @convention(c) (MTDevice, MTFrameCallback) -> Void
    let unregister: @convention(c) (MTDevice, MTFrameCallback) -> Void
    let start: @convention(c) (MTDevice, Int32) -> Int32
    let stop: @convention(c) (MTDevice) -> Int32
    let dimensions: @convention(c) (MTDevice, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32

    init?() {
        let lib = "MultitouchSupport"
        guard let createList = privateSymbol(lib, "MTDeviceCreateList", as: (@convention(c) () -> Unmanaged<CFArray>?).self),
              let register = privateSymbol(lib, "MTRegisterContactFrameCallback", as: (@convention(c) (MTDevice, MTFrameCallback) -> Void).self),
              let unregister = privateSymbol(lib, "MTUnregisterContactFrameCallback", as: (@convention(c) (MTDevice, MTFrameCallback) -> Void).self),
              let start = privateSymbol(lib, "MTDeviceStart", as: (@convention(c) (MTDevice, Int32) -> Int32).self),
              let stop = privateSymbol(lib, "MTDeviceStop", as: (@convention(c) (MTDevice) -> Int32).self),
              let dimensions = privateSymbol(lib, "MTDeviceGetSensorSurfaceDimensions", as: (@convention(c) (MTDevice, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32).self)
        else { return nil }
        self.createList = createList
        self.register = register
        self.unregister = unregister
        self.start = start
        self.stop = stop
        self.dimensions = dimensions
    }

    /// Size in millimetres, or nil for a Magic Mouse (portrait) or Touch Bar (a thin strip).
    func trackpadSurface(_ device: MTDevice) -> Surface? {
        var width: Int32 = 0, height: Int32 = 0
        guard dimensions(device, &width, &height) == 0, width > height, height > 3000 else { return nil }
        return Surface(width: Double(width) / 100, height: Double(height) / 100)
    }

    /// Reads fingers in contact. Layout of the 96-byte MTTouch record: id @16, state @20, position @32, major axis @60.
    static func touches(_ data: UnsafeRawPointer?, count: Int32, surface: Surface) -> [Touch] {
        guard let data else { return [] }
        return (0..<Int(count)).compactMap { index in
            let record = data + index * 96
            let state = record.load(fromByteOffset: 20, as: Int32.self)
            guard state == 3 || state == 4 else { return nil }   // landing, touching (5 is already lifting)
            return Touch(id: record.load(fromByteOffset: 16, as: Int32.self),
                         x: Double(record.load(fromByteOffset: 32, as: Float.self)) * surface.width,
                         y: Double(record.load(fromByteOffset: 36, as: Float.self)) * surface.height,
                         majorAxis: Double(record.load(fromByteOffset: 60, as: Float.self)))
        }
    }
}
