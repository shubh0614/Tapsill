import Carbon.HIToolbox

enum KeyboardLayout {
    /// The key that types `character` with ⌘ held, or nil if this layout has no such key.
    static func keyCode(for character: String,
                        in source: TISInputSource = TISCopyCurrentASCIICapableKeyboardLayoutInputSource().takeRetainedValue()) -> CGKeyCode? {
        guard let property = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return nil }
        let data = Unmanaged<CFData>.fromOpaque(property).takeUnretainedValue() as Data
        return data.withUnsafeBytes { bytes in
            let layout = bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress!
            return (0..<CGKeyCode(128)).first { code in
                // Skip the numeric keypad: apps don't all accept it for shortcuts.
                guard !(65...92).contains(code) else { return false }
                var deadKeys: UInt32 = 0, length = 0
                var typed = [UniChar](repeating: 0, count: 4)
                let status = UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown), UInt32(cmdKey >> 8), UInt32(LMGetKbdType()),
                                            OptionBits(kUCKeyTranslateNoDeadKeysMask), &deadKeys, 4, &length, &typed)
                return status == noErr && String(utf16CodeUnits: typed, count: length) == character
            }
        }
    }
}
