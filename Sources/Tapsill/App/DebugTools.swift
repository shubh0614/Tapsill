#if DEBUG
import Carbon.HIToolbox
import ImageIO
import SwiftUI
import TrackpadCore
import UniformTypeIdentifiers

/// Development checks: `--probe` reads each control and writes the same value back; `--snapshot <folder>` renders the UI to PNGs;
/// `--idle` measures CPU use around the tutorial; `--readme <folder>` makes the pictures used in README.md.
@MainActor
enum DebugTools {
    static func runIfRequested() -> Bool {
        let arguments = CommandLine.arguments
        if arguments.contains("--probe") {
            probe()
        } else if arguments.contains("--idle") {
            DispatchQueue.main.async { idle(); exit(0) }
            return true
        } else if let index = arguments.firstIndex(of: "--snapshot"), arguments.count > index + 1 {
            snapshot(to: URL(fileURLWithPath: arguments[index + 1]))
        } else if let index = arguments.firstIndex(of: "--readme"), arguments.count > index + 1 {
            readme(to: URL(fileURLWithPath: arguments[index + 1]))
        } else { return false }
        exit(0)
    }

    /// CPU use with the tutorial open, hidden and closed. Only the first may cost anything.
    private static func idle() {
        func pump(_ seconds: Double) {
            let end = Date().addingTimeInterval(seconds)
            while Date() < end {
                autoreleasepool {
                    if let event = NSApp.nextEvent(matching: .any, until: min(end, Date().addingTimeInterval(0.1)), inMode: .default, dequeue: true) { NSApp.sendEvent(event) }
                }
            }
        }
        func measure(_ label: String) {
            pump(1.5)
            let start = clock()
            pump(3)
            print(label, String(format: "%.1f%% CPU, %.0f MB", Double(clock() - start) / Double(CLOCKS_PER_SEC) / 3 * 100, memory()))
        }
        let settings = { NSApp.windows.first { $0.toolbarStyle == .preference && $0.isVisible } }
        measure("never opened")
        PreferencesWindow.show(.tutorial)
        measure("open")
        settings()?.miniaturize(nil)
        measure("minimized")
        settings()?.deminiaturize(nil)
        NSApp.hide(nil)
        measure("hidden")
        PreferencesWindow.show(.tutorial)
        measure("open again")
        settings()?.close()
        measure("closed")
        PreferencesWindow.show(.tutorial)
        settings()?.close()
        PreferencesWindow.show(.map)
        print("reopened at once, still has content", settings()?.contentViewController != nil)
        settings()?.close()
        measure("closed again")
        let contents = NSHashTable<NSViewController>.weakObjects()
        for round in 1...4 {
            for _ in 1...5 {
                autoreleasepool { PreferencesWindow.show(round % 2 == 0 ? .map : .tutorial) }
                autoreleasepool { if let content = settings()?.contentViewController { contents.add(content) } }
                pump(0.3)
                autoreleasepool { settings()?.close() }
                pump(0.1)
            }
            print("after \(round * 5) more openings", String(format: "%.0f MB", memory()),
                  "contents held", contents.allObjects.count)
        }
    }

    /// Megabytes, as Activity Monitor counts them.
    private static func memory() -> Double {
        var info = task_vm_info_data_t(), count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / 4)
        _ = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count) }
        }
        return Double(info.phys_footprint) / 1e6
    }

    private static func probe() {
        let all = TISCreateInputSourceList(nil, true).takeRetainedValue() as! [TISInputSource]
        for name in ["US", "ABC-India", "French", "German", "Dvorak"] {
            let source = all.first {
                TISGetInputSourceProperty($0, kTISPropertyInputSourceID).map { Unmanaged<CFString>.fromOpaque($0).takeUnretainedValue() as String } == "com.apple.keylayout.\(name)"
            }
            guard let source else { print(name, "not found"); continue }
            print(name, ["w", "[", "]", "=", "+", "-"].map { "\($0):\(KeyboardLayout.keyCode(for: $0, in: source).map(String.init) ?? "none")" }.joined(separator: " "))
        }
        // Several images on a private clipboard, read back the way other apps do.
        let board = NSPasteboard(name: .init("com.tapsill.check"))
        let samples = sampleImages()
        ScreenshotController.write(samples, to: board)
        print("clipboard items", board.pasteboardItems?.count ?? 0, "images", board.readObjects(forClasses: [NSImage.self])?.count ?? 0,
              "files", board.readObjects(forClasses: [NSURL.self])?.count ?? 0)
        // Kept screenshots: single ones replace the clipboard but stay, collected ones join, and the oldest make room.
        let kept = ScreenshotController(pasteboard: board)
        func add(_ count: Int, collecting: Bool) {
            for _ in 0..<count {
                let file = FileManager.default.temporaryDirectory.appending(path: "tapsill-kept-\(UUID().uuidString).png")
                try! FileManager.default.copyItem(at: samples[0], to: file)
                kept.add(.init(file)!, collecting: collecting)
            }
        }
        func expect(_ shots: Int, inClipboard: Int) {
            precondition(kept.shots.count == shots && board.pasteboardItems?.count == inClipboard && kept.inClipboard.count == inClipboard,
                         "kept \(kept.shots.count), clipboard \(board.pasteboardItems?.count ?? 0)")
        }
        add(2, collecting: false); expect(2, inClipboard: 1)
        add(2, collecting: true); expect(4, inClipboard: 2)
        kept.copyAll(); expect(4, inClipboard: 4)
        add(1, collecting: true); expect(5, inClipboard: 5)
        kept.endSet(); add(1, collecting: true); expect(6, inClipboard: 1)
        add(22, collecting: true); expect(20, inClipboard: 20)
        precondition(kept.shots.allSatisfy { FileManager.default.fileExists(atPath: $0.id.path) })
        add(1, collecting: false); expect(20, inClipboard: 1)
        kept.copy([kept.shots[3].id]); kept.checkClipboard()
        precondition(kept.inClipboard == [kept.shots[3].id])
        board.clearContents(); kept.checkClipboard()   // another app copies something
        precondition(kept.inClipboard.isEmpty)
        for shot in kept.shots { try? FileManager.default.removeItem(at: shot.id) }
        clickScreenshots()
        print("kept screenshots ok, full screen", ScreenshotController.pointerDisplay())
        board.releaseGlobally()
        // Text recognition on a drawn sample.
        let sample = FileManager.default.temporaryDirectory.appending(path: "tapsill-text.png")
        let drawn = NSImage(size: NSSize(width: 520, height: 120), flipped: false) { rect in
            NSColor.white.setFill(); rect.fill()
            ("Meeting moved to 4:30 PM\nInvoice total: $1,284.50" as NSString)
                .draw(at: NSPoint(x: 20, y: 20), withAttributes: [.font: NSFont.systemFont(ofSize: 28), .foregroundColor: NSColor.black])
            return true
        }
        try? NSBitmapImageRep(data: drawn.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: sample)
        let memoryBefore = memory()
        var recognized: String??
        Task.detached { let text = await ScreenshotController.text(in: sample); await MainActor.run { recognized = text } }
        let deadline = Date().addingTimeInterval(90)   // the first run prepares the recognizer
        while recognized == nil, Date() < deadline { RunLoop.main.run(until: Date().addingTimeInterval(0.1)) }
        print("text", (recognized ?? nil)?.debugDescription ?? "none", String(format: "memory %.0f → %.0f MB", memoryBefore, memory()))
        // Interrupt the HUD at several points of its fade; it must be fully visible again each time.
        for interrupt in [0.82, 0.9, 0.98, 1.0, 1.02] {
            FloatingHUD.shared.show(symbol: "sun.max.fill", text: nil, level: 0.4, at: .bottom)
            RunLoop.main.run(until: Date().addingTimeInterval(interrupt))
            FloatingHUD.shared.show(symbol: "sun.max.fill", text: nil, level: 0.6, at: .bottom)
            RunLoop.main.run(until: Date().addingTimeInterval(0.4))
            let panel = NSApp.windows.first { $0 is NSPanel && $0.ignoresMouseEvents }
            print("HUD interrupted at \(interrupt) s: visible", panel?.isVisible as Any, "alpha", panel?.alphaValue as Any)
            RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        }
        let volume = AudioController.volume()
        let muted = AudioController.isMuted(.output) == true   // writing a level would unmute
        print("volume", volume as Any, "write", muted ? "skipped" : volume.map { AudioController.setVolume($0) } as Any)
        print("output muted", AudioController.isMuted(.output) as Any, "mic muted", AudioController.isMuted(.input) as Any)
        let began = clock()
        for _ in 0..<20 { _ = ShortcutPresets.sections() }
        print("preset list takes", String(format: "%.1f ms", Double(clock() - began) / Double(CLOCKS_PER_SEC) / 20 * 1000))
        for section in ShortcutPresets.sections() { print("presets", section.title + ":", section.presets.map { "\($0.name) \($0.combo.title)" }.joined(separator: ", ")) }
        let custom = ShortcutPresets.sections(system: ["64": ["enabled": false], "32": ["enabled": true, "value": ["parameters": [109, 46, 1 << 19 | 1 << 20]]],
                                                       "36": ["enabled": true, "value": ["parameters": [65535, 65535, 0]]], "79": ["enabled": true]])[0].presets
        print("presets after changes in Keyboard settings:", custom.prefix(4).map { "\($0.name) \($0.combo.title)" })
        // Record ⇧⌘K the way a user would, then check Escape cancels.
        var recorded: [String] = []
        for (code, flags) in [(40, [.command, .shift]), (53, []), (124, .control), (71, [])] as [(UInt16, NSEvent.ModifierFlags)] {
            ShortcutRecorder.shared.start(UUID()) { recorded.append($0.title) }
            NSApp.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: flags, timestamp: 0, windowNumber: 0, context: nil,
                                             characters: "", charactersIgnoringModifiers: "", isARepeat: false, keyCode: code)!)
        }
        print("shortcuts recorded", recorded, "still listening", ShortcutRecorder.shared.field != nil)
        var notices = 0
        AudioController.onMicrophoneChange { notices += 1 }
        if let microphone = AudioController.device(.input), let muted = AudioController.isMuted(.input) {
            let changed = AudioController.setMuted(!muted, .input, on: microphone), after = AudioController.isMuted(.input)
            let restored = AudioController.setMuted(muted, .input, on: microphone)
            print("microphone mute works", changed && after == !muted, "restored", restored && AudioController.isMuted(.input) == muted)
            RunLoop.main.run(until: Date().addingTimeInterval(0.5))
            print("microphone changes noticed", notices)
        }
        let target = BrightnessController.target(allowDDC: true)
        let brightness = target.flatMap(BrightnessController.brightness)
        print("display", target as Any, brightness as Any, "write", brightness.map { BrightnessController.setBrightness($0, target!) } as Any)
        let light = KeyboardLightController.brightness
        print("keyboard light", light as Any, "write", light.map { KeyboardLightController.setBrightness($0) } as Any)
        print("accessibility", Permissions.accessibility, "screen recording", Permissions.screenRecording, "globe quiet", Permissions.globeKeyIsQuiet)
        print("modifier flags", CGEventSource.flagsState(.combinedSessionState).rawValue,
              "seconds since key", CGEventSource.secondsSinceLastEventType(.hidSystemState, eventType: .keyDown))
        TouchEngine.shared.update { $0.active = true }
        TouchEngine.shared.start()
        print("frame cost (µs)", TouchEngine.shared.measureFrameCost(frames: 200_000))
        print("trackpad", TouchEngine.shared.surface as Any)
        var frames = 0
        TouchEngine.shared.onTouches = { touches, _ in
            frames += 1
            if frames % 20 == 1 { print("touches", touches) }
        }
        TouchEngine.shared.update { $0.reportTouches = true }
        RunLoop.main.run(until: Date().addingTimeInterval(4))
        print("frames in 4 s", frames)
        TouchEngine.shared.update { $0.reportTouches = false; $0.active = false }
        print("feed closed when not needed", TouchEngine.shared.surface == nil)
        TouchEngine.shared.stop()
    }

    /// Clicks the real buttons in the Screenshots tab and the menu, and compares the clipboard with the ticks.
    private static func clickScreenshots() {
        let shared = ScreenshotController.shared, board = NSPasteboard(name: .init("com.tapsill.clicks"))
        shared.stage(sampleImages())
        let files = shared.shots.map(\.id)   // oldest first; shown newest first
        func check(_ step: String, _ expected: [Int]) {
            let pasted = (board.pasteboardItems ?? []).compactMap { $0.string(forType: .fileURL) }
            precondition(pasted == expected.map { files[$0].absoluteString } && shared.inClipboard == Set(expected.map { files[$0] }),
                         "\(step): pasted \(pasted), ticked \(shared.inClipboard)")
            precondition((board.pasteboardItems ?? []).allSatisfy { $0.data(forType: .png).flatMap(NSImage.init(data:)) != nil }, step)
            print("click ok:", step)
        }
        func open(_ view: some View) -> (CGFloat, CGFloat, NSEvent.ModifierFlags) -> Void {
            let host = NSHostingView(rootView: view.environment(AppState.shared))
            let window = ActiveWindow(contentRect: .init(origin: .init(x: -5000, y: -5000), size: host.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
            window.isReleasedWhenClosed = false
            window.contentView = host
            window.orderFrontRegardless()
            RunLoop.main.run(until: Date().addingTimeInterval(0.5))
            return { x, y, flags in
                for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
                    NSApp.postEvent(NSEvent.mouseEvent(with: type, location: NSPoint(x: x, y: host.bounds.height - y), modifierFlags: flags, timestamp: ProcessInfo.processInfo.systemUptime,
                                                       windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!, atStart: false)
                }
                let end = Date().addingTimeInterval(0.4)
                while Date() < end {
                    if let event = NSApp.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) { NSApp.sendEvent(event) }
                }
            }
        }
        let tab = open(ScreenshotsTab().frame(width: PreferencesWindow.size.width, height: PreferencesWindow.size.height))
        tab(156, 105, []); check("tab, newest", [2])
        tab(444, 105, []); check("tab, another replaces it", [1])
        tab(156, 311, .command); check("tab, ⌘ adds", [0, 1])
        tab(156, 105, .shift); check("tab, ⇧ adds", [0, 1, 2])
        tab(444, 105, .command); check("tab, ⌘ removes", [0, 2])
        tab(156, 105, []); check("tab, plain click starts over", [2])
        tab(156, 105, .command); check("tab, removing the last empties", [])
        tab(490, 618, []); check("tab, Copy All", [0, 1, 2])
        board.clearContents(); board.setString("other", forType: .string)
        RunLoop.main.run(until: Date().addingTimeInterval(0.8))
        precondition(shared.inClipboard.isEmpty, "tick stayed after another app copied")
        tab(444, 105, .command); check("tab, ⌘ after another app copied", [1])
        let menu = open(MenuBarView())
        let height = NSHostingView(rootView: MenuBarView().environment(AppState.shared)).fittingSize.height
        menu(48, height - 111, []); check("menu, newest", [2])
        menu(196, height - 111, .command); check("menu, ⌘ adds", [0, 2])
        shared.stage([])
        board.releaseGlobally()
    }

    private static func sampleImages() -> [URL] {
        [NSColor.systemOrange, .systemTeal, .systemIndigo].enumerated().map { index, color in
            let image = NSImage(size: NSSize(width: 330, height: 220), flipped: false) { rect in
                NSColor.white.setFill(); rect.fill()
                color.setFill(); NSRect(x: 0, y: 170, width: 330, height: 50).fill()
                NSColor.lightGray.setFill()
                for line in 0..<3 { NSRect(x: 24, y: 130 - line * 36, width: 280 - line * 60, height: 14).fill() }
                return true
            }
            let url = FileManager.default.temporaryDirectory.appending(path: "tapsill-sample-\(index).png")
            try? NSBitmapImageRep(data: image.tiffRepresentation!)!.representation(using: .png, properties: [:])!.write(to: url)
            return url
        }
    }

    /// Draws as if it were in use, so that controls keep their color.
    private final class ActiveWindow: NSWindow {
        override var isKeyWindow: Bool { true }
        override var isMainWindow: Bool { true }
    }

    private static func readme(to folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let state = AppState.shared
        state.stage()
        NSApp.appearance = NSAppearance(named: .darkAqua)

        var config = Config()
        config.gestures.rotaryDials = true
        config.gestures.windowSnapping = true
        let lessons: [(String, Lesson)] = [
            ("volume", .edge(.right)), ("brightness", .edge(.left)), ("keyboard-light", .edge(.top)), ("undo", .edge(.bottom)),
            ("mute-mic", .corner(.topLeft)), ("talk", .talk), ("screenshot", .corner(.bottomRight)), ("middle-click", .middleClick),
            ("next-tab", .tipTap(.right)), ("dial", .dial(2)), ("window-left", .window(.left)), ("window-close", .window(.pinchIn)),
            ("collect", .collect), ("copy-text", .copyText), ("shortcut", .shortcuts),
        ]
        for (name, lesson) in lessons {
            let frames = 60, url = folder.appending(path: "\(name).gif")
            guard let gif = CGImageDestinationCreateWithURL(url as CFURL, UTType.gif.identifier as CFString, frames, nil) else { continue }
            CGImageDestinationSetProperties(gif, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFLoopCount: 0]] as CFDictionary)
            for frame in 0..<frames {
                let view = LessonDemo(lesson: lesson, config: config, progress: Double(frame) / Double(frames))
                    .frame(width: 340).padding(18).background(Color(white: 0.12)).environment(\.colorScheme, .dark)
                let renderer = ImageRenderer(content: view)
                renderer.scale = 1.5
                if let image = renderer.cgImage {
                    CGImageDestinationAddImage(gif, image, [kCGImagePropertyGIFDictionary: [kCGImagePropertyGIFDelayTime: 0.06]] as CFDictionary)
                }
            }
            CGImageDestinationFinalize(gif)
        }

        ScreenshotController.shared.stage(sampleImages())
        ScreenshotController.shared.stageCopied(2)
        let tabs = PreferencesWindow.makeTabs()
        let window = ActiveWindow(contentViewController: tabs)
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.toolbarStyle = .preference
        window.setContentSize(PreferencesWindow.size)
        window.setFrameOrigin(NSPoint(x: -5000, y: -5000))
        window.orderFrontRegardless()
        for (index, tab) in PreferencesWindow.Tab.allCases.enumerated() where [.map, .gestures, .screenshots, .tutorial].contains(tab) {
            tabs.selectedTabViewItemIndex = index
            RunLoop.main.run(until: Date().addingTimeInterval(1))
            if let frame = window.contentView?.superview { save(frame, folder.appending(path: "settings-\(tab).png")) }
        }
        // Browser zoom, as an example of a shortcut for each direction.
        let main = state.config
        state.config.edges[.right]!.action = .pressKeys
        state.config.edges[.right]!.more = KeyCombo([.command], code: 24, name: "=")
        state.config.edges[.right]!.less = KeyCombo([.command], code: 27, name: "-")
        tabs.selectedTabViewItemIndex = 0
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        if let frame = window.contentView?.superview { save(frame, folder.appending(path: "settings-shortcuts.png")) }
        state.config = main
        window.orderOut(nil)

        let panel = Color(nsColor: .windowBackgroundColor)
        for (name, view) in [("menu", AnyView(MenuBarView().environment(state).background(panel, in: RoundedRectangle(cornerRadius: 12)))),
                             ("menu-collect", AnyView(MenuBarView().environment(state).background(panel, in: RoundedRectangle(cornerRadius: 12)))),
                             ("indicator", AnyView(HUDRow(content: .init(symbol: "speaker.wave.2.fill", level: 0.62)).background(panel, in: Capsule())))] {
            state.config.collectScreenshots = name == "menu-collect"
            ScreenshotController.shared.stage(name == "menu-collect" ? sampleImages() : [])
            let host = NSHostingView(rootView: view)
            let window = ActiveWindow(contentRect: .init(origin: .init(x: -5000, y: -5000), size: host.fittingSize), styleMask: .borderless, backing: .buffered, defer: false)
            window.isOpaque = false
            window.backgroundColor = .clear
            window.contentView = host
            window.orderFrontRegardless()
            RunLoop.main.run(until: Date().addingTimeInterval(0.5))
            save(host, folder.appending(path: "\(name).png"))
        }
    }

    private static func save(_ view: NSView, _ url: URL) {
        guard let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
        view.cacheDisplay(in: view.bounds, to: bitmap)
        try? bitmap.representation(using: .png, properties: [:])?.write(to: url)
    }

    private static func snapshot(to folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let state = AppState.shared
        PreferencesWindow.show(.general)
        RunLoop.main.run(until: Date().addingTimeInterval(1))
        for window in NSApp.windows {
            print(type(of: window), window.title, window.frame, "visible", window.occlusionState.contains(.visible))
            guard window.isKeyWindow || window.title != "", let frame = window.contentView?.superview,
                  let bitmap = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) else { continue }
            frame.cacheDisplay(in: frame.bounds, to: bitmap)
            try? bitmap.representation(using: .png, properties: [:])?.write(to: folder.appending(path: "window.png"))
        }
        render(Image(nsImage: MenuBarIcon.image).resizable().frame(width: 144, height: 144), folder.appending(path: "menubar-large.png"))
        render(Image(nsImage: MenuBarIcon.image).padding(6), folder.appending(path: "menubar.png"))
        for (name, lesson, progress) in [("edge", Lesson.edge(.right), 0.5), ("edge-top", .edge(.top), 0.5), ("corner", .corner(.bottomRight), 0.45),
                                         ("middle", .middleClick, 0.45), ("tiptap", .tipTap(.right), 0.48), ("dial", .dial(2), 0.6),
                                         ("dial3", .dial(3), 0.6), ("window", .window(.left), 0.8), ("pinch", .window(.pinchIn), 0.6), ("key", .key, 0.75)] {
            render(LessonDemo(lesson: lesson, config: state.config, progress: progress).frame(width: 360).padding(12), folder.appending(path: "lesson-\(name).png"))
        }
        for (name, lesson) in [("edge", Lesson.edge(.right)), ("off", .window(.left)), ("none", .edge(.bottom)), ("access", .middleClick)] {
            render(TutorialTab(selection: lesson).environment(state).frame(width: PreferencesWindow.size.width, height: PreferencesWindow.size.height)
                .background(.background), folder.appending(path: "tutorial-\(name).png"))
        }
        state.stage()   // never saved
        let combo = KeyCombo([.command, .shift], code: 40, name: "K")
        state.config.edges[.right]!.action = .pressKeys
        state.config.edges[.right]!.more = combo
        state.config.corners[.topLeft] = .pressKeys(combo)
        state.config.gestures.tipTapTabSwitch = true
        state.config.tipTaps = [.left: .pressKeys(combo), .right: .pressKeys(nil)]
        for tab in [PreferencesWindow.Tab.map, .gestures] {
            render(tab.view.environment(state).frame(width: PreferencesWindow.size.width, height: PreferencesWindow.size.height).background(.background),
                   folder.appending(path: "keys-\(tab.rawValue).png"))
        }
        for (name, lesson) in [("edge", Lesson.edge(.right)), ("corner", .corner(.topLeft)), ("collect", .collect), ("text", .copyText), ("own", .shortcuts)] {
            render(TutorialTab(selection: lesson).environment(state).frame(width: PreferencesWindow.size.width, height: PreferencesWindow.size.height)
                .background(.background), folder.appending(path: "keys-tutorial-\(name).png"))
        }
        state.config.activationModifier = .alwaysOn
        render(MapTab().environment(state).frame(width: PreferencesWindow.size.width, height: PreferencesWindow.size.height).background(.background),
               folder.appending(path: "keys-always-on.png"))
        state.config = Config()
        render(ScreenshotsTab().environment(state).frame(width: PreferencesWindow.size.width, height: PreferencesWindow.size.height)
            .background(.background), folder.appending(path: "screenshots-empty.png"))
        ScreenshotController.shared.stage(sampleImages())
        ScreenshotController.shared.stageCopied(2)
        for (name, look) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
            NSApp.appearance = NSAppearance(named: look)
            for tab in PreferencesWindow.Tab.allCases {
                render(tab.view.environment(state).frame(width: PreferencesWindow.size.width, height: PreferencesWindow.size.height),
                       folder.appending(path: "\(tab.rawValue)-\(name).png"))
            }
            render(MenuBarView().environment(state), folder.appending(path: "popover-\(name).png"))
            render(HUDView(content: .init(symbol: "speaker.wave.2.fill", text: nil, level: 0.62)), folder.appending(path: "hud-level-\(name).png"))
            render(HUDView(content: .init(symbol: "mic.slash.fill", text: "Microphone muted", level: nil)), folder.appending(path: "hud-text-\(name).png"))
        }
    }

    private static func render(_ view: some View, _ url: URL) {
        let host = NSHostingView(rootView: view)
        let window = NSWindow(contentRect: .init(origin: .init(x: -5000, y: -5000), size: host.fittingSize), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = host
        window.orderFrontRegardless()
        RunLoop.main.run(until: Date().addingTimeInterval(0.4))
        save(host, url)
        window.orderOut(nil)
    }
}
#endif
