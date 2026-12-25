import AppKit
import TrackpadCore

enum HapticController {
    private static let detent: Float = 1 / 16

    static func feedback(from old: Float, to new: Float, style: HapticStyle) {
        guard style != .off, old != new else { return }
        let performer = NSHapticFeedbackManager.defaultPerformer
        if new <= 0 || new >= 1 {
            performer.perform(.levelChange, performanceTime: .now)
        } else if style == .detents, (old / detent).rounded(.down) != (new / detent).rounded(.down) {
            performer.perform(.alignment, performanceTime: .now)
        }
    }

    static func tap() { NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now) }
}
