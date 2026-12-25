import SwiftUI

struct MenuBarView: View {
    @Environment(AppState.self) private var state

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Toggle(isOn: Binding(get: { state.config.enabled }, set: state.setEnabled)) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Tapsill").font(.headline)
                    Text(state.status).font(.subheadline).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)

            if let problem = state.problem { notice(problem, "exclamationmark.triangle.fill") }
            if !state.hasAccessibility {
                notice("Clicks, shortcuts and holding the pointer still need Accessibility access.", "hand.raised.fill")
                Button("Set Up Access…") { open(.general) }
            }
            if state.micMuted {
                HStack {
                    Label("Microphone muted", systemImage: "mic.slash.fill")
                    Spacer()
                    Button("Unmute") { state.perform(.toggleMicMute) }
                }
            }

            VStack(spacing: 10) {
                slider("Volume", state.volume == 0 ? "speaker.slash.fill" : "speaker.wave.2.fill", state.volume, state.setVolume)
                slider("Display brightness", "sun.max.fill", state.brightness, state.setBrightness)
                if state.keyboardLight != nil {
                    slider("Keyboard backlight", "light.max", state.keyboardLight, state.setKeyboardLight)
                }
            }

            Button {
                NSApp.keyWindow?.close()
                state.perform(.screenshotAreaToClipboard)
            } label: {
                Label("Copy Screenshot of an Area", systemImage: "camera.viewfinder").frame(maxWidth: .infinity)
            }

            Divider()
            HStack {
                if state.pausedUntil != nil {
                    Button("Resume", action: state.resume)
                } else {
                    Button("Pause for 1 Hour", action: state.pauseForAnHour).disabled(!state.config.enabled)
                }
                Spacer()
                HelpLink { open(.tutorial) }.help("Show the tutorial").accessibilityLabel("Tutorial")
                Button("Settings…") { open() }.keyboardShortcut(",")
                Button("Quit") { NSApp.terminate(nil) }.keyboardShortcut("q")
            }
        }
        .padding(16)
        .frame(width: 320)
        .onAppear(perform: state.refresh)
    }

    private func notice(_ text: String, _ symbol: String) -> some View {
        Label(text, systemImage: symbol).font(.callout).fixedSize(horizontal: false, vertical: true)
    }

    private func slider(_ title: String, _ symbol: String, _ value: Float?, _ set: @escaping (Float) -> Void) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).frame(width: 20).foregroundStyle(.secondary)
            Slider(value: Binding(get: { value ?? 0 }, set: set), in: 0...1) { Text(title) }
                .labelsHidden()
                .disabled(value == nil)
            Text(value.map { Double($0).formatted(.percent.precision(.fractionLength(0))) } ?? "N/A")
                .monospacedDigit()
                .foregroundStyle(.secondary)
                .frame(width: 40, alignment: .trailing)
        }
        .help(value == nil ? "\(title) isn’t adjustable on this device" : title)
    }

    private func open(_ tab: PreferencesWindow.Tab? = nil) {
        NSApp.keyWindow?.close()   // the popover stays open otherwise
        PreferencesWindow.show(tab)
    }
}
