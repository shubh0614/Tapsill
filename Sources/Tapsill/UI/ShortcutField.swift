import SwiftUI
import TrackpadCore

extension KeyCombo {
    static let limits = "Shortcuts macOS keeps for itself, such as ⌘Tab, can’t be recorded, but many others are listed under Choose."
    static let repeats = "Repeats as you keep moving, so avoid shortcuts such as ⌘W that shouldn’t run several times."

    var title: String {
        let symbols: [Modifier: String] = [.control: "⌃", .option: "⌥", .shift: "⇧", .command: "⌘"]
        return Modifier.allCases.filter(modifiers.contains).map { symbols[$0]! }.joined() + name
    }

    static let names: [UInt16: String] = [
        36: "↩", 48: "⇥", 49: "Space", 51: "⌫", 53: "⎋", 76: "⌤", 117: "⌦", 115: "↖", 119: "↘", 116: "⇞", 121: "⇟",
        123: "←", 124: "→", 125: "↓", 126: "↑",
        122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5", 97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10",
        103: "F11", 111: "F12", 105: "F13", 107: "F14", 113: "F15", 106: "F16", 64: "F17", 79: "F18", 80: "F19", 90: "F20",
    ]

    init(_ event: NSEvent) {
        // Keys such as Clear type an invisible character.
        let typed = (event.characters(byApplyingModifiers: []) ?? "").uppercased()
        let visible = !typed.isEmpty && typed.unicodeScalars.allSatisfy { !$0.properties.isWhitespace && ![.control, .privateUse, .format].contains($0.properties.generalCategory) }
        let name = Self.names[event.keyCode] ?? (visible ? typed : "Key \(event.keyCode)")
        let flags: [(NSEvent.ModifierFlags, Modifier)] = [(.control, .control), (.option, .option), (.shift, .shift), (.command, .command)]
        self.init(Set(flags.filter { event.modifierFlags.contains($0.0) }.map(\.1)), code: event.keyCode, name: name)
    }
}

/// Listens for one shortcut at a time, and only inside Tapsill's own window.
@MainActor @Observable
final class ShortcutRecorder {
    static let shared = ShortcutRecorder()
    private(set) var field: UUID?
    @ObservationIgnored private var monitor: Any?

    func start(_ field: UUID, _ done: @escaping (KeyCombo) -> Void) {
        stop()
        self.field = field
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            MainActor.assumeIsolated {
                if event.isARepeat { return }
                let combo = KeyCombo(event)
                self.stop()
                // Escape alone cancels.
                if combo.code != 53 || !combo.modifiers.isEmpty { done(combo) }
            }
            return nil
        }
    }

    func stop() {
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
        field = nil
    }
}

/// Choose a standard shortcut, or click Record and press the keys.
struct ShortcutField: View {
    let title: String
    @Binding var combo: KeyCombo?
    @State private var id = UUID()
    @Environment(\.controlActiveState) private var windowState
    private let recorder = ShortcutRecorder.shared

    var body: some View {
        let recording = recorder.field == id
        LabeledContent(title) {
            Menu("Choose") {
                ForEach(ShortcutPresets.sections(), id: \.title) { section in
                    Menu(section.title) {
                        ForEach(section.presets) { preset in
                            Button("\(preset.name)  \(preset.combo.title)") {
                                recorder.stop()
                                combo = preset.combo
                            }
                        }
                    }
                }
            }
            .fixedSize()
            .help("Choose a standard macOS shortcut")
            .accessibilityLabel("Choose a standard shortcut for \(title)")
            Button { recording ? recorder.stop() : recorder.start(id) { combo = $0 } } label: {
                Text(recording ? "Press the keys…" : combo?.title ?? "Record Shortcut").frame(minWidth: 110)
            }
            .help(recording ? "Press Escape to cancel" : "Click, then press the keys you want")
            .accessibilityLabel("\(title), \(recording ? "press the keys now, or Escape to cancel" : combo?.title ?? "no shortcut recorded")")
            if combo != nil, !recording {
                Button { combo = nil } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.plain).foregroundStyle(.secondary)
                    .help("Remove shortcut").accessibilityLabel("Remove shortcut for \(title)")
            }
        }
        .onChange(of: windowState) { if windowState != .key, recorder.field == id { recorder.stop() } }
        .onDisappear { if recorder.field == id { recorder.stop() } }
    }
}

/// One shortcut for each way of sliding or twisting.
struct SliderShortcuts: View {
    @Binding var binding: SliderBinding
    var ways: (more: String, less: String)

    var body: some View {
        ShortcutField(title: ways.more, combo: binding.inverted ? $binding.less : $binding.more)
        ShortcutField(title: ways.less, combo: binding.inverted ? $binding.more : $binding.less)
        Text(KeyCombo.repeats + " " + KeyCombo.limits).font(.callout).foregroundStyle(.secondary)
    }
}
