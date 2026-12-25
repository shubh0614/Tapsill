import CoreGraphics
import Foundation

/// Holds the pointer still and withholds clicks and scrolling during a gesture.
/// The event tap is off at all other times, so it adds no latency to normal use.
final class PointerSuppressor {
    private let lock = NSLock()
    private var tap: CFMachPort?
    private var holding = false
    private var tailUntil = 0.0
    private var swallowedButtons: Set<Int64> = []
    private var anchor = CGPoint.zero

    private static let gestureEvent: UInt32 = 29   // NSEvent.EventType.gesture: rotate, magnify, swipe

    func hold() {
        guard ensureTap() else { return }
        lock.withLock {
            holding = true
            anchor = CGEvent(source: nil)?.location ?? .zero
            swallowedButtons = []
        }
        CGAssociateMouseAndMouseCursorPosition(0)
        if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
    }

    /// Tap-to-click and scroll momentum arrive after the fingers lift, so a finished gesture keeps swallowing those briefly.
    func release(afterGesture: Bool) {
        let wasHolding = lock.withLock {
            defer { holding = false; tailUntil = afterGesture ? Self.now + 0.35 : 0 }
            return holding
        }
        guard wasHolding else { return }
        CGAssociateMouseAndMouseCursorPosition(1)
        DispatchQueue.main.asyncAfter(deadline: .now() + (afterGesture ? 0.4 : 0)) { [self] in
            lock.withLock {
                if !holding, Self.now >= tailUntil, let tap { CGEvent.tapEnable(tap: tap, enable: false) }
            }
        }
    }

    private static var now: Double { ProcessInfo.processInfo.systemUptime }

    /// Fails until Accessibility is granted; retried at each gesture so no relaunch is needed.
    private func ensureTap() -> Bool {
        if tap != nil { return true }
        let types: [UInt32] = [CGEventType.mouseMoved, .leftMouseDragged, .scrollWheel, .leftMouseDown, .leftMouseUp,
                               .rightMouseDown, .rightMouseUp].map(\.rawValue) + [Self.gestureEvent]
        let mask = types.reduce(CGEventMask(0)) { $0 | 1 << CGEventMask($1) }
        let callback: CGEventTapCallBack = { _, type, event, info in
            Unmanaged<PointerSuppressor>.fromOpaque(info!).takeUnretainedValue().filter(type, event)
        }
        guard let tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                          eventsOfInterest: mask, callback: callback,
                                          userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return false }
        self.tap = tap
        let source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        let thread = Thread {
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CFRunLoopRun()
        }
        thread.qualityOfService = .userInteractive
        thread.name = "Pointer hold"
        thread.start()
        return true
    }

    private func filter(_ type: CGEventType, _ event: CGEvent) -> Unmanaged<CGEvent>? {
        lock.lock()
        defer { lock.unlock() }
        let pass = Unmanaged.passUnretained(event)
        let tail = Self.now < tailUntil
        let button = event.getIntegerValueField(.mouseEventButtonNumber)

        switch type {
        case .tapDisabledByTimeout, .tapDisabledByUserInput:
            if holding, let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return pass
        case .mouseMoved, .leftMouseDragged:
            guard holding else { return pass }
            if hypot(event.location.x - anchor.x, event.location.y - anchor.y) > 0.5 { CGWarpMouseCursorPosition(anchor) }
            return nil
        case .leftMouseDown, .rightMouseDown:
            guard holding || tail else { return pass }
            swallowedButtons.insert(button)
            return nil
        case .leftMouseUp, .rightMouseUp:
            // Only swallow a release whose press was swallowed, or the button would appear stuck.
            return swallowedButtons.remove(button) != nil ? nil : pass
        default:
            return holding || tail ? nil : pass
        }
    }
}
