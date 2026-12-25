import SwiftUI
import TrackpadCore

/// Fingers currently on the trackpad, kept apart from AppState so that only the dots redraw.
@MainActor @Observable
final class TouchMonitor {
    static let shared = TouchMonitor()
    private(set) var touches: [Touch] = []
    private(set) var surface = Surface(width: 122, height: 74)

    /// Turning it off clears the dots, or a finger that was down at that moment would stay drawn.
    var isLive = false {
        didSet {
            TouchEngine.shared.update { $0.reportTouches = isLive }
            if !isLive { touches = [] }
        }
    }

    func update(_ touches: [Touch], _ surface: Surface) {
        guard isLive else { return }   // a last frame may still be queued
        self.touches = touches
        if self.surface != surface { self.surface = surface }
    }
}

enum Zone: Hashable { case edge(Edge), corner(Corner), center }

/// The trackpad drawn to scale: zones are exactly as large as they are under the finger.
struct TrackpadMapView: View {
    @Binding var selection: Zone
    let config: Config
    private let monitor = TouchMonitor.shared

    var body: some View {
        GeometryReader { space in
            let size = space.size
            let rim = size.width * config.rimWidthPercent
            let corner = rim * 1.5
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 14).fill(.background)
                RoundedRectangle(cornerRadius: 14).strokeBorder(.separator)

                zone(.center, "Surface", centerSummary, in: CGRect(origin: .zero, size: size).insetBy(dx: corner + 4, dy: corner + 4)) {
                    VStack(spacing: 4) {
                        Text(config.activationModifier == .alwaysOn ? "Always on" : "Hold \(config.activationModifier.title)").font(.title3.weight(.semibold))
                        Text(centerSummary).font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    }
                }
                ForEach(Edge.allCases, id: \.self) { edge in
                    let action = config.edge(edge).action
                    zone(.edge(edge), edge.title, action.title, in: Self.frame(edge, size, rim, corner)) {
                        Image(systemName: action.symbol).foregroundStyle(action == .none ? .tertiary : .primary)
                    }
                }
                ForEach(Corner.allCases, id: \.self) { item in
                    let action = config.corner(item)
                    zone(.corner(item), item.title, action.title, in: Self.frame(item, size, corner)) {
                        Image(systemName: action.symbol).foregroundStyle(action == .none ? .tertiary : .primary)
                    }
                }
                TouchDots(size: size)
            }
        }
        .aspectRatio(monitor.surface.width / monitor.surface.height, contentMode: .fit)
    }

    private var centerSummary: String {
        let g = config.gestures
        let on = [(g.threeFingerMiddleClick, "Middle click"), (g.tipTapTabSwitch, "TipTaps"),
                  (g.rotaryDials, "Dials"), (g.windowSnapping, "Windows")].filter(\.0).map(\.1)
        return on.isEmpty ? "No surface gestures" : on.joined(separator: ", ")
    }

    private func zone(_ zone: Zone, _ name: String, _ action: String, in frame: CGRect, @ViewBuilder label: () -> some View) -> some View {
        let selected = selection == zone
        return Button { selection = zone } label: {
            label()
                .frame(width: frame.width, height: frame.height)
                .contentShape(Rectangle())
        }
        .buttonStyle(ZoneStyle(selected: selected))
        .help("\(name): \(action)")
        .accessibilityLabel(name)
        .accessibilityValue(action)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .offset(x: frame.minX, y: frame.minY)
    }

    static func frame(_ edge: Edge, _ size: CGSize, _ rim: CGFloat, _ corner: CGFloat) -> CGRect {
        let gap: CGFloat = 4
        let long = CGSize(width: size.width - 2 * corner - 2 * gap, height: size.height - 2 * corner - 2 * gap)
        return switch edge {
        case .left: CGRect(x: gap, y: corner + gap, width: rim - gap, height: long.height)
        case .right: CGRect(x: size.width - rim, y: corner + gap, width: rim - gap, height: long.height)
        case .top: CGRect(x: corner + gap, y: gap, width: long.width, height: rim - gap)
        case .bottom: CGRect(x: corner + gap, y: size.height - rim, width: long.width, height: rim - gap)
        }
    }

    static func frame(_ item: Corner, _ size: CGSize, _ corner: CGFloat) -> CGRect {
        let gap: CGFloat = 4, side = corner - gap
        let right = item == .topRight || item == .bottomRight, bottom = item == .bottomLeft || item == .bottomRight
        return CGRect(x: right ? size.width - corner : gap, y: bottom ? size.height - corner : gap, width: side, height: side)
    }
}

private struct ZoneStyle: ButtonStyle {
    var selected: Bool
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: 9)
        configuration.label
            .background(selected ? AnyShapeStyle(Color.accentColor.opacity(0.22))
                        : AnyShapeStyle(.primary.opacity(configuration.isPressed ? 0.14 : hovering ? 0.09 : 0.05)), in: shape)
            .overlay { if selected { shape.strokeBorder(Color.accentColor, lineWidth: 2) } }
            .onHover { hovering = $0 }
    }
}

private struct TouchDots: View {
    let size: CGSize
    private let monitor = TouchMonitor.shared

    var body: some View {
        ForEach(monitor.touches, id: \.id) { touch in
            Circle()
                .fill(Color.accentColor.opacity(0.55))
                .frame(width: 26, height: 26)
                .position(x: touch.x / monitor.surface.width * size.width, y: (1 - touch.y / monitor.surface.height) * size.height)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
