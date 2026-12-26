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
        if !AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary) { openUnlessAsked("com.apple.preference.security?Privacy_Accessibility") }
    }

    static func requestScreenRecording() {
        if !CGRequestScreenCaptureAccess() { openUnlessAsked("com.apple.preference.security?Privacy_ScreenCapture") }
    }

    static func openKeyboardSettings() { open("com.apple.Keyboard-Settings.extension") }

    /// The popup from macOS has its own button for Settings, but macOS doesn't always show it again after the first time.
    private static func openUnlessAsked(_ pane: String) {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            let windows = CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[CFString: Any]] ?? []
            let asking = windows.contains {
                ($0[kCGWindowOwnerPID] as? pid_t).flatMap(NSRunningApplication.init(processIdentifier:))?
                    .executableURL?.lastPathComponent == "universalAccessAuthWarn"
            }
            if !asking { open(pane) }
        }
    }

    private static func open(_ pane: String) {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:\(pane)")!)
    }
}
