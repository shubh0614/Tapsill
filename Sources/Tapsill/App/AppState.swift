import AppKit
import CoreAudio
import Observation
import ServiceManagement
import TrackpadCore

@MainActor @Observable
final class AppState {
    static let shared = AppState()

    var config: Config {
        didSet {
            guard config != oldValue else { return }
            applyToEngine()
            #if DEBUG
            if staged { return }   // never save sample settings
            #endif
            saveSoon()
        }
    }
    private(set) var problem: String?
    private(set) var pausedUntil: Date?
    private(set) var frontApp: NSRunningApplication?

    // Current hardware levels; nil means the device doesn't offer that control.
    private(set) var volume: Float?
    private(set) var brightness: Float?
    private(set) var keyboardLight: Float?
    private(set) var micMuted = false
    private(set) var hasTrackpad = true
    /// The latest gesture that did something, for the tutorial's “try it” check.
    private(set) var lastGesture: (lesson: Lesson, time: Date)?

    private(set) var hasAccessibility = false
    private(set) var hasScreenRecording = false
    private(set) var globeKeyIsQuiet = false

    @ObservationIgnored private var resolved = Config()
    @ObservationIgnored private var slider: SliderSession?
    /// The microphone switched on by hold to talk.
    @ObservationIgnored private var talkingDevice: AudioObjectID?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var resumeTimer: Timer?

    private struct SliderSession {
        var binding: SliderBinding
        var raw: Double
        var applied: Float
        var display: BrightnessController.Target?
        var steps = 0   // net undo and redo steps
    }

    private init() {
        (config, problem) = ConfigStore.load()
        refresh()
    }

    // MARK: Lifecycle

    func start() {
        frontApp = NSWorkspace.shared.frontmostApplication
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                self.frontApp = app
                self.applyToEngine()
            }
        }
        AudioController.onDefaultDeviceChange { MainActor.assumeIsolated { self.refresh() } }
        // Other apps can mute the microphone too, and a wrong icon could make someone think they aren't heard.
        AudioController.onMicrophoneChange {
            MainActor.assumeIsolated {
                let muted = AudioController.isMuted(.input) ?? false
                if self.micMuted != muted { self.micMuted = muted }
            }
        }
        TouchEngine.shared.onEvent = { event in MainActor.assumeIsolated { self.handle(event) } }
        TouchEngine.shared.onTouches = { touches, surface in
            MainActor.assumeIsolated { TouchMonitor.shared.update(touches, surface) }
        }
        applyToEngine()
        TouchEngine.shared.start()
        ScreenshotController.shared.clear()   // left over if the app was force quit
        if !TouchEngine.shared.isAvailable {
            problem = "This version of macOS doesn’t provide the trackpad data this app needs, so gestures are off."
        }
    }

    func stop() {
        endTalking()
        TouchEngine.shared.stop()
        ScreenshotController.shared.clear()
        if saveTask != nil { save() }
    }

    #if DEBUG
    /// Sample values for the README pictures, so they don't show this Mac's own state.
    func stage() {
        staged = true
        (volume, brightness, keyboardLight, micMuted) = (0.62, 0.8, 0.35, false)
        (hasAccessibility, hasScreenRecording, globeKeyIsQuiet, hasTrackpad) = (true, true, true, true)
    }
    @ObservationIgnored private var staged = false
    #endif

    func refresh() {
        #if DEBUG
        if staged { return }
        #endif
        volume = AudioController.volume()
        micMuted = AudioController.isMuted(.input) ?? false
        brightness = BrightnessController.target(allowDDC: config.externalDisplayDDC).flatMap(BrightnessController.brightness)
        keyboardLight = KeyboardLightController.brightness
        hasTrackpad = !isActive || TouchEngine.shared.surface != nil
        refreshPermissions()
    }

    func refreshPermissions() {
        #if DEBUG
        if staged { return }
        #endif
        // Assign only on change so polling doesn't redraw the window.
        if hasAccessibility != Permissions.accessibility { hasAccessibility.toggle() }
        if hasScreenRecording != Permissions.screenRecording { hasScreenRecording.toggle() }
        if globeKeyIsQuiet != Permissions.globeKeyIsQuiet { globeKeyIsQuiet.toggle() }
    }

    // MARK: Status

    var isExcluded: Bool { frontApp?.bundleIdentifier.map(config.excludedBundleIDs.contains) ?? false }
    var isActive: Bool { config.enabled && pausedUntil == nil && !isExcluded }

    var status: String {
        if !config.enabled { return "Off" }
        if let pausedUntil { return "Paused until \(pausedUntil.formatted(date: .omitted, time: .shortened))" }
        if !hasTrackpad { return "No trackpad found" }
        let name = frontApp?.localizedName ?? "this app"
        if isExcluded { return "Paused in \(name)" }
        if let id = frontApp?.bundleIdentifier, config.appProfiles[id] != nil { return "Using the \(name) profile" }
        return config.activationModifier == .alwaysOn ? "Always on" : "Hold \(config.activationModifier.title) to use"
    }

    func setEnabled(_ on: Bool) {
        resume()
        config.enabled = on
    }

    func pauseForAnHour() {
        let end = Date().addingTimeInterval(3600)
        pausedUntil = end
        let timer = Timer(fire: end, interval: 0, repeats: false) { _ in MainActor.assumeIsolated { self.resume() } }
        RunLoop.main.add(timer, forMode: .common)
        resumeTimer = timer
        applyToEngine()
    }

    func resume() {
        resumeTimer?.invalidate()
        resumeTimer = nil
        pausedUntil = nil
        applyToEngine()
    }

    private func applyToEngine() {
        resolved = config.resolved(for: frontApp?.bundleIdentifier)
        let (config, active) = (resolved, isActive)
        TouchEngine.shared.update { $0.config = config; $0.active = active }
    }

    // MARK: Saving

    private func saveSoon() {
        saveTask?.cancel()
        saveTask = Task {
            try? await Task.sleep(for: .milliseconds(400))
            if !Task.isCancelled { save() }
        }
    }

    private func save() {
        saveTask = nil
        do { try ConfigStore.save(config) } catch { problem = "Settings couldn’t be saved: \(error.localizedDescription)" }
    }

    func importConfig(from url: URL) {
        do {
            config = try Config(json: Data(contentsOf: url))
            problem = nil
        } catch {
            problem = "“\(url.lastPathComponent)” isn’t a valid settings file, so nothing was changed."
        }
    }

    func exportConfig(to url: URL) {
        do { try config.json().write(to: url, options: .atomic) } catch { problem = "Export failed: \(error.localizedDescription)" }
    }

    /// On by default, but only from Applications (a build folder may vanish), and never again after the user turns it off.
    func turnOnLaunchAtLoginOnce() {
        let key = "didSetLaunchAtLogin"
        guard !UserDefaults.standard.bool(forKey: key), Bundle.main.bundlePath.hasPrefix("/Applications/") else { return }
        launchAtLogin = true
        if SMAppService.mainApp.status == .enabled { UserDefaults.standard.set(true, forKey: key) }
    }

    var launchAtLogin: Bool {
        get { access(keyPath: \.launchAtLogin); return SMAppService.mainApp.status == .enabled }
        set {
            withMutation(keyPath: \.launchAtLogin) {
                do {
                    try newValue ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
                } catch { problem = "Launch at login couldn’t be changed: \(error.localizedDescription)" }
            }
        }
    }

    // MARK: Popover sliders

    func setVolume(_ value: Float) { AudioController.setVolume(value); volume = value }
    func setKeyboardLight(_ value: Float) { KeyboardLightController.setBrightness(value); keyboardLight = value }
    func setBrightness(_ value: Float) {
        guard let target = BrightnessController.target(allowDDC: config.externalDisplayDDC) else { return }
        BrightnessController.setBrightness(value, target)
        brightness = value
    }

    // MARK: Gestures

    private func handle(_ event: GestureEvent) {
        let lesson = Lesson(event)
        // macOS silently drops clicks and keys sent without access, so say why nothing happened.
        if let lesson, lesson.needsAccessibility(resolved), !Permissions.accessibility {
            slider = nil
            return showHUD("hand.raised.fill", "Allow Accessibility in Tapsill’s settings first")
        }
        var worked = true
        defer { if worked, let lesson { lastGesture = (lesson, Date()) } }
        switch event {
        case .slideBegan(let edge): worked = beginSlider(resolved.edge(edge))
        case .dialBegan(let fingers): worked = beginSlider(resolved.dial(fingers))
        case .slideMoved(_, let amount), .dialMoved(_, let amount): moveSlider(amount)
        case .corner(let corner): worked = perform(resolved.corner(corner))
        case .tipTap(let side): worked = perform(resolved.tipTap(side))
        case .talkBegan: worked = beginTalking()
        case .talkEnded: endTalking()
        case .middleClick:
            InputSynthesisController.middleClick()
        case .window(let gesture): worked = WindowController.perform(gesture)
        }
    }

    private func beginTalking() -> Bool {
        guard let device = AudioController.device(.input), let muted = AudioController.isMuted(.input) else {
            showHUD("mic.slash", "This microphone can’t be muted")
            return false
        }
        guard muted else {
            showHUD("mic.fill", "Microphone is already on")
            return false
        }
        guard AudioController.setMuted(false, .input, on: device) else {
            showHUD("exclamationmark.triangle.fill", "Microphone couldn’t be turned on")
            return false
        }
        talkingDevice = device
        micMuted = false
        if config.hapticsEnabled { HapticController.tap() }
        showHUD("mic.fill", "Talking. Lift to mute", stays: true)
        return true
    }

    private func endTalking() {
        // Mutes the microphone that was turned on, even if another one has become the default since.
        guard let device = talkingDevice else { return }
        talkingDevice = nil
        let muted = AudioController.setMuted(true, .input, on: device)
        micMuted = AudioController.isMuted(.input) ?? false
        if config.hapticsEnabled { HapticController.tap() }
        showHUD(muted ? "mic.slash.fill" : "exclamationmark.triangle.fill", muted ? "Microphone muted" : "Microphone couldn’t be muted")
    }

    private func beginSlider(_ binding: SliderBinding) -> Bool {
        slider = nil
        var session = SliderSession(binding: binding, raw: 0, applied: 0)
        var level: Float?
        switch binding.action {
        case .none: return false
        case .zoom, .mediaScrub, .undo: level = 0
        case .pressKeys:
            guard binding.more != nil || binding.less != nil else {
                showHUD(binding.action.symbol, "No shortcut recorded yet")
                return false
            }
            level = 0
        case .systemVolume: level = AudioController.volume()
        case .keyboardBacklight: level = KeyboardLightController.brightness
        case .displayBrightness:
            DDC.shared.invalidate()
            session.display = BrightnessController.target(allowDDC: config.externalDisplayDDC)
            level = session.display.flatMap(BrightnessController.brightness)
        }
        guard let level else {
            showHUD(binding.action.symbol, "\(binding.action.title) isn’t adjustable on this device")
            return false
        }
        session.raw = Double(level)
        session.applied = level
        slider = session
        if binding.action.hasLevel { showHUD(binding.action.symbol, level: level) }
        return true
    }

    private func moveSlider(_ amount: Double) {
        guard var session = slider else { return }
        defer { slider = session }
        let action = session.binding.action

        guard action.hasLevel else {
            session.raw += amount
            let steps = Int(session.raw * 16)
            guard steps != 0 else { return }
            session.raw -= Double(steps) / 16
            if action == .pressKeys, (steps > 0 ? session.binding.more : session.binding.less) == nil { return }   // no click for doing nothing
            for _ in 0..<abs(steps) {
                switch (action, steps > 0) {
                case (.undo, true): InputSynthesisController.command("z", shift: true)
                case (.undo, false): InputSynthesisController.command("z")
                case (.pressKeys, let more): (more ? session.binding.more : session.binding.less).map(InputSynthesisController.press)
                case (.zoom, true): InputSynthesisController.command("=", "+")
                case (.zoom, false): InputSynthesisController.command("-")
                case (_, true): InputSynthesisController.key(124)                     // →
                case (_, false): InputSynthesisController.key(123)                    // ←
                }
            }
            if action == .undo {
                session.steps += steps
                showHUD(steps < 0 ? "arrow.uturn.backward" : "arrow.uturn.forward", ContinuousAction.undoStatus(session.steps))
            }
            if config.hapticsEnabled, [.landmarks, .detents].contains(session.binding.haptic) { HapticController.tap() }
            return
        }

        session.raw = min(max(session.raw + amount, 0), 1)
        let step: Double = config.fineSteps ? 0.01 : 0.0625
        let next = Float(min((session.raw / step).rounded() * step, 1))
        guard next != session.applied else { return }
        switch action {
        case .systemVolume: setVolume(next)
        case .keyboardBacklight: setKeyboardLight(next)
        case .displayBrightness:
            if let display = session.display { BrightnessController.setBrightness(next, display) }
            brightness = next
        default: break
        }
        if config.hapticsEnabled { HapticController.feedback(from: session.applied, to: next, style: session.binding.haptic) }
        session.applied = next
        showHUD(action.symbol, level: next)
    }

    @discardableResult
    func perform(_ action: QuickAction) -> Bool {
        var worked = true
        switch action {
        case .none: return false
        case .toggleMicMute:
            guard let muted = AudioController.toggleMute(.input) else {
                showHUD("mic.slash", "This microphone can’t be muted")
                return false
            }
            micMuted = muted
            showHUD(muted ? "mic.slash.fill" : "mic.fill", muted ? "Microphone muted" : "Microphone on")
        case .toggleAudioMute:
            guard let muted = AudioController.toggleMute(.output) else {
                showHUD("speaker.slash", "This output can’t be muted")
                return false
            }
            showHUD(muted ? "speaker.slash.fill" : "speaker.wave.2.fill", muted ? "Sound muted" : "Sound on")
        case .mediaPlayPause:
            InputSynthesisController.media(.playPause)
            showHUD("playpause.fill", "Play or pause")
        case .mediaNext: InputSynthesisController.media(.next)
        case .mediaPrevious: InputSynthesisController.media(.previous)
        case .screenshotAreaToClipboard: worked = takeScreenshot(selectingArea: true)
        case .screenshotFullToClipboard: worked = takeScreenshot(selectingArea: false)
        case .screenshotText:
            var done = false
            worked = ScreenshotController.shared.captureText {
                self.showHUD("text.viewfinder", "Reading text…", stays: true)
                // macOS prepares its text recognition the first time each version of the app uses it.
                DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
                    if !done { self.showHUD("text.viewfinder", "Getting ready. The first time takes about a minute", stays: true) }
                }
            } finished: { text in
                done = true
                self.showHUD("text.viewfinder", text == nil ? "No text found" : "Text copied")
                if text != nil { self.lastGesture = (.copyText, Date()) }
            }
        case .lockScreen: worked = InputSynthesisController.lockScreen()
        case .previousTab: InputSynthesisController.switchTab(forward: false)
        case .nextTab: InputSynthesisController.switchTab(forward: true)
        case .pressKeys(let combo):
            guard let combo else {
                showHUD("keyboard", "No shortcut recorded yet")
                return false
            }
            InputSynthesisController.press(combo)
        case .openApp(let id):
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) {
                NSWorkspace.shared.openApplication(at: url, configuration: .init())
            } else { worked = false }
        case .runShortcut(let name):
            worked = !name.isEmpty && InputSynthesisController.run("/usr/bin/shortcuts", ["run", name])
        }
        if !worked { showHUD("exclamationmark.triangle.fill", "\(action.title) didn’t work") }
        if config.hapticsEnabled { HapticController.tap() }
        return worked
    }

    private func takeScreenshot(selectingArea: Bool) -> Bool {
        ScreenshotController.shared.capture(selectingArea: selectingArea, collecting: config.collectScreenshots) { outcome in
            let text = switch outcome {
            case .copied: "Screenshot copied"
            case .replacedLast: "Last screenshot replaced. Turn on Collect in the menu to keep several"
            case .collected(1): "1 screenshot in the clipboard"
            case .collected(let count): "\(count) screenshots in the clipboard"
            }
            self.showHUD("photo.on.rectangle", text)
            if case .collected(2...) = outcome { self.lastGesture = (.collect, Date()) }
        }
    }

    private func showHUD(_ symbol: String, _ text: String? = nil, level: Float? = nil, stays: Bool = false) {
        if config.hudEnabled { FloatingHUD.shared.show(symbol: symbol, text: text, level: level, at: config.hudPosition, stays: stays) }
    }
}
