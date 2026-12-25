import AppKit
import TrackpadCore

/// Acts on the window whose title bar is under the pointer.
enum WindowController {
    /// Returns false when the pointer isn't over a title bar.
    static func perform(_ gesture: WindowGesture) -> Bool {
        guard let pointer = CGEvent(source: nil)?.location, let window = window(titleBarAt: pointer) else { return false }
        switch gesture {
        case .down:
            AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
        case .pinchIn:
            close(window)
        case .left, .right, .up:
            guard var frame = usableFrame(at: pointer) else { return false }
            if gesture != .up { frame.size.width /= 2 }
            if gesture == .right { frame.origin.x += frame.width }
            set(window, frame)
        }
        return true
    }

    private static func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private static func window(titleBarAt point: CGPoint) -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.5)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success, let hit else { return nil }
        let window: AXUIElement
        if attribute(hit, kAXRoleAttribute) as? String == kAXWindowRole {
            window = hit
        } else if let parent = attribute(hit, kAXWindowAttribute), CFGetTypeID(parent) == AXUIElementGetTypeID() {
            window = parent as! AXUIElement
        } else {
            return nil
        }
        guard let value = attribute(window, kAXPositionAttribute), CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero
        AXValueGetValue(value as! AXValue, .cgPoint, &origin)
        // Tall enough for a unified toolbar.
        return (0...52).contains(point.y - origin.y) ? window : nil
    }

    /// Visible area of the screen under the pointer, in the top-left coordinates that Accessibility uses.
    private static func usableFrame(at point: CGPoint) -> CGRect? {
        guard let primary = NSScreen.screens.first else { return nil }
        let flip = { (r: CGRect) in CGRect(x: r.minX, y: primary.frame.height - r.maxY, width: r.width, height: r.height) }
        return NSScreen.screens.first { flip($0.frame).contains(point) }.map { flip($0.visibleFrame) }
    }

    private static func set(_ window: AXUIElement, _ frame: CGRect) {
        var origin = frame.origin, size = frame.size
        guard let position = AXValueCreate(.cgPoint, &origin), let extent = AXValueCreate(.cgSize, &size) else { return }
        // Size twice: the first resize is limited by the old position when moving between screens.
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, extent)
        AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, position)
        AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, extent)
    }

    /// Sends ⌘W, but only once that exact window is in front, so nothing else gets closed.
    private static func close(_ window: AXUIElement) {
        var pid: pid_t = 0
        guard AXUIElementGetPid(window, &pid) == .success else { return }
        AXUIElementPerformAction(window, kAXRaiseAction as CFString)
        NSRunningApplication(processIdentifier: pid)?.activate()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            guard NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
                  let focused = attribute(AXUIElementCreateApplication(pid), kAXFocusedWindowAttribute),
                  CFEqual(focused, window) else { return }
            InputSynthesisController.command("w")
        }
    }
}
