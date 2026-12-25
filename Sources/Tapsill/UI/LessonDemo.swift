import SwiftUI
import TrackpadCore

/// Draws one moment of a gesture: the trackpad with fingers, the key, and what happens on screen.
/// `progress` runs from 0 to 1: press the key, make the gesture, lift, release the key.
struct LessonDemo: View {
    let lesson: Lesson
    let config: Config
    let progress: Double

    private struct Finger { var x, y: Double; var ripple: Double? }   // unit coordinates, y up; ripple 0–1 after a tap lands

    var body: some View {
        VStack(spacing: 16) {
            trackpad
            HStack(spacing: 16) {
                if config.activationModifier != .alwaysOn, lesson != .copyText { keycap }
                result.frame(maxWidth: .infinity, minHeight: 84)
            }
        }
        .accessibilityHidden(true)   // the steps next to it say the same in words
    }

    /// The most telling moment, for a still picture.
    static func still(_ lesson: Lesson) -> Double {
        switch lesson {
        case .window: 0.7
        case .collect: 0.72
        default: 0.56
        }
    }

    // MARK: Timing

    private var keyDown: Bool { lesson == .key ? progress > 0.5 : lesson == .talk ? (0.08...0.45).contains(progress) : (0.08...0.92).contains(progress) }

    private func phase(_ from: Double, _ to: Double) -> Double {
        let t = min(max((progress - from) / (to - from), 0), 1)
        return t * t * (3 - 2 * t)
    }

    /// 0 → 1 → 0.4, so a slide shows both directions.
    private var sweep: Double { phase(0.25, 0.55) - 0.6 * phase(0.6, 0.78) }
    private var tapDone: Bool { progress > 0.44 }

    /// Three taps, so the set can be seen growing.
    private static let collectTaps = [0.2, 0.42, 0.64]
    private var collected: Int { Self.collectTaps.filter { progress > $0 + 0.05 }.count }

    /// Where a movement starts, so a still frame also shows its direction.
    private var startingFingers: [Finger] {
        switch lesson {
        case .edge, .dial, .window, .copyText: fingers.isEmpty ? [] : LessonDemo(lesson: lesson, config: config, progress: 0.2).fingers
        default: []
        }
    }

    // MARK: Trackpad

    private var fingers: [Finger] {
        let rim = config.rimWidthPercent / 2
        let rimY = rim * TouchMonitor.shared.surface.width / TouchMonitor.shared.surface.height
        let touching = (0.18...0.84).contains(progress)
        let tapping = (0.36...0.46).contains(progress)
        let ripple = progress > 0.36 && progress < 0.62 ? (progress - 0.36) / 0.26 : nil

        switch lesson {
        case .key:
            let angle = progress * 4 * .pi
            return [Finger(x: 0.5 + 0.16 * cos(angle), y: 0.5 + 0.16 * sin(angle))]
        case .edge(let edge):
            guard touching else { return [] }
            // Undo is the direction people came for, so that demo slides back first.
            let backwards = config.edge(edge).inverted != (config.edge(edge).action == .undo)
            let along = 0.25 + 0.5 * (backwards ? 1 - sweep : sweep)
            return switch edge {
            case .left: [Finger(x: rim, y: along)]
            case .right: [Finger(x: 1 - rim, y: along)]
            case .top: [Finger(x: along, y: 1 - rimY)]
            case .bottom: [Finger(x: along, y: rimY)]
            }
        case .corner(let corner):
            guard tapping || ripple != nil else { return [] }
            return [cornerFinger(corner, ripple)]
        case .collect:
            guard let tap = Self.collectTaps.last(where: { progress > $0 }), progress < tap + 0.18 else { return [] }
            return [cornerFinger(shownCorner, (progress - tap) / 0.18)]
        case .copyText:
            guard (0.18...0.62).contains(progress) else { return [] }
            return [Finger(x: 0.3 + 0.4 * phase(0.25, 0.55), y: 0.66 - 0.32 * phase(0.25, 0.55))]
        case .shortcuts:
            return ripple == nil ? [] : [cornerFinger(shownCorner, ripple)]
        case .talk:
            return touching ? [cornerFinger(Lesson.talkCorner(config) ?? .topLeft, nil)] : []
        case .middleClick:
            guard ripple != nil else { return [] }
            return [(0.36, 0.48), (0.5, 0.58), (0.64, 0.5)].map { Finger(x: $0.0, y: $0.1, ripple: ripple) }
        case .tipTap(let side):
            guard touching else { return [] }
            let anchor = Finger(x: 0.5, y: 0.5)
            return ripple == nil ? [anchor] : [anchor, Finger(x: side == .left ? 0.32 : 0.68, y: 0.54, ripple: ripple)]
        case .dial(let count):
            guard touching else { return [] }
            let turn = sweep * 110 * (lesson.slider(config)!.inverted ? 1 : -1)
            return (0..<count).map {
                let angle = (turn + 150 + Double($0) * 360 / Double(count)) * .pi / 180
                return Finger(x: 0.5 + 0.15 * cos(angle), y: 0.5 + 0.247 * sin(angle))
            }
        case .window(let gesture):
            guard touching else { return [] }
            let move = phase(0.3, 0.6)
            switch gesture {
            case .pinchIn: return [-1.0, 1].map { Finger(x: 0.5 + $0 * (0.2 - 0.12 * move), y: 0.5 + $0 * (0.16 - 0.1 * move)) }
            case .left, .right:
                let x = (gesture == .left ? -0.24 : 0.24) * move
                return [Finger(x: 0.45 + x, y: 0.52), Finger(x: 0.57 + x, y: 0.58)]
            case .up, .down:
                let y = (gesture == .up ? 0.3 : -0.3) * move + (gesture == .up ? -0.12 : 0.12)
                return [Finger(x: 0.45, y: 0.46 + y), Finger(x: 0.57, y: 0.52 + y)]
            }
        }
    }

    /// The corner a feature uses, or a likely one if it isn't assigned.
    private var shownCorner: Corner {
        lesson == .shortcuts ? .topRight : Lesson.corner(for: .screenshotAreaToClipboard, config) ?? .bottomRight
    }

    private func cornerFinger(_ corner: Corner, _ ripple: Double?) -> Finger {
        let rim = config.rimWidthPercent * 0.7
        let rimY = rim * TouchMonitor.shared.surface.width / TouchMonitor.shared.surface.height
        let left = corner == .topLeft || corner == .bottomLeft, top = corner == .topLeft || corner == .topRight
        return Finger(x: left ? rim : 1 - rim, y: top ? 1 - rimY : rimY, ripple: ripple)
    }

    private var trackpad: some View {
        GeometryReader { space in
            let size = space.size
            let rim = size.width * config.rimWidthPercent, corner = rim * 1.5
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 12).fill(.background)
                RoundedRectangle(cornerRadius: 12).strokeBorder(.separator)
                ForEach(Edge.allCases, id: \.self) { edge in
                    zone(TrackpadMapView.frame(edge, size, rim, corner), lit: lesson == .edge(edge) || lesson == .key && keyDown)
                }
                ForEach(Corner.allCases, id: \.self) { item in
                    zone(TrackpadMapView.frame(item, size, corner), lit: lesson == .corner(item) || lesson == .talk && item == (Lesson.talkCorner(config) ?? .topLeft) || [.collect, .shortcuts].contains(lesson) && item == shownCorner || lesson == .key && keyDown)
                }
                ForEach(Array(startingFingers.enumerated()), id: \.offset) { _, finger in
                    Circle().strokeBorder(Color.accentColor.opacity(0.7), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        .frame(width: 28)
                        .position(x: finger.x * size.width, y: (1 - finger.y) * size.height)
                }
                ForEach(Array(fingers.enumerated()), id: \.offset) { _, finger in
                    ZStack {
                        if let ripple = finger.ripple {
                            Circle().stroke(Color.accentColor.opacity(1 - ripple), lineWidth: 2).frame(width: 28 + 30 * ripple)
                        }
                        Circle().fill(Color.accentColor.opacity(finger.ripple.map { $0 < 0.4 ? 0.9 : 0.9 * (1 - $0) } ?? 0.9)).frame(width: 28)
                    }
                    .position(x: finger.x * size.width, y: (1 - finger.y) * size.height)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .aspectRatio(TouchMonitor.shared.surface.width / TouchMonitor.shared.surface.height, contentMode: .fit)
    }

    private func zone(_ frame: CGRect, lit: Bool) -> some View {
        RoundedRectangle(cornerRadius: 7)
            .fill(lit ? AnyShapeStyle(Color.accentColor.opacity(0.22)) : AnyShapeStyle(.primary.opacity(0.05)))
            .frame(width: frame.width, height: frame.height)
            .offset(x: frame.minX, y: frame.minY)
    }

    private var keycap: some View {
        Text(config.activationModifier.title)
            .font(.system(size: 13, weight: .medium))
            .multilineTextAlignment(.center)
            .foregroundStyle(keyDown ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
            .padding(8)
            .frame(minWidth: 52, minHeight: 52)
            .background(keyDown ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.primary.opacity(0.08)), in: RoundedRectangle(cornerRadius: 9))
            .scaleEffect(keyDown ? 0.95 : 1)
            .fixedSize()
    }

    // MARK: Result

    @ViewBuilder private var result: some View {
        if case .window(let gesture) = lesson {
            miniScreen(gesture)
        } else if lesson == .collect {
            pictures
        } else if lesson == .copyText {
            page
        } else if lesson == .shortcuts {
            keys
        } else if lesson == .key {
            Text(keyDown ? "Gestures are on" : "Normal trackpad").font(.callout.weight(.medium))
        } else if lesson == .talk {
            let on = (0.28...0.84).contains(progress)
            indicator(HUDContent(symbol: on ? "mic.fill" : "mic.slash.fill", text: on ? "Talking. Lift to mute" : "Microphone muted"), shown: true)
        } else if let slider = lesson.slider(config) {
            if slider.action.hasLevel {
                indicator(HUDContent(symbol: slider.action.symbol, level: Float(0.3 + 0.55 * sweep)), shown: progress > 0.25)
            } else if slider.action == .undo {
                indicator(HUDContent(symbol: slider.action.symbol, text: ContinuousAction.undoStatus(-Int((sweep * 5).rounded()))), shown: sweep > 0.1)
            } else {
                indicator(HUDContent(symbol: slider.action.symbol, text: slider.action.title), shown: progress > 0.25 && slider.action != .none)
            }
        } else {
            indicator(HUDContent(symbol: lesson.symbol(config), text: lesson.title(config)), shown: tapDone && lesson.quickAction(config) != QuickAction.none)
        }
    }

    private var pictures: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                ForEach(0..<3, id: \.self) { index in
                    Image(systemName: "photo.fill").font(.system(size: 18))
                        .foregroundStyle([Color.orange, .teal, .indigo][index])
                        .frame(width: 50, height: 34)
                        .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 5))
                        .opacity(index < collected ? 1 : 0.15)
                }
            }
            Text(collected == 0 ? "Clipboard" : "\(collected) in the clipboard").font(.callout.weight(.medium)).monospacedDigit()
        }
    }

    private var page: some View {
        let drag = phase(0.25, 0.55)
        return VStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Meeting moved")
                Text("to 4:30 PM")
            }
            .font(.system(size: 12, weight: .medium))
            .frame(width: 130, height: 46)
            .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 5))
            .overlay(alignment: .topLeading) {
                Rectangle().fill(Color.accentColor.opacity(0.25)).overlay(Rectangle().strokeBorder(Color.accentColor))
                    .frame(width: 118 * drag, height: 38 * drag).offset(x: 6, y: 4)
                    .opacity(progress > 0.62 ? 0 : 1)
            }
            Label("Text copied", systemImage: "checkmark").font(.callout.weight(.medium)).opacity(progress > 0.62 ? 1 : 0)
        }
    }

    private var keys: some View {
        HStack(spacing: 8) {
            ForEach(["⌘", "T"], id: \.self) { key in
                Text(key).font(.system(size: 16, weight: .medium)).frame(width: 40, height: 40)
                    .background(tapDone && progress < 0.7 ? AnyShapeStyle(Color.accentColor.opacity(0.35)) : AnyShapeStyle(.primary.opacity(0.08)), in: RoundedRectangle(cornerRadius: 8))
            }
            Text("New tab").font(.callout.weight(.medium)).opacity(tapDone ? 1 : 0.3)
        }
    }

    private func indicator(_ content: HUDContent, shown: Bool) -> some View {
        HUDRow(content: content)
            .background(.primary.opacity(0.07), in: Capsule())
            .opacity(shown && progress < 0.96 ? 1 : 0)
    }

    private func miniScreen(_ gesture: WindowGesture) -> some View {
        let screen = CGSize(width: 134, height: 84)
        let start = CGRect(x: 36, y: 20, width: 62, height: 42)
        let end: CGRect = switch gesture {
        case .left: CGRect(x: 0, y: 0, width: 67, height: 84)
        case .right: CGRect(x: 67, y: 0, width: 67, height: 84)
        case .up: CGRect(origin: .zero, size: screen)
        case .down: CGRect(x: 62, y: 80, width: 10, height: 6)
        case .pinchIn: start.insetBy(dx: 8, dy: 6)
        }
        let t = phase(0.56, 0.68)
        let mix = { (a: CGFloat, b: CGFloat) in a + (b - a) * t }
        let frame = CGRect(x: mix(start.minX, end.minX), y: mix(start.minY, end.minY), width: mix(start.width, end.width), height: mix(start.height, end.height))
        return ZStack(alignment: .topLeading) {
            Rectangle().fill(.primary.opacity(0.08))
            VStack(spacing: 0) {
                Rectangle().fill(Color.accentColor).frame(height: min(9, frame.height))
                Rectangle().fill(.background).overlay(.primary.opacity(0.16))
            }
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .frame(width: frame.width, height: frame.height)
            .opacity(gesture == .pinchIn || gesture == .down ? 1 - t : 1)
            .offset(x: frame.minX, y: frame.minY)
            // The pointer rests on the title bar throughout.
            Image(systemName: "cursorarrow").font(.system(size: 13)).offset(x: 64, y: 22)
        }
        .frame(width: screen.width, height: screen.height)
        .clipShape(RoundedRectangle(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.separator))
    }
}
