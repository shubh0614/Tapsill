import AppKit
import TrackpadCore

enum InputSynthesisController {
    enum MediaKey: Int { case playPause = 16, next = 17, previous = 18 }   // NX_KEYTYPE_*

    /// Keeps the modifiers sent here out of the keyboard state that TouchEngine reads to see whether the activation key is held.
    private static let source = CGEventSource(stateID: .privateState)

    static func middleClick() {
        guard let position = CGEvent(source: nil)?.location else { return }
        for type in [CGEventType.otherMouseDown, .otherMouseUp] {
            let event = CGEvent(mouseEventSource: source, mouseType: type, mouseCursorPosition: position, mouseButton: .center)
            event?.flags = []   // the held activation key must not modify the click
            event?.post(tap: .cghidEventTap)
        }
    }

    static func key(_ code: CGKeyCode, _ flags: CGEventFlags = []) {
        for down in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)
            event?.flags = flags
            event?.post(tap: .cghidEventTap)
        }
    }

    static func press(_ combo: KeyCombo) {
        let flags: [KeyCombo.Modifier: CGEventFlags] = [.control: .maskControl, .option: .maskAlternate, .shift: .maskShift, .command: .maskCommand]
        var all = combo.modifiers.reduce(into: CGEventFlags()) { $0.insert(flags[$1]!) }
        // Real arrow and function keys carry these too, and macOS shortcuts such as ⌃→ look for them.
        let arrows: Set<UInt16> = [123, 124, 125, 126]
        let functions: Set<UInt16> = [122, 120, 99, 118, 96, 97, 98, 100, 101, 109, 103, 111, 105, 107, 113, 106, 64, 79, 80, 90, 115, 116, 117, 119, 121]
        if arrows.contains(combo.code) { all.formUnion([.maskSecondaryFn, .maskNumericPad]) }
        if functions.contains(combo.code) { all.insert(.maskSecondaryFn) }
        key(combo.code, all)
    }

    /// Presses ⌘ with the first of these characters that the current keyboard layout has.
    static func command(_ characters: String..., shift: Bool = false) {
        guard let code = characters.lazy.compactMap({ KeyboardLayout.keyCode(for: $0) }).first else { return }
        key(code, shift ? [.maskCommand, .maskShift] : .maskCommand)
    }

    static func switchTab(forward: Bool) {
        if KeyboardLayout.keyCode(for: "[") != nil, KeyboardLayout.keyCode(for: "]") != nil {
            command(forward ? "]" : "[", shift: true)
        } else {
            key(48, forward ? .maskControl : [.maskControl, .maskShift])   // ⌃⇥, for layouts without bracket keys
        }
    }

    static func media(_ key: MediaKey) {
        for state in [0xA, 0xB] {   // down, up
            NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: UInt(state << 8)),
                               timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                               data1: key.rawValue << 16 | state << 8, data2: -1)?
                .cgEvent?.post(tap: .cghidEventTap)
        }
    }

    @discardableResult
    static func run(_ path: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        return (try? process.run()) != nil
    }

    static func lockScreen() -> Bool {
        guard let lock = privateSymbol("login", "SACLockScreenImmediate", as: (@convention(c) () -> Int32).self) else { return false }
        _ = lock()
        return true
    }
}
