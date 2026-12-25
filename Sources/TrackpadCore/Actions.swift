import Foundation

public enum Edge: String, Codable, CodingKeyRepresentable, CaseIterable, Sendable {
    case left, right, top, bottom
    public var isVertical: Bool { self == .left || self == .right }
}

public enum Corner: String, Codable, CodingKeyRepresentable, CaseIterable, Sendable {
    case topLeft, topRight, bottomLeft, bottomRight
}

public enum Side: String, Codable, CodingKeyRepresentable, CaseIterable, Sendable {
    case left, right
}

/// Actions driven by a sliding or rotating amount.
public enum ContinuousAction: String, Codable, CaseIterable, Sendable {
    case none, systemVolume, displayBrightness, keyboardBacklight, zoom, mediaScrub, undo, pressKeys

    /// Without a key to hold, a resting palm could set these off and change someone's work.
    public var needsKey: Bool { self == .undo || self == .pressKeys }
}

/// One-shot actions. Stored as a plain string; some carry a value, e.g. "openApp:com.apple.Safari".
public enum QuickAction: Codable, Hashable, Sendable {
    case none, toggleMicMute, toggleAudioMute, mediaPlayPause, mediaNext, mediaPrevious
    case screenshotAreaToClipboard, screenshotFullToClipboard, screenshotText, lockScreen, previousTab, nextTab
    case openApp(String), runShortcut(String)
    case pressKeys(KeyCombo?)   // nil until one is recorded

    static let simple: [String: QuickAction] = [
        "none": .none, "toggleMicMute": .toggleMicMute, "toggleAudioMute": .toggleAudioMute,
        "mediaPlayPause": .mediaPlayPause, "mediaNext": .mediaNext, "mediaPrevious": .mediaPrevious,
        "screenshotAreaToClipboard": .screenshotAreaToClipboard,
        "screenshotFullToClipboard": .screenshotFullToClipboard,
        "screenshotText": .screenshotText, "lockScreen": .lockScreen, "previousTab": .previousTab, "nextTab": .nextTab,
    ]

    public init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        if let action = Self.simple[text] {
            self = action
        } else if text.hasPrefix("openApp:") {
            self = .openApp(String(text.dropFirst("openApp:".count)))
        } else if text.hasPrefix("runShortcut:") {
            self = .runShortcut(String(text.dropFirst("runShortcut:".count)))
        } else if text == "pressKeys:" {
            self = .pressKeys(nil)
        } else if text.hasPrefix("pressKeys:"), let combo = KeyCombo(text: String(text.dropFirst("pressKeys:".count))) {
            self = .pressKeys(combo)
        } else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unknown action “\(text)”"))
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .openApp(let id): try container.encode("openApp:" + id)
        case .runShortcut(let name): try container.encode("runShortcut:" + name)
        case .pressKeys(let combo): try container.encode("pressKeys:" + (combo?.text ?? ""))
        default: try container.encode(Self.simple.first { $0.value == self }!.key)
        }
    }
}
