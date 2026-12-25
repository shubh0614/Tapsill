import AppKit
import TrackpadCore

/// SwiftUI has its own Edge; inside this app the name means a trackpad edge.
typealias Edge = TrackpadCore.Edge

extension ActivationModifier {
    var title: String {
        switch self {
        case .fn: "fn"
        case .control: "Control"
        case .option: "Option"
        case .rightCommand: "Right Command"
        case .controlOption: "Control-Option"
        case .alwaysOn: "Always on"
        }
    }
}

extension ContinuousAction {
    /// Has a 0–100% level, as opposed to sending repeated steps.
    var hasLevel: Bool { [.systemVolume, .displayBrightness, .keyboardBacklight].contains(self) }

    var title: String {
        switch self {
        case .none: "Nothing"
        case .systemVolume: "Volume"
        case .displayBrightness: "Display brightness"
        case .keyboardBacklight: "Keyboard backlight"
        case .zoom: "Zoom in and out"
        case .mediaScrub: "Skip through media (arrow keys)"
        case .undo: "Undo and redo"
        case .pressKeys: "Keyboard shortcuts"
        }
    }
    var symbol: String {
        switch self {
        case .none: "minus"
        case .systemVolume: "speaker.wave.2.fill"
        case .displayBrightness: "sun.max.fill"
        case .keyboardBacklight: "light.max"
        case .zoom: "plus.magnifyingglass"
        case .mediaScrub: "forward.fill"
        case .undo: "arrow.uturn.backward"
        case .pressKeys: "keyboard"
        }
    }

    /// What sliding each way does, to finish a sentence such as "Up …, down …".
    var directions: (more: String, less: String) {
        switch self {
        case .zoom: ("to zoom in", "to zoom out")
        case .mediaScrub: ("to skip ahead", "to go back")
        case .undo: ("to redo", "to undo")
        default: ("for more", "for less")
        }
    }

    /// Indicator text while undoing; `steps` is negative for undo.
    static func undoStatus(_ steps: Int) -> String {
        switch steps {
        case 0: "Back where you started"
        case ..<0: steps == -1 ? "Undo 1 step" : "Undo \(-steps) steps"
        default: steps == 1 ? "Redo 1 step" : "Redo \(steps) steps"
        }
    }
}

extension SliderBinding {
    var directions: (more: String, less: String) {
        guard action == .pressKeys else { return action.directions }
        let words = { (combo: KeyCombo?) in combo.map { "to press \($0.title)" } ?? "does nothing" }
        return (words(more), words(less))
    }
}

extension QuickAction {
    static let choices: [QuickAction] = [
        .none, .toggleMicMute, .toggleAudioMute, .mediaPlayPause, .mediaPrevious, .mediaNext,
        .previousTab, .nextTab, .screenshotAreaToClipboard, .screenshotFullToClipboard, .screenshotText, .lockScreen,
    ]

    var title: String {
        switch self {
        case .none: "Nothing"
        case .toggleMicMute: "Mute microphone"
        case .toggleAudioMute: "Mute sound"
        case .mediaPlayPause: "Play or pause"
        case .mediaNext: "Next track"
        case .mediaPrevious: "Previous track"
        case .screenshotAreaToClipboard: "Copy a screenshot of an area"
        case .screenshotFullToClipboard: "Copy a screenshot of the screen"
        case .screenshotText: "Copy text from an area"
        case .lockScreen: "Lock screen"
        case .previousTab: "Previous tab"
        case .nextTab: "Next tab"
        case .openApp(let id): "Open \(appName(id))"
        case .runShortcut(let name): "Run shortcut \(name)"
        case .pressKeys(let combo): "Press \(combo?.title ?? "a keyboard shortcut")"
        }
    }
    var symbol: String {
        switch self {
        case .none: "minus"
        case .toggleMicMute: "mic.slash.fill"
        case .toggleAudioMute: "speaker.slash.fill"
        case .mediaPlayPause: "playpause.fill"
        case .mediaNext: "forward.end.fill"
        case .mediaPrevious: "backward.end.fill"
        case .screenshotAreaToClipboard: "rectangle.dashed"
        case .screenshotFullToClipboard: "camera.fill"
        case .screenshotText: "text.viewfinder"
        case .lockScreen: "lock.fill"
        case .previousTab: "arrow.left.square"
        case .nextTab: "arrow.right.square"
        case .openApp: "app.fill"
        case .runShortcut: "square.stack.3d.up.fill"
        case .pressKeys: "keyboard"
        }
    }
}

extension HapticStyle {
    var title: String {
        switch self {
        case .landmarks: "Count the level"
        case .detents: "Clicks along the way"
        case .limitsOnly: "Only at 0% and 100%"
        case .off: "Off"
        }
    }
}

extension Edge {
    var title: String {
        switch self {
        case .left: "Left edge"
        case .right: "Right edge"
        case .top: "Top edge"
        case .bottom: "Bottom edge"
        }
    }
}

extension Edge {
    /// Names for the two ways of sliding.
    var ways: (more: String, less: String) { isVertical ? ("Slide up", "Slide down") : ("Slide right", "Slide left") }
}

extension Corner {
    var title: String {
        switch self {
        case .topLeft: "Top-left corner"
        case .topRight: "Top-right corner"
        case .bottomLeft: "Bottom-left corner"
        case .bottomRight: "Bottom-right corner"
        }
    }
}

func appName(_ bundleID: String) -> String {
    NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        .map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") } ?? bundleID
}

/// Asks for an app and returns its bundle identifier.
@MainActor
func chooseApp() -> String? {
    let panel = NSOpenPanel()
    panel.directoryURL = URL(fileURLWithPath: "/Applications")
    panel.allowedContentTypes = [.application]
    panel.prompt = "Choose"
    return panel.runModal() == .OK ? panel.url.flatMap { Bundle(url: $0)?.bundleIdentifier } : nil
}
