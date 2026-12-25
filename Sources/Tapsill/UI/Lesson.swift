import SwiftUI
import TrackpadCore

/// One gesture in the tutorial. Names and results come from the current settings, so it always teaches what will really happen.
enum Lesson: Hashable {
    case key, edge(Edge), corner(Corner), talk, middleClick, tipTap(Side), dial(Int), window(WindowGesture)

    static let sections: [(title: String, lessons: [Lesson])] = [
        ("Start here", [.key]),
        ("Edges", [.edge(.right), .edge(.left), .edge(.top), .edge(.bottom)]),
        ("Corners", Corner.allCases.map(Lesson.corner) + [.talk]),
        ("Taps", [.middleClick, .tipTap(.left), .tipTap(.right)]),
        ("Dials", [.dial(2), .dial(3)]),
        ("Windows", [.window(.left), .window(.right), .window(.up), .window(.down), .window(.pinchIn)]),
    ]
    static let all = sections.flatMap(\.lessons)

    static func talkCorner(_ config: Config) -> Corner? {
        Corner.allCases.first { config.corner($0) == .toggleMicMute }
    }

    func slider(_ config: Config) -> SliderBinding? {
        switch self {
        case .edge(let edge): config.edge(edge)
        case .dial(let fingers): config.dial(fingers)
        default: nil
        }
    }

    func quickAction(_ config: Config) -> QuickAction? {
        switch self {
        case .corner(let corner): config.corner(corner)
        case .tipTap(let side): config.tipTap(side)
        default: nil
        }
    }

    func title(_ config: Config) -> String {
        if slider(config)?.action == ContinuousAction.none || quickAction(config) == QuickAction.none { return "Not assigned" }
        if let slider = slider(config) { return slider.action.title }
        if let action = quickAction(config) { return action.title }
        return switch self {
        case .key: config.activationModifier == .alwaysOn ? "Always on" : "Hold \(config.activationModifier.title)"
        case .talk: "Hold to talk"
        case .middleClick: "Middle click"
        case .window(.left): "Fill the left half"
        case .window(.right): "Fill the right half"
        case .window(.up): "Fill the screen"
        case .window(.down): "Minimize"
        case .window(.pinchIn): "Close"
        default: ""
        }
    }

    var place: String {
        switch self {
        case .key: "Turns gestures on"
        case .edge(let edge): edge.title
        case .corner(let corner): corner.title
        case .talk: "Microphone corner"
        case .middleClick: "Three-finger tap"
        case .tipTap(let side): "TipTap \(side == .left ? "left" : "right")"
        case .dial(let fingers): "\(fingers == 2 ? "Two" : "Three")-finger twist"
        case .window(.pinchIn): "Two-finger pinch on a title bar"
        case .window(let gesture): "Two-finger swipe \(gesture) on a title bar"
        }
    }

    func symbol(_ config: Config) -> String {
        if let slider = slider(config) { return slider.action.symbol }
        if let action = quickAction(config) { return action.symbol }
        return switch self {
        case .key: "keyboard"
        case .talk: "mic.fill"
        case .middleClick: "computermouse.fill"
        case .window(.left): "rectangle.lefthalf.filled"
        case .window(.right): "rectangle.righthalf.filled"
        case .window(.up): "rectangle.fill"
        case .window(.down): "dock.arrow.down.rectangle"
        default: "xmark.rectangle"
        }
    }

    func steps(_ config: Config) -> String {
        let key = config.activationModifier
        let hold = key == .alwaysOn ? "" : "Hold \(key.title), then "
        var text: String
        switch self {
        case .key:
            return key == .alwaysOn
                ? "No key is needed for edges, corners and the three-finger tap. TipTaps, dials and window gestures need one, which you can choose in Safety & Feel."
                : "Without \(key.title), the trackpad works as usual. Hold \(key.title) first, then touch the trackpad to use any gesture. Let go to stop."
        case .edge(let edge):
            let words = config.edge(edge).directions
            let reversed = config.edge(edge).inverted
            text = edge.isVertical ? "slide one finger along the \(edge.rawValue) edge. \(reversed ? "Down" : "Up") \(words.more), \(reversed ? "up" : "down") \(words.less)."
                : "slide one finger along the \(edge.rawValue) edge. \(reversed ? "Left" : "Right") \(words.more), \(reversed ? "right" : "left") \(words.less)."
        case .corner(let corner): text = "tap the \(corner.title.lowercased()) with one finger and lift quickly."
        case .talk: text = "while your microphone is muted, rest one finger on the \((Self.talkCorner(config) ?? .topLeft).title.lowercased()). It stays on until you lift, even if you let go of the key."
        case .middleClick: text = "tap anywhere away from the edges with three fingers together. On a link, this opens a new tab."
        case .tipTap(let side): text = "rest one finger and tap with another to its \(side.rawValue). Keep the first finger down to repeat."
        case .dial(let fingers):
            let reversed = slider(config)!.inverted
            text = "place \(fingers == 2 ? "two" : "three") fingers and twist them like a knob. \(reversed ? "Counterclockwise" : "Clockwise") \(slider(config)!.directions.more)."
        case .window(.pinchIn): text = "with the pointer over a window’s title bar, pinch two fingers together. This presses ⌘W, which closes just the tab in some apps."
        case .window(let gesture): text = "with the pointer over a window’s title bar, swipe two fingers \(gesture)."
        }
        if let slider = slider(config), slider.action.hasLevel, slider.haptic == .landmarks, config.hapticsEnabled {
            text += " You’ll feel one click at 25%, two at 50%, three at 75% and four at either end."
        }
        return hold.isEmpty ? text.prefix(1).uppercased() + text.dropFirst() : hold + text
    }

    static let talkLimit = "If Tapsill crashes or is force quit while you talk, the microphone stays on."

    /// What the gesture can't do, if there's something to know.
    func limits(_ config: Config) -> String? {
        if self == .talk { return Self.talkLimit }
        if slider(config)?.action == .pressKeys {
            return "\(KeyCombo.repeats) \(KeyCombo.limits) Edges and dials press shortcuts only with an activation key, not when it’s set to Always on."
        }
        if case .pressKeys = quickAction(config) { return KeyCombo.limits }
        return nil
    }

    init?(_ event: GestureEvent) {
        switch event {
        case .slideBegan(let edge): self = .edge(edge)
        case .corner(let corner): self = .corner(corner)
        case .talkBegan: self = .talk
        case .middleClick: self = .middleClick
        case .tipTap(let side): self = .tipTap(side)
        case .dialBegan(let fingers): self = .dial(fingers)
        case .window(let gesture): self = .window(gesture)
        case .slideMoved, .dialMoved, .talkEnded: return nil
        }
    }

    /// Sends clicks or keys, or moves windows. Levels, muting and screenshots work without it.
    func needsAccessibility(_ config: Config) -> Bool {
        if let slider = slider(config) { return !slider.action.hasLevel }
        if let action = quickAction(config) {
            if case .pressKeys = action { return true }
            return [.mediaPlayPause, .mediaNext, .mediaPrevious, .previousTab, .nextTab].contains(action)
        }
        return self != .key && self != .talk
    }

    /// Why the gesture won't respond right now, if it won't.
    enum Obstacle { case noAction, switchedOff(WritableKeyPath<GestureToggles, Bool>), needsKey }

    func obstacle(_ config: Config) -> Obstacle? {
        let toggle: WritableKeyPath<GestureToggles, Bool>? = switch self {
        case .middleClick: \.threeFingerMiddleClick
        case .tipTap: \.tipTapTabSwitch
        case .dial: \.rotaryDials
        case .window: \.windowSnapping
        default: nil
        }
        if self == .talk, Self.talkCorner(config) == nil { return .noAction }
        if let toggle, !config.gestures[keyPath: toggle] { return .switchedOff(toggle) }
        if slider(config)?.action == ContinuousAction.none || quickAction(config) == QuickAction.none { return .noAction }
        if quickAction(config) == .pressKeys(nil) { return .noAction }
        if let slider = slider(config), slider.action == .pressKeys, slider.more == nil, slider.less == nil { return .noAction }
        if case .edge(let edge) = self, config.edge(edge).action.needsKey, config.activationModifier == .alwaysOn { return .needsKey }
        switch self {
        case .tipTap, .dial, .window, .talk: return config.activationModifier == .alwaysOn ? .needsKey : nil
        default: return nil
        }
    }
}
