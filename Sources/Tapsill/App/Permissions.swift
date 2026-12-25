import AppKit

enum Permissions {
    static var accessibility: Bool { AXIsProcessTrusted() }
    static var screenRecording: Bool { CGPreflightScreenCaptureAccess() }
    /// macOS opens the emoji picker (or similar) when 🌐 is pressed alone, unless set to "Do Nothing" (0).
    static var globeKeyIsQuiet: Bool {
        UserDefaults(suiteName: "com.apple.HIToolbox")?.object(forKey: "AppleFnUsageType") as? Int == 0
    }

    static func requestAccessibility() {
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        if !AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary) { open("com.apple.preference.security?Privacy_Accessibility") }
    }

    static func requestScreenRecording() {
        if !CGRequestScreenCaptureAccess() { open("com.apple.preference.security?Privacy_ScreenCapture") }
    }

    static func openKeyboardSettings() { open("com.apple.Keyboard-Settings.extension") }

    private static func open(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:\(pane)")!)
    }
}
