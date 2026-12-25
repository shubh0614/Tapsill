import SwiftUI
import TrackpadCore

struct HUDContent: Equatable {
    var symbol: String
    var text: String?
    var level: Float?
}

struct HUDView: View {
    var content: HUDContent

    var body: some View {
        HUDRow(content: content)
            .background(HUDMaterial().clipShape(Capsule()))
            .fixedSize()
    }
}

/// The indicator without its floating material, so the tutorial can show it inside a window.
struct HUDRow: View {
    var content: HUDContent
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: content.symbol)
                .font(.system(size: 17, weight: .medium))
                .frame(width: 26)
            if let level = content.level {
                GeometryReader { space in
                    Capsule().fill(.primary.opacity(0.15))
                        .overlay(alignment: .leading) {
                            Capsule().fill(.primary.opacity(0.85)).frame(width: space.size.width * CGFloat(level))
                        }
                        .clipShape(Capsule())
                }
                .frame(width: 150, height: 6)
                .animation(reduceMotion ? nil : .easeOut(duration: 0.08), value: level)
                Text(Double(level), format: .percent.precision(.fractionLength(0)))
                    .monospacedDigit()
                    .frame(width: 42, alignment: .trailing)
            } else if let text = content.text {
                Text(text)
            }
        }
        .font(.system(size: 13, weight: .medium))
        .padding(.horizontal, 16)
        .frame(height: 44)
    }
}

private struct HUDMaterial: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        view.maskImage = {
            let image = NSImage(size: .init(width: 44, height: 44), flipped: false) { NSBezierPath(ovalIn: $0).fill(); return true }
            image.capInsets = .init(top: 21, left: 21, bottom: 21, right: 21)
            image.resizingMode = .stretch
            return image
        }()
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

@MainActor
final class FloatingHUD {
    static let shared = FloatingHUD()

    private let host = NSHostingView(rootView: HUDView(content: .init(symbol: "minus")))
    private lazy var panel: NSPanel = {
        let panel = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        panel.ignoresMouseEvents = true
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.contentView = host
        return panel
    }()
    private var fade: DispatchWorkItem?

    func show(symbol: String, text: String?, level: Float?, at position: HUDPosition, stays: Bool = false) {
        host.rootView = HUDView(content: .init(symbol: symbol, text: text, level: level))
        let size = host.fittingSize
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let area = screen?.visibleFrame else { return }
        let y = position == .top ? area.maxY - size.height - 16 : area.minY + 64
        let frame = NSRect(x: (area.midX - size.width / 2).rounded(), y: y, width: size.width, height: size.height)
        if panel.frame != frame { panel.setFrame(frame, display: true) }
        // Replaces a fade already under way.
        NSAnimationContext.runAnimationGroup { $0.duration = 0; panel.animator().alphaValue = 1 }
        panel.orderFrontRegardless()

        fade?.cancel()
        if stays { return }
        let work = DispatchWorkItem { [panel] in
            NSAnimationContext.runAnimationGroup {
                $0.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : 0.2
                panel.animator().alphaValue = 0
            } completionHandler: {
                if panel.alphaValue == 0 { panel.orderOut(nil) }
            }
        }
        fade = work
        DispatchQueue.main.asyncAfter(deadline: .now() + ((text?.count ?? 0) > 30 ? 2.5 : 0.8), execute: work)
    }
}
