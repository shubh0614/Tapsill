import Foundation

public enum ActivationModifier: String, Codable, CaseIterable, Sendable {
    case fn, control, option, rightCommand, controlOption, alwaysOn
}

public enum HapticStyle: String, Codable, CaseIterable, Sendable {
    case landmarks, detents, limitsOnly, off

    /// The quarter (1, 2 or 3) passed or reached on the way from one level to the next, if any.
    public static func quarter(from old: Float, to new: Float) -> Int? {
        let passed = (1...3).filter { quarter in
            let mark = Float(quarter) / 4
            return old < mark && new >= mark || old > mark && new <= mark
        }
        return new > old ? passed.last : passed.first
    }
}
public enum HUDPosition: String, Codable, CaseIterable, Sendable { case top, bottom }

public struct SliderBinding: Codable, Equatable, Sendable {
    public var action: ContinuousAction
    public var sensitivity = 1.0
    public var inverted = false
    public var haptic = HapticStyle.landmarks
    /// For `.pressKeys`: what each direction presses.
    public var more, less: KeyCombo?

    public init(_ action: ContinuousAction) { self.action = action }

    enum CodingKeys: String, CodingKey { case action, sensitivity, inverted, haptic, more, less }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        action = try c.decode(ContinuousAction.self, forKey: .action)
        sensitivity = try c.decodeIfPresent(Double.self, forKey: .sensitivity) ?? 1
        inverted = try c.decodeIfPresent(Bool.self, forKey: .inverted) ?? false
        haptic = try c.decodeIfPresent(HapticStyle.self, forKey: .haptic) ?? .landmarks
        more = try c.decodeIfPresent(KeyCombo.self, forKey: .more)
        less = try c.decodeIfPresent(KeyCombo.self, forKey: .less)
    }
}

public struct GestureToggles: Codable, Equatable, Sendable {
    public var threeFingerMiddleClick = true
    public var tipTapTabSwitch = true
    public var rotaryDials = false
    public var windowSnapping = false
}

public struct Dials: Codable, Equatable, Sendable {
    public var twoFinger = SliderBinding(.systemVolume)
    public var threeFinger = SliderBinding(.displayBrightness)
}

/// Only the zones listed here differ from the main settings while that app is in front.
public struct AppProfile: Codable, Equatable, Sendable {
    public var edges: [Edge: SliderBinding]? = nil
    public var corners: [Corner: QuickAction]? = nil
    public var tipTaps: [Side: QuickAction]? = nil
    public init() {}
}

public struct Config: Codable, Equatable, Sendable {
    public var enabled = true
    public var activationModifier = ActivationModifier.fn
    public var suppressCursorWhileActive = true
    public var rimWidthPercent = 0.08
    public var velocityAdaptive = false
    public var fineSteps = true
    public var typingCooldownMs = 300.0
    public var maxPalmMajorAxis = 14.0
    public var hapticsEnabled = true
    public var hudEnabled = true
    public var hudPosition = HUDPosition.bottom
    public var externalDisplayDDC = false
    public var collectScreenshots = false
    public var edges: [Edge: SliderBinding] = [
        .left: .init(.displayBrightness), .right: .init(.systemVolume),
        .top: .init(.keyboardBacklight), .bottom: .init(.undo),
    ]
    public var corners: [Corner: QuickAction] = [
        .topLeft: .toggleMicMute, .topRight: .toggleAudioMute,
        .bottomLeft: .mediaPlayPause, .bottomRight: .screenshotAreaToClipboard,
    ]
    public var tipTaps: [Side: QuickAction] = [.left: .previousTab, .right: .nextTab]
    public var gestures = GestureToggles()
    public var dials = Dials()
    public var excludedBundleIDs = ["com.figma.Desktop", "org.blenderfoundation.blender"]
    public var appProfiles: [String: AppProfile] = [:]

    public init() {}

    public func edge(_ edge: Edge) -> SliderBinding { edges[edge] ?? .init(.none) }
    public func dial(_ fingers: Int) -> SliderBinding { fingers == 2 ? dials.twoFinger : dials.threeFinger }
    public func corner(_ corner: Corner) -> QuickAction { corners[corner] ?? .none }
    public func tipTap(_ side: Side) -> QuickAction { tipTaps[side] ?? .none }

    public func resolved(for bundleID: String?) -> Config {
        guard let bundleID, let profile = appProfiles[bundleID] else { return self }
        var copy = self
        copy.edges.merge(profile.edges ?? [:]) { $1 }
        copy.corners.merge(profile.corners ?? [:]) { $1 }
        copy.tipTaps.merge(profile.tipTaps ?? [:]) { $1 }
        return copy
    }

    // MARK: JSON

    /// Reads hand-edited or older files: missing keys take their defaults, numbers are clamped to usable ranges.
    public init(json: Data) throws {
        guard let user = try JSONSerialization.jsonObject(with: json) as? [String: Any],
              let base = try JSONSerialization.jsonObject(with: Config().json()) as? [String: Any],
              !Set(user.keys).isDisjoint(with: base.keys)   // some other JSON file would reset everything to defaults
        else { throw CocoaError(.fileReadCorruptFile) }
        let merged = Self.merge(base, user)
        self = try JSONDecoder().decode(Config.self, from: JSONSerialization.data(withJSONObject: merged))
        rimWidthPercent = min(max(rimWidthPercent, 0.04), 0.16)
        typingCooldownMs = min(max(typingCooldownMs, 0), 2000)
        maxPalmMajorAxis = min(max(maxPalmMajorAxis, 8), 30)
        edges = edges.mapValues(Self.clamped)
        dials.twoFinger = Self.clamped(dials.twoFinger)
        dials.threeFinger = Self.clamped(dials.threeFinger)
        for id in appProfiles.keys { appProfiles[id]!.edges = appProfiles[id]!.edges?.mapValues(Self.clamped) }
    }

    public func json() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try encoder.encode(self)
    }

    private static func merge(_ base: [String: Any], _ over: [String: Any]) -> [String: Any] {
        base.merging(over) { old, new in
            if let old = old as? [String: Any], let new = new as? [String: Any] { return merge(old, new) }
            return new
        }
    }

    private static func clamped(_ binding: SliderBinding) -> SliderBinding {
        var copy = binding
        copy.sensitivity = min(max(copy.sensitivity, 0.25), 3)
        return copy
    }
}
