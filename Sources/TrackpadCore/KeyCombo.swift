import Foundation

/// A key with its modifiers, such as ⇧⌘K. Stored as text: "command+shift:40:K" (modifiers, key code, name shown).
public struct KeyCombo: Codable, Hashable, Sendable {
    public enum Modifier: String, CaseIterable, Sendable { case control, option, shift, command }   // the order macOS shows them in

    public var modifiers: Set<Modifier>
    public var code: UInt16
    public var name: String

    public init(_ modifiers: Set<Modifier>, code: UInt16, name: String) {
        self.modifiers = modifiers; self.code = code; self.name = name
    }

    public init?(text: String) {
        let parts = text.split(separator: ":", maxSplits: 2, omittingEmptySubsequences: false)
        guard parts.count == 3, let code = UInt16(parts[1]), code < 128, !parts[2].isEmpty else { return nil }
        let names = parts[0].split(separator: "+"), modifiers = names.compactMap { Modifier(rawValue: String($0)) }
        guard modifiers.count == names.count else { return nil }
        self.init(Set(modifiers), code: code, name: String(parts[2]))
    }

    public var text: String {
        Modifier.allCases.filter(modifiers.contains).map(\.rawValue).joined(separator: "+") + ":\(code):\(name)"
    }

    public init(from decoder: Decoder) throws {
        let text = try decoder.singleValueContainer().decode(String.self)
        guard let combo = KeyCombo(text: text) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Unknown shortcut “\(text)”"))
        }
        self = combo
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(text)
    }
}
