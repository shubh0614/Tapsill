import SwiftUI

struct MenuBarView: View {
    @Environment(AppState.self) private var state
    private let screenshots = ScreenshotController.shared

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
                Label(state.config.collectScreenshots ? "Add Screenshot of an Area" : "Copy Screenshot of an Area", systemImage: "camera.viewfinder")
                    .frame(maxWidth: .infinity)
            }
            Button {
                NSApp.keyWindow?.close()
                state.perform(.screenshotText)
            } label: {
                Label("Copy Text from an Area", systemImage: "text.viewfinder").frame(maxWidth: .infinity)
            }
            Toggle(isOn: Binding(get: { state.config.collectScreenshots }, set: {
                state.config.collectScreenshots = $0
                if !$0 { screenshots.clear() }
            })) {
                Text("Collect several screenshots").frame(maxWidth: .infinity, alignment: .leading)
            }
            .toggleStyle(.switch)
            .controlSize(.small)
            .help("Each new screenshot joins the ones before it, so one paste gives you all of them.")
            if !screenshots.collected.isEmpty { collection }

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

    private var collection: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(Array(screenshots.collected.enumerated()), id: \.element.id) { index, shot in
                        Button { ScreenshotController.write([shot.id]) } label: {
                            Image(nsImage: shot.thumbnail)
                                .resizable().scaledToFill()
                                .frame(width: 66, height: 44)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(.separator))
                        }
                        .buttonStyle(.plain)
                        .help("Copy only this one")
                        .accessibilityLabel("Copy only screenshot \(index + 1)")
                    }
                }
            }
            .scrollIndicators(.never)
            HStack {
                Text("Click one to copy only that.").font(.subheadline).foregroundStyle(.secondary)
                Spacer()
                Button("Copy All") { screenshots.copyAll() }
                Button("Clear", action: screenshots.clear)
            }
            .controlSize(.small)
        }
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
