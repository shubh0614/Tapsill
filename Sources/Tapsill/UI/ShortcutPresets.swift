import Foundation
import TrackpadCore

/// The standard macOS shortcuts, to choose from instead of recording.
enum ShortcutPresets {
    struct Preset: Identifiable {
        let name: String
        let combo: KeyCombo
        var id: String { name }
    }

    private enum Key { case typed(String), code(UInt16) }

    /// `system` is the number macOS stores a shortcut under when it can be changed in Keyboard settings.
    private typealias Entry = (name: String, modifiers: Set<KeyCombo.Modifier>, key: Key, system: Int?)

    private static let entries: [(title: String, items: [Entry])] = [
        ("Mac", [
            ("Spotlight", [.command], .code(49), 64),
            ("Mission Control", [.control], .code(126), 32),
            ("Application windows", [.control], .code(125), 33),
            ("Move left a space", [.control], .code(123), 79),
            ("Move right a space", [.control], .code(124), 81),
            ("Show desktop", [], .code(103), 36),
            ("Show or hide the Dock", [.option, .command], .typed("d"), 52),
            ("Emoji and symbols", [.control, .command], .code(49), nil),
            ("Lock screen", [.control, .command], .typed("q"), nil),
            ("Force Quit window", [.option, .command], .code(53), nil),
        ]),
        ("Screenshots", [
            ("Screenshot toolbar", [.shift, .command], .code(23), 184),
            ("Save the screen as a file", [.shift, .command], .code(20), 28),
            ("Save an area as a file", [.shift, .command], .code(21), 30),
        ]),
        ("Editing", [
            ("Copy", [.command], .typed("c"), nil),
            ("Cut", [.command], .typed("x"), nil),
            ("Paste", [.command], .typed("v"), nil),
            ("Paste and match style", [.option, .shift, .command], .typed("v"), nil),
            ("Select all", [.command], .typed("a"), nil),
            ("Undo", [.command], .typed("z"), nil),
            ("Redo", [.shift, .command], .typed("z"), nil),
            ("Find", [.command], .typed("f"), nil),
            ("Bold", [.command], .typed("b"), nil),
            ("Italic", [.command], .typed("i"), nil),
            ("Underline", [.command], .typed("u"), nil),
        ]),
        ("Moving in text", [
            ("Previous word", [.option], .code(123), nil),
            ("Next word", [.option], .code(124), nil),
            ("Start of line", [.command], .code(123), nil),
            ("End of line", [.command], .code(124), nil),
            ("Top of document", [.command], .code(126), nil),
            ("Bottom of document", [.command], .code(125), nil),
            ("Delete the word before", [.option], .code(51), nil),
        ]),
        ("Apps and windows", [
            ("New window", [.command], .typed("n"), nil),
            ("New tab", [.command], .typed("t"), nil),
            ("Close", [.command], .typed("w"), nil),
            ("Minimize", [.command], .typed("m"), nil),
            ("Hide app", [.command], .typed("h"), nil),
            ("Hide other apps", [.option, .command], .typed("h"), nil),
            ("Full screen", [.control, .command], .typed("f"), nil),
            ("App settings", [.command], .typed(","), nil),
            ("Open", [.command], .typed("o"), nil),
            ("Save", [.command], .typed("s"), nil),
            ("Print", [.command], .typed("p"), nil),
            ("Quit app", [.command], .typed("q"), nil),
        ]),
        ("Safari and other browsers", [
            ("Reopen closed tab", [.shift, .command], .typed("t"), nil),
            ("Reload", [.command], .typed("r"), nil),
            ("Back", [.command], .typed("["), nil),
            ("Forward", [.command], .typed("]"), nil),
            ("Address bar", [.command], .typed("l"), nil),
            ("Zoom in", [.command], .typed("="), nil),
            ("Zoom out", [.command], .typed("-"), nil),
            ("Actual size", [.command], .typed("0"), nil),
        ]),
        ("Finder", [
            ("Quick Look", [], .code(49), nil),
            ("New folder", [.shift, .command], .typed("n"), nil),
            ("Get Info", [.command], .typed("i"), nil),
            ("Duplicate", [.command], .typed("d"), nil),
            ("Move to Trash", [.command], .code(51), nil),
            ("Go to folder", [.shift, .command], .typed("g"), nil),
            ("Show hidden files", [.shift, .command], .typed("."), nil),
        ]),
    ]

    /// Leaves out shortcuts that are switched off, or that this keyboard layout can't type.
    static func sections(system: [String: Any] = UserDefaults(suiteName: "com.apple.symbolichotkeys")?.dictionary(forKey: "AppleSymbolicHotKeys") ?? [:])
        -> [(title: String, presets: [Preset])] {
        entries.map { section in
            (section.title, section.items.compactMap { item in
                standard(item).flatMap { changed($0, item.system.flatMap { system[String($0)] as? [String: Any] }) }.map { Preset(name: item.name, combo: $0) }
            })
        }
    }

    private static func standard(_ entry: Entry) -> KeyCombo? {
        switch entry.key {
        case .code(let code):
            let digits: [UInt16: String] = [20: "3", 21: "4", 23: "5"]
            return KeyCombo(entry.modifiers, code: code, name: KeyCombo.names[code] ?? digits[code] ?? "Key \(code)")
        case .typed(let character):
            return KeyboardLayout.keyCode(for: character).map { KeyCombo(entry.modifiers, code: $0, name: character.uppercased()) }
        }
    }

    /// Applies what the user set in Keyboard settings. `saved` holds a character, a key code and modifier flags.
    private static func changed(_ combo: KeyCombo, _ saved: [String: Any]?) -> KeyCombo? {
        guard let saved else { return combo }
        guard saved["enabled"] as? Bool != false else { return nil }
        guard let numbers = (saved["value"] as? [String: Any])?["parameters"] as? [Int], numbers.count == 3 else { return combo }
        guard let code = UInt16(exactly: numbers[1]), code < 128 else { return nil }   // 65535 means no key
        let flags: [(Int, KeyCombo.Modifier)] = [(1 << 17, .shift), (1 << 18, .control), (1 << 19, .option), (1 << 20, .command)]
        let typed = UnicodeScalar(UInt32(clamping: numbers[0])).flatMap { (33...126).contains($0.value) ? String($0).uppercased() : nil }
        return KeyCombo(Set(flags.filter { numbers[2] & $0.0 != 0 }.map(\.1)), code: code,
                        name: KeyCombo.names[code] ?? (code == combo.code ? combo.name : typed ?? "Key \(code)"))
    }
}
