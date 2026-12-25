import Foundation

/// One finger on the surface, in millimetres from the bottom-left corner.
public struct Touch: Equatable, Sendable {
    public var id: Int32
    public var x, y, majorAxis: Double
    public init(id: Int32, x: Double, y: Double, majorAxis: Double = 8) {
        self.id = id; self.x = x; self.y = y; self.majorAxis = majorAxis
    }
}

public struct Surface: Equatable, Sendable {
    public var width, height: Double
    public init(width: Double, height: Double) { self.width = width; self.height = height }
    public func length(of edge: Edge) -> Double { edge.isVertical ? height : width }
}

public enum WindowGesture: Equatable, Sendable { case left, right, up, down, pinchIn }

public enum GestureEvent: Equatable, Sendable {
    case slideBegan(Edge)
    case slideMoved(Edge, Double)          // signed fraction of the full 0–100% range
    case corner(Corner)
    case talkBegan, talkEnded              // finger resting on the microphone corner
    case middleClick
    case tipTap(Side)
    case dialBegan(fingers: Int)
    case dialMoved(fingers: Int, Double)   // signed fraction, clockwise positive
    case window(WindowGesture)
}

/// Turns touch frames into gestures. No UI, clock or system calls, so it can be tested with plain sequences.
public final class GestureStateMachine {
    private enum State {
        case idle
        case edgePending
        case sliding(Edge)
        case talking(Int32)      // lasts until that finger lifts, even if the key is released
        case tracking            // fingers away from the rim, not yet a gesture
        case dialing(Int)
        case consumed            // a one-shot gesture fired; hold the pointer until lift
        case cancelled           // macOS owns the trackpad until every finger lifts
    }

    private struct Track {
        var origin, last: Touch
        var landed: Double
        var travel: Double { hypot(last.x - origin.x, last.y - origin.y) }
    }

    private static let deadZone = 1.5, tapTravel = 2.5, cornerTapTime = 0.25, tapTime = 0.2, settleTime = 0.15
    private static let holdTime = 0.35, holdTravel = 6.0

    private let surface: Surface
    private var state = State.idle
    private var tracks: [Int32: Track] = [:]
    private var startTime = 0.0, lastTime = 0.0, lastLanding = 0.0
    private var peakFingers = 0
    private var tapper: Int32?
    private var rotation = 0.0
    private var multiFingerCapture = false

    public init(surface: Surface) { self.surface = surface }

    /// True while pointer and scroll events should be withheld from macOS.
    public var isCapturing: Bool {
        switch state {
        case .edgePending, .sliding, .dialing, .consumed: true
        case .tracking: multiFingerCapture
        case .idle, .cancelled, .talking: false   // talking can last minutes, so a mouse must keep working
        }
    }

    /// Stops whatever is going on. The caller must deliver the returned events, or the microphone could stay on.
    public func cancel() -> [GestureEvent] {
        defer { reset() }
        if case .talking = state { return [.talkEnded] }
        return []
    }

    private func reset() {
        state = .idle
        tracks = [:]
        tapper = nil
        peakFingers = 0
        rotation = 0
        multiFingerCapture = false
    }

    /// `gate` and `typing` are closures so that ordinary trackpad use never pays for the lookups.
    public func process(_ touches: [Touch], time: Double, config: Config,
                        gate: () -> Bool, typing: () -> Bool) -> [GestureEvent] {
        defer { lastTime = time }
        if touches.isEmpty {
            defer { reset() }
            return finish(time: time, config: config)
        }
        switch state {
        case .cancelled: return []
        case .talking(let id):
            if let touch = touches.first(where: { $0.id == id }), let origin = tracks[id]?.origin,
               hypot(touch.x - origin.x, touch.y - origin.y) < Self.holdTravel { return [] }
            state = .cancelled
            return [.talkEnded]
        case .idle:
            startTime = time
            guard gate(), !typing() else { state = .cancelled; return [] }
        default:
            guard gate() else { state = .cancelled; return [] }
        }
        // Two fingers with one id would be bad data from the driver; the code below relies on them being distinct.
        if touches.contains(where: { $0.majorAxis > config.maxPalmMajorAxis }) || Set(touches.map(\.id)).count < touches.count {
            state = .cancelled
            return []
        }

        switch state {
        case .idle: return begin(touches, time: time, config: config)
        case .edgePending, .sliding: return slide(touches, time: time, config: config)
        case .tracking, .dialing: return multi(touches, time: time, config: config)
        case .consumed, .cancelled, .talking: return []
        }
    }

    // MARK: One finger on the rim

    private func begin(_ touches: [Touch], time: Double, config: Config) -> [GestureEvent] {
        for touch in touches { land(touch, time: time) }
        peakFingers = touches.count
        if touches.count == 1, !edges(at: touches[0], config).isEmpty || corner(at: touches[0], config) != nil {
            state = .edgePending
        } else {
            state = .tracking
            updateCapture(config)
        }
        return []
    }

    private func slide(_ touches: [Touch], time: Double, config: Config) -> [GestureEvent] {
        // A second finger means a native gesture is starting.
        guard touches.count == 1, let touch = touches.first, var track = tracks[touch.id] else {
            state = .cancelled
            return []
        }
        let previous = track.last
        track.last = touch
        tracks[touch.id] = track

        if case .sliding(let edge) = state {
            let binding = config.edge(edge)
            let moved = edge.isVertical ? touch.y - previous.y : touch.x - previous.x
            guard moved != 0 else { return [] }
            var amount = moved / (surface.length(of: edge) * 0.85) * binding.sensitivity
            if config.velocityAdaptive, time > lastTime {
                amount *= min(max(abs(moved) / (time - lastTime) / 80, 0.4), 2)
            }
            return [.slideMoved(edge, binding.inverted ? -amount : amount)]
        }

        guard track.travel > Self.deadZone else {
            // Without a key to hold, a resting hand could switch the microphone on.
            if time - startTime >= Self.holdTime, config.activationModifier != .alwaysOn,
               let corner = corner(at: track.origin, config), config.corner(corner) == .toggleMicMute {
                state = .talking(touch.id)
                return [.talkBegan]
            }
            return []
        }
        let vertical = abs(touch.y - track.origin.y) > abs(touch.x - track.origin.x)
        guard let edge = edges(at: track.origin, config).first(where: { $0.isVertical == vertical }) else {
            state = .cancelled
            return []
        }
        state = .sliding(edge)
        return [.slideBegan(edge)]
    }

    private func edges(at touch: Touch, _ config: Config) -> [Edge] {
        let rim = config.rimWidthPercent * surface.width
        return Edge.allCases.filter { edge in
            let action = config.edge(edge).action
            guard action != .none, !action.needsKey || config.activationModifier != .alwaysOn else { return false }
            switch edge {
            case .left: return touch.x < rim
            case .right: return touch.x > surface.width - rim
            case .top: return touch.y > surface.height - rim
            case .bottom: return touch.y < rim
            }
        }
    }

    private func corner(at touch: Touch, _ config: Config) -> Corner? {
        let size = config.rimWidthPercent * surface.width * 1.5
        let left = touch.x < size, right = touch.x > surface.width - size
        let top = touch.y > surface.height - size, bottom = touch.y < size
        guard left || right, top || bottom else { return nil }
        let corner: Corner = top ? (left ? .topLeft : .topRight) : (left ? .bottomLeft : .bottomRight)
        return config.corner(corner) == .none ? nil : corner
    }

    // MARK: Fingers on the main surface

    private func multi(_ touches: [Touch], time: Double, config: Config) -> [GestureEvent] {
        let current = Set(touches.map(\.id))
        let landed = touches.filter { tracks[$0.id] == nil }
        let lifted = tracks.keys.filter { !current.contains($0) }

        if case .dialing(let fingers) = state {
            guard landed.isEmpty, lifted.isEmpty else { state = .cancelled; return [] }
            let turned = rotate(touches)
            let binding = config.dial(fingers)
            let amount = -turned / .pi * binding.sensitivity
            return amount == 0 ? [] : [.dialMoved(fingers: fingers, binding.inverted ? -amount : amount)]
        }

        if !lifted.isEmpty {
            if lifted.count == 1, let id = tapper, lifted[0] == id, landed.isEmpty, let side = tipTapSide(id, time: time) {
                tracks[id] = nil
                tapper = nil
                lastLanding = time
                peakFingers = tracks.count
                return [.tipTap(side)]
            }
            // Fingers of a three-finger tap rarely lift in the same frame.
            let endingTap = peakFingers == 3 && tapper == nil && landed.isEmpty
                && time - startTime < Self.cornerTapTime && tracks.values.allSatisfy { $0.travel < Self.tapTravel }
            if !endingTap { state = .cancelled }
            return []
        }
        if tracks.count < peakFingers { return [] }

        if !landed.isEmpty {
            let settled = time - lastLanding >= Self.settleTime && tracks.values.allSatisfy { $0.travel < Self.tapTravel }
            tapper = settled && landed.count == 1 && tracks.count <= 2 && config.gestures.tipTapTabSwitch
                && config.activationModifier != .alwaysOn ? landed[0].id : nil
            for touch in landed { land(touch, time: time) }
            peakFingers = tracks.count
            rotation = 0
            if peakFingers > 3 { state = .cancelled; return [] }
            updateCapture(config)
        }

        let turned = rotate(touches)
        rotation += turned
        if let id = tapper, let track = tracks[id], time - track.landed > Self.tapTime { tapper = nil }

        if touches.count == 1 {
            // Plain pointer movement with the key held.
            if tracks.values.first!.travel > Self.tapTravel { state = .cancelled }
            return []
        }
        // With no key to hold, two-finger gestures cannot be told apart from scrolling and zooming.
        guard tapper == nil, config.activationModifier != .alwaysOn else { return [] }

        if touches.count == 2, config.gestures.windowSnapping, let gesture = windowGesture() {
            state = .consumed
            return [.window(gesture)]
        }
        if dialWorks(touches.count, config), abs(rotation) > 10 * .pi / 180 {
            state = .dialing(touches.count)
            return [.dialBegan(fingers: touches.count)]
        }
        return []
    }

    private func land(_ touch: Touch, time: Double) {
        tracks[touch.id] = Track(origin: touch, last: touch, landed: time)
        lastLanding = time
    }

    private func dialWorks(_ fingers: Int, _ config: Config) -> Bool {
        config.gestures.rotaryDials && config.dial(fingers).action != .none
    }

    private func updateCapture(_ config: Config) {
        let g = config.gestures
        multiFingerCapture = config.activationModifier != .alwaysOn && (
            tracks.count == 2 && (dialWorks(2, config) || g.windowSnapping || g.tipTapTabSwitch)
            || tracks.count == 3 && (dialWorks(3, config) || g.threeFingerMiddleClick || g.tipTapTabSwitch))
    }

    private func tipTapSide(_ id: Int32, time: Double) -> Side? {
        guard let tap = tracks[id], time - tap.landed < Self.tapTime,
              tracks.values.allSatisfy({ $0.travel < Self.tapTravel }) else { return nil }
        let anchors = tracks.filter { $0.key != id }.values.map(\.last.x)
        if tap.last.x < anchors.min()! { return .left }
        if tap.last.x > anchors.max()! { return .right }
        return nil
    }

    /// Stores the new positions and returns the mean rotation about the centroid, in radians, counterclockwise positive.
    private func rotate(_ touches: [Touch]) -> Double {
        let old = touches.map { tracks[$0.id]!.last }
        for touch in touches { tracks[touch.id]!.last = touch }
        guard touches.count > 1 else { return 0 }
        let a = Self.centroid(old), b = Self.centroid(touches)
        let total = zip(old, touches).reduce(0.0) { sum, pair in
            let delta = atan2(pair.1.y - b.y, pair.1.x - b.x) - atan2(pair.0.y - a.y, pair.0.x - a.x)
            return sum + atan2(sin(delta), cos(delta))
        }
        return total / Double(touches.count)
    }

    private func windowGesture() -> WindowGesture? {
        let from = tracks.values.map(\.origin), to = tracks.values.map(\.last)
        let spread = { (t: [Touch]) in hypot(t[0].x - t[1].x, t[0].y - t[1].y) }
        if spread(from) > 20, spread(to) / spread(from) < 0.6 { return .pinchIn }
        let a = Self.centroid(from), b = Self.centroid(to)
        let dx = b.x - a.x, dy = b.y - a.y
        guard hypot(dx, dy) > 12, abs(rotation) < 8 * .pi / 180 else { return nil }
        if abs(dx) > abs(dy) { return dx < 0 ? .left : .right }
        return dy > 0 ? .up : .down
    }

    private static func centroid(_ t: [Touch]) -> (x: Double, y: Double) {
        (t.reduce(0) { $0 + $1.x } / Double(t.count), t.reduce(0) { $0 + $1.y } / Double(t.count))
    }

    // MARK: Lift

    private func finish(time: Double, config: Config) -> [GestureEvent] {
        if case .talking = state { return [.talkEnded] }
        guard time - startTime < Self.cornerTapTime, tracks.values.allSatisfy({ $0.travel < Self.tapTravel }) else { return [] }
        switch state {
        case .edgePending:
            guard let corner = corner(at: tracks.values.first!.origin, config) else { return [] }
            return [.corner(corner)]
        case .tracking where peakFingers == 3 && tapper == nil && config.gestures.threeFingerMiddleClick:
            return [.middleClick]
        default:
            return []
        }
    }
}
