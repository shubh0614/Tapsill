import SwiftUI
import TrackpadCore
import UniformTypeIdentifiers

// MARK: Trackpad

struct MapTab: View {
    @Environment(AppState.self) private var state
    @State private var selection = Zone.edge(.right)
    @Environment(\.controlActiveState) private var windowState

    var body: some View {
        @Bindable var state = state
        VStack(spacing: 0) {
            TrackpadMapView(selection: $selection, config: state.config)
                .frame(width: 480)
                .padding(.top, 20)
            Form {
                switch selection {
                case .edge(let edge):
                    Section(edge.title) {
                        SliderBindingEditor(binding: Binding(get: { state.config.edge(edge) }, set: { state.config.edges[edge] = $0 }),
                                            gesture: edge.isVertical ? "Slide up or down" : "Slide left or right", ways: edge.ways)
                    }
                case .corner(let corner):
                    Section(corner.title) {
                        QuickActionPicker("Tap", action: Binding(get: { state.config.corner(corner) }, set: { state.config.corners[corner] = $0 }))
                        if state.config.corner(corner) == .toggleMicMute, state.config.activationModifier != .alwaysOn {
                            Text("While muted, hold this corner to talk and lift to mute again. \(Lesson.talkLimit)").foregroundStyle(.secondary)
                        }
                    }
                case .center:
                    Section("Surface") { SurfaceGestures() }
                }
            }
            .formStyle(.grouped)
        }
        .onChange(of: selection) { ShortcutRecorder.shared.stop() }   // or it would save to the zone chosen before
        // Live dots only while this window is the one in use.
        .onChange(of: windowState, initial: true) { TouchMonitor.shared.isLive = windowState == .key }
        .onDisappear { TouchMonitor.shared.isLive = false }
    }
}

struct SliderBindingEditor: View {
    @Environment(AppState.self) private var state
    @Binding var binding: SliderBinding
    var gesture: String
    var ways: (more: String, less: String)

    var body: some View {
        Picker(gesture, selection: $binding.action) {
            ForEach(ContinuousAction.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        if binding.action == .pressKeys { SliderShortcuts(binding: $binding, ways: ways) }
        if binding.action.needsKey, state.config.activationModifier == .alwaysOn {
            Label("This is off while the activation key is set to Always on, so a resting palm can’t set it off. Choose a key in Safety & Feel.", systemImage: "exclamationmark.triangle")
        }
        if !binding.action.hasLevel, binding.action != .none { AccessNote() }
        if binding.action != .none {
            LabeledContent("Sensitivity") {
                Slider(value: $binding.sensitivity, in: 0.25...3) { Text("Sensitivity") } minimumValueLabel: { Text("Low") } maximumValueLabel: { Text("High") }
                    .labelsHidden().frame(width: 240)
            }
            // Counting needs a level; other actions click once per step instead.
            Picker(selection: Binding(get: { !binding.action.hasLevel && binding.haptic == .landmarks ? .detents : binding.haptic }, set: { binding.haptic = $0 })) {
                ForEach(HapticStyle.allCases.filter { binding.action.hasLevel || $0 != .landmarks }, id: \.self) { Text($0.title).tag($0) }
            } label: {
                Text("Haptics")
                if binding.haptic == .landmarks, binding.action.hasLevel {
                    Text("One click at 25%, two at 50%, three at 75%, and four at either end.")
                }
            }
            if binding.action != .pressKeys { Toggle("Reverse direction", isOn: $binding.inverted) }
        }
    }
}

/// Shown where an action sends keys, which macOS drops without access.
struct AccessNote: View {
    @Environment(AppState.self) private var state

    var body: some View {
        if !state.hasAccessibility {
            LabeledContent {
                Button("Set Up…") { PreferencesWindow.show(.general) }
            } label: {
                Label("This needs Accessibility access.", systemImage: "hand.raised")
            }
        }
    }
}

struct QuickActionPicker: View {
    private enum Kind: Hashable { case simple(QuickAction), keys, app, shortcut }

    let title: String
    @Binding var action: QuickAction

    init(_ title: String, action: Binding<QuickAction>) {
        self.title = title
        _action = action
    }

    var body: some View {
        Picker(title, selection: Binding(get: { kind }, set: select)) {
            ForEach(QuickAction.choices, id: \.self) { Text($0.title).tag(Kind.simple($0)) }
            Divider()
            Text("Press a keyboard shortcut").tag(Kind.keys)
            Text("Open an app…").tag(Kind.app)
            Text("Run a shortcut").tag(Kind.shortcut)
        }
        switch action {
        case .openApp(let id):
            LabeledContent("App") { Button(appName(id)) { select(.app) } }
        case .runShortcut(let name):
            TextField("Shortcut name", text: Binding(get: { name }, set: { action = .runShortcut($0) }),
                      prompt: Text("Exactly as it appears in Shortcuts"))
        case .pressKeys(let combo):
            ShortcutField(title: "Shortcut", combo: Binding(get: { combo }, set: { action = .pressKeys($0) }))
            Text(KeyCombo.limits).font(.callout).foregroundStyle(.secondary)
            AccessNote()
        default: EmptyView()
        }
    }

    private var kind: Kind {
        switch action {
        case .pressKeys: .keys
        case .openApp: .app
        case .runShortcut: .shortcut
        default: .simple(action)
        }
    }

    private func select(_ kind: Kind) {
        // Choosing the same item again must not erase the recorded keys or the shortcut's name.
        if kind == self.kind, kind != .app { return }
        switch kind {
        case .simple(let choice): action = choice
        case .keys: action = .pressKeys(nil)
        case .app: if let id = chooseApp() { action = .openApp(id) }
        case .shortcut: action = .runShortcut("")
        }
    }
}

// MARK: Gestures

struct SurfaceGestures: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        Toggle("Three-finger tap to middle-click", isOn: $state.config.gestures.threeFingerMiddleClick)
        Toggle(isOn: $state.config.gestures.tipTapTabSwitch) {
            Text("TipTaps")
            Text("Rest one or two fingers, then tap to the left or right of them.")
        }
    }
}

struct GesturesTab: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        Form {
            Section { SurfaceGestures() }
            if state.config.gestures.tipTapTabSwitch {
                Section("TipTaps") {
                    QuickActionPicker("Tap to the left", action: Binding(get: { state.config.tipTap(.left) }, set: { state.config.tipTaps[.left] = $0 }))
                    QuickActionPicker("Tap to the right", action: Binding(get: { state.config.tipTap(.right) }, set: { state.config.tipTaps[.right] = $0 }))
                }
            }
            Section {
                Toggle(isOn: $state.config.gestures.rotaryDials) {
                    Text("Rotary dials")
                    Text("Twist two or three fingers like a knob. Clockwise turns it up.")
                }
            }
            if state.config.gestures.rotaryDials {
                Section("Two-finger dial") { SliderBindingEditor(binding: $state.config.dials.twoFinger, gesture: "Twist", ways: ("Clockwise", "Counterclockwise")) }
                Section("Three-finger dial") { SliderBindingEditor(binding: $state.config.dials.threeFinger, gesture: "Twist", ways: ("Clockwise", "Counterclockwise")) }
            }
            Section {
                Toggle(isOn: $state.config.gestures.windowSnapping) {
                    Text("Window gestures")
                    Text("With the pointer over a title bar, swipe two fingers left or right to fill half the screen, up to fill it, or down to minimize. Pinch to close (⌘W).")
                }
            }
            if state.config.activationModifier == .alwaysOn {
                Section {
                    Label("TipTaps, dials and window gestures need an activation key. Without one they can’t be told apart from scrolling and zooming.", systemImage: "info.circle")
                }
            }
        }
        .formStyle(.grouped)
    }
}

// MARK: Safety & Feel

struct FeelTab: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        Form {
            Section("Activation") {
                Picker(selection: $state.config.activationModifier) {
                    ForEach(ActivationModifier.allCases, id: \.self) { Text($0.title).tag($0) }
                } label: {
                    Text("Hold this key")
                    Text("Gestures are ignored unless only this key is held.")
                }
                Toggle("Hold the pointer still during a gesture", isOn: $state.config.suppressCursorWhileActive)
            }
            Section("Edges") {
                slider("Edge width", $state.config.rimWidthPercent, 0.04...0.16,
                       "\((state.config.rimWidthPercent * TouchMonitor.shared.surface.width).formatted(.number.precision(.fractionLength(0)))) mm")
                Toggle(isOn: $state.config.fineSteps) {
                    Text("Fine steps")
                    Text("Adjust by 1%. When off, use the standard 16 macOS steps.")
                }
                Toggle(isOn: $state.config.velocityAdaptive) {
                    Text("Adapt to speed")
                    Text("Slow slides are precise, fast slides cover more.")
                }
            }
            Section("Accidental touches") {
                slider("Ignore after typing", $state.config.typingCooldownMs, 0...1000,
                       "\(Int(state.config.typingCooldownMs)) ms")
                slider("Largest touch accepted", $state.config.maxPalmMajorAxis, 8...30,
                       state.config.maxPalmMajorAxis.formatted(.number.precision(.fractionLength(0))))
            }
            Section("Feedback") {
                Toggle("Haptics", isOn: $state.config.hapticsEnabled)
                Toggle("On-screen indicator", isOn: $state.config.hudEnabled)
                Picker("Indicator position", selection: $state.config.hudPosition) {
                    Text("Top").tag(HUDPosition.top)
                    Text("Bottom").tag(HUDPosition.bottom)
                }
                .disabled(!state.config.hudEnabled)
            }
            Section("Displays") {
                Toggle(isOn: $state.config.externalDisplayDDC) {
                    Text("Adjust external monitors")
                    Text("Uses DDC/CI, which must be supported and turned on in the monitor’s own menu.")
                }
            }
        }
        .formStyle(.grouped)
    }

    private func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ text: String) -> some View {
        LabeledContent(title) {
            HStack {
                Slider(value: value, in: range) { Text(title) }.labelsHidden().frame(width: 200)
                Text(text).monospacedDigit().foregroundStyle(.secondary).frame(width: 56, alignment: .trailing)
            }
        }
    }
}

// MARK: Apps

struct AppsTab: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        Form {
            Section {
                ForEach(state.config.excludedBundleIDs, id: \.self) { id in
                    appRow(id) { state.config.excludedBundleIDs.removeAll { $0 == id } }
                }
                Button("Add App…") {
                    if let id = chooseApp(), !state.config.excludedBundleIDs.contains(id) { state.config.excludedBundleIDs.append(id) }
                }
            } header: {
                Text("Turned off in these apps")
            }
            Section {
                Button("Add Profile…") {
                    if let id = chooseApp(), state.config.appProfiles[id] == nil { state.config.appProfiles[id] = AppProfile() }
                }
            } header: {
                Text("App profiles")
                Text("Change what a zone does while an app is in front. Everything else keeps your main settings.")
            }
            ForEach(state.config.appProfiles.keys.sorted(), id: \.self) { id in
                Section {
                    appRow(id) { state.config.appProfiles[id] = nil }
                    ProfileEditor(profile: Binding(get: { state.config.appProfiles[id] ?? AppProfile() },
                                                   set: { state.config.appProfiles[id] = $0 }),
                                  main: state.config)
                }
            }
        }
        .formStyle(.grouped)
    }

    private func appRow(_ id: String, remove: @escaping () -> Void) -> some View {
        HStack {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 20, height: 20)
                Text(appName(id))
            } else {
                Image(systemName: "app.dashed").frame(width: 20, height: 20).foregroundStyle(.secondary)
                Text(id)
                Text("Not installed").foregroundStyle(.secondary)
            }
            Spacer()
            Button("Remove", action: remove).accessibilityLabel("Remove \(appName(id))")
        }
    }
}

private struct ProfileEditor: View {
    @Binding var profile: AppProfile
    let main: Config

    var body: some View {
        DisclosureGroup("Edges") {
            ForEach(Edge.allCases, id: \.self) { edge in
                Picker(edge.title, selection: Binding(
                    get: { profile.edges?[edge]?.action },
                    set: { action in
                        if let action, action == profile.edges?[edge]?.action { return }   // keeps recorded shortcuts
                        var binding = main.edge(edge)
                        if let action { binding.action = action }
                        profile.edges = Self.changed(profile.edges, edge, action == nil ? nil : binding)
                    })) {
                    Text("Main setting (\(main.edge(edge).action.title))").tag(ContinuousAction?.none)
                    Divider()
                    ForEach(ContinuousAction.allCases, id: \.self) { Text($0.title).tag(Optional($0)) }
                }
                if let own = profile.edges?[edge], own.action == .pressKeys {
                    SliderShortcuts(binding: Binding(get: { own }, set: { profile.edges?[edge] = $0 }), ways: edge.ways)
                }
            }
        }
        DisclosureGroup("Corners") {
            ForEach(Corner.allCases, id: \.self) { corner in
                quick(corner.title, main.corner(corner), Binding(
                    get: { profile.corners?[corner] }, set: { profile.corners = Self.changed(profile.corners, corner, $0) }))
            }
        }
        DisclosureGroup("TipTaps") {
            ForEach(Side.allCases, id: \.self) { side in
                quick(side == .left ? "Tap to the left" : "Tap to the right", main.tipTap(side), Binding(
                    get: { profile.tipTaps?[side] }, set: { profile.tipTaps = Self.changed(profile.tipTaps, side, $0) }))
            }
        }
    }

    @ViewBuilder private func quick(_ title: String, _ main: QuickAction, _ selection: Binding<QuickAction?>) -> some View {
        let combo: KeyCombo?? = if case .pressKeys(let combo)? = selection.wrappedValue { combo } else { nil }
        // Every recorded shortcut counts as the same menu choice.
        Picker(title, selection: Binding(get: { combo == nil ? selection.wrappedValue : .pressKeys(nil) }, set: { if combo == nil || $0 != .pressKeys(nil) { selection.wrappedValue = $0 } })) {
            Text("Main setting (\(main.title))").tag(QuickAction?.none)
            Divider()
            ForEach(QuickAction.choices, id: \.self) { Text($0.title).tag(Optional($0)) }
            Text("Press a keyboard shortcut").tag(Optional(QuickAction.pressKeys(nil)))
            // Set by editing the settings file.
            if combo == nil, let current = selection.wrappedValue, !QuickAction.choices.contains(current) { Text(current.title).tag(Optional(current)) }
        }
        if let combo { ShortcutField(title: "Shortcut", combo: Binding(get: { combo }, set: { selection.wrappedValue = .pressKeys($0) })) }
    }

    private static func changed<K: Hashable, V>(_ old: [K: V]?, _ key: K, _ value: V?) -> [K: V]? {
        var new = old ?? [:]
        new[key] = value
        return new.isEmpty ? nil : new
    }
}

// MARK: General

struct GeneralTab: View {
    @Environment(AppState.self) private var state

    var body: some View {
        @Bindable var state = state
        Form {
            if let problem = state.problem {
                Section { Label(problem, systemImage: "exclamationmark.triangle.fill") }
            }
            Section("Setup") {
                check("Accessibility", "Holds the pointer still and sends clicks, shortcuts and window changes.",
                      done: state.hasAccessibility, "Allow…", Permissions.requestAccessibility)
                check("Screen Recording", "For screenshots and copying text from the screen.",
                      done: state.hasScreenRecording, "Allow…", Permissions.requestScreenRecording)
                if state.config.activationModifier == .fn {
                    check("Quiet 🌐 key", "In Keyboard settings, set “Press 🌐 key to” to Do Nothing, so letting go of fn doesn’t open anything.",
                          done: state.globeKeyIsQuiet, "Open Settings…", Permissions.openKeyboardSettings)
                }
            }
            Section {
                Toggle(isOn: $state.launchAtLogin) {
                    Text("Open at login")
                    Text("Tapsill keeps running in the menu bar when you close this window.")
                }
            }
            Section("Settings file") {
                HStack {
                    Button("Export…", action: export)
                    Button("Import…", action: importFile)
                    Spacer()
                    Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([ConfigStore.url]) }
                        .disabled(!FileManager.default.fileExists(atPath: ConfigStore.url.path))
                }
            }
        }
        .formStyle(.grouped)
        .task {
            // Access is granted in System Settings, which sends no notification.
            while !Task.isCancelled, !(state.hasAccessibility && state.hasScreenRecording && state.globeKeyIsQuiet) {
                state.refreshPermissions()
                try? await Task.sleep(for: .seconds(1))
            }
        }
    }

    private func check(_ title: String, _ detail: String, done: Bool, _ button: String, _ action: @escaping () -> Void) -> some View {
        LabeledContent {
            if done {
                Label("Done", systemImage: "checkmark.circle.fill").foregroundStyle(.secondary)
            } else {
                Button(button, action: action).accessibilityLabel("\(button) \(title)")
            }
        } label: {
            Text(title)
            Text(detail)
        }
    }

    private func export() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Tapsill Settings.json"
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let url = panel.url { state.exportConfig(to: url) }
    }

    private func importFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.json]
        if panel.runModal() == .OK, let url = panel.url { state.importConfig(from: url) }
    }
}
