import AppKit
import IOKit
import TrackpadCore

/// Feeds trackpad frames to one state machine per device and reports gestures on the main queue.
// @unchecked: device state is guarded by `lock`, everything else is used on the main queue.
final class TouchEngine: @unchecked Sendable {
    static let shared = TouchEngine()

    struct Settings {
        var config = Config()
        var active = false          // enabled, not paused, front app not excluded
        var reportTouches = false   // the settings map is on screen
    }

    var onEvent: (GestureEvent) -> Void = { _ in }
    var onTouches: ([Touch], Surface) -> Void = { _, _ in }

    private let bridge = MultitouchBridge()
    private let suppressor = PointerSuppressor()
    private let lock = NSLock()
    private var settings = Settings()
    private var devices: [MTDevice: (surface: Surface, machine: GestureStateMachine)] = [:]
    private var deviceList: CFArray?
    private var started = false
    private var capturing: MTDevice?
    private var lastFrame = Date.distantPast
    private var hotplugPort: IONotificationPortRef?
    private var restartWork: DispatchWorkItem?

    private init() {}

    var isAvailable: Bool { bridge != nil }
    var surface: Surface? { lock.withLock { devices.values.first?.surface } }

    /// The trackpad feed is closed whenever nothing needs it, so a paused app does no work at all.
    @MainActor
    func update(_ change: (inout Settings) -> Void) {
        let needed = lock.withLock {
            change(&settings)
            return settings.active || settings.reportTouches
        }
        guard started, needed != (deviceList != nil) else { return }
        needed ? openDevices() : closeDevices()
    }

    @MainActor
    func start() {
        started = true
        update { _ in }
        watchHotplug()
        let center = NSWorkspace.shared.notificationCenter
        center.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { _ in self.closeDevices() }
        center.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in self.scheduleRestart() }
    }

    func stop() {
        started = false
        closeDevices()
    }

    // MARK: Devices

    private func openDevices() {
        guard let bridge, let list = bridge.createList()?.takeRetainedValue() else { return }
        deviceList = list
        for index in 0..<CFArrayGetCount(list) {
            guard let pointer = CFArrayGetValueAtIndex(list, index) else { continue }
            let device = MTDevice(mutating: pointer)
            guard let surface = bridge.trackpadSurface(device) else { continue }
            lock.withLock { devices[device] = (surface, GestureStateMachine(surface: surface)) }
            bridge.register(device, touchFrameCallback)
            _ = bridge.start(device, 0)
        }
    }

    private func closeDevices() {
        guard let bridge else { return }
        for device in lock.withLock({ Array(devices.keys) }) {
            bridge.unregister(device, touchFrameCallback)
            _ = bridge.stop(device)
        }
        lock.withLock {
            deliver(devices.values.flatMap { $0.machine.cancel() })
            devices = [:]
            capturing = nil
        }
        suppressor.release(afterGesture: false)
        // A callback may still be in flight, so keep the devices alive a little longer.
        let old = deviceList
        deviceList = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { withExtendedLifetime(old) {} }
    }

    private func scheduleRestart() {
        restartWork?.cancel()
        let work = DispatchWorkItem { [self] in
            closeDevices()
            MainActor.assumeIsolated { update { _ in } }
        }
        restartWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1, execute: work)
    }

    private func watchHotplug() {
        guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        hotplugPort = port
        IONotificationPortSetDispatchQueue(port, .main)
        for kind in [kIOFirstMatchNotification, kIOTerminatedNotification] {
            var iterator: io_iterator_t = 0
            let callback: IOServiceMatchingCallback = { _, iterator in
                TouchEngine.drain(iterator)
                TouchEngine.shared.scheduleRestart()
            }
            guard IOServiceAddMatchingNotification(port, kind, IOServiceMatching("AppleMultitouchDevice"), callback, nil, &iterator) == KERN_SUCCESS else { continue }
            Self.drain(iterator)   // arms the notification
        }
    }

    private static func drain(_ iterator: io_iterator_t) {
        while case let service = IOIteratorNext(iterator), service != 0 { IOObjectRelease(service) }
    }

    /// Call with the lock held, so that events reach the main queue in the order they happened.
    private func deliver(_ events: [GestureEvent]) {
        if !events.isEmpty { DispatchQueue.main.async { events.forEach(self.onEvent) } }
    }

    // MARK: Frames (called on a MultitouchSupport thread)

    fileprivate func frame(_ device: MTDevice, _ data: UnsafeRawPointer?, _ count: Int32, _ time: Double) {
        lock.lock()
        guard let (surface, machine) = devices[device] else { return lock.unlock() }
        let settings = settings
        let touches = MultitouchBridge.touches(data, count: count, surface: surface)
        lastFrame = Date()

        var events: [GestureEvent] = []
        if settings.active {
            events = machine.process(touches, time: time, config: settings.config,
                                     gate: { Self.isHeld(settings.config.activationModifier) },
                                     typing: { Self.isTyping(settings.config.typingCooldownMs) })
        } else {
            events = machine.cancel()
        }
        deliver(events)

        let wasCapturing = capturing == device
        if machine.isCapturing, capturing == nil, settings.config.suppressCursorWhileActive {
            capturing = device
            suppressor.hold()
            watchForLostFrames()
        } else if wasCapturing, !machine.isCapturing {
            capturing = nil
            suppressor.release(afterGesture: touches.isEmpty)
        }
        lock.unlock()

        if settings.reportTouches { DispatchQueue.main.async { self.onTouches(touches, surface) } }
    }

    /// If frames stop mid-gesture (device lost), give the pointer back. Off the main queue, so it works even if that is busy.
    private func watchForLostFrames() {
        DispatchQueue.global().asyncAfter(deadline: .now() + 1) { [self] in
            lock.lock()
            guard let device = capturing else { return lock.unlock() }
            let lost = lastFrame.timeIntervalSinceNow < -1
            if lost {
                deliver(devices[device]?.machine.cancel() ?? [])
                capturing = nil
                suppressor.release(afterGesture: false)
            }
            lock.unlock()
            if !lost { watchForLostFrames() }
        }
    }

    #if DEBUG
    /// Mean microseconds per frame for ordinary one-finger pointing with no key held.
    func measureFrameCost(frames: Int) -> Double {
        guard let device = devices.keys.first else { return .nan }
        let finger = UnsafeMutableRawPointer.allocate(byteCount: 96, alignment: 8)
        defer { finger.deallocate() }
        finger.initializeMemory(as: UInt8.self, repeating: 0, count: 96)
        finger.storeBytes(of: 4, toByteOffset: 20, as: Int32.self)
        finger.storeBytes(of: 0.5, toByteOffset: 32, as: Float.self)
        finger.storeBytes(of: 0.5, toByteOffset: 36, as: Float.self)
        let start = clock()
        for i in 0..<frames { frame(device, finger, i % 100 == 99 ? 0 : 1, Double(i) / 100) }   // lifts once a second
        return Double(clock() - start) / Double(CLOCKS_PER_SEC) * 1e6 / Double(frames)
    }
    #endif

    // MARK: Keyboard state, polled so that no keystroke is ever observed

    private static func isHeld(_ modifier: ActivationModifier) -> Bool {
        let relevant: CGEventFlags = [.maskSecondaryFn, .maskControl, .maskAlternate, .maskCommand, .maskShift]
        let flags = CGEventSource.flagsState(.combinedSessionState).intersection(relevant)
        // Exact matches only, so shortcuts such as ⌃⇧ never open the gate.
        switch modifier {
        case .fn: return flags == .maskSecondaryFn
        case .control: return flags == .maskControl
        case .option: return flags == .maskAlternate
        case .controlOption: return flags == [.maskControl, .maskAlternate]
        case .rightCommand: return flags == .maskCommand && CGEventSource.keyState(.combinedSessionState, key: 54)
        case .alwaysOn: return true
        }
    }

    private static func isTyping(_ cooldownMs: Double) -> Bool {
        CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown) * 1000 < cooldownMs
    }
}

private let touchFrameCallback: MTFrameCallback = { device, data, count, time, _ in
    if let device { TouchEngine.shared.frame(device, data, count, time) }
    return 0
}
