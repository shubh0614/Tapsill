import AppKit
import TrackpadCore

enum HapticController {
    private static let detent: Float = 1 / 16
    private static let pulseGap = 0.09
    private static var countingUntil = Date.distantPast
    private static var count = 0   // identifies the latest run of pulses

    static func feedback(from old: Float, to new: Float, style: HapticStyle) {
        guard style != .off, old != new else { return }
        if new <= 0 || new >= 1 {
            // The end is a run of four, so it can't be mistaken for a quarter.
            style == .landmarks ? pulse(4) : perform(.levelChange)
        } else if style == .landmarks, let quarter = HapticStyle.quarter(from: old, to: new) {
            pulse(quarter)
        } else if style != .limitsOnly, Date() > countingUntil,   // small clicks would blur the count
                  (old / detent).rounded(.down) != (new / detent).rounded(.down) {
            perform(.alignment)
        }
    }

    static func tap() { perform(.generic) }

    private static func pulse(_ times: Int) {
        count += 1
        let run = count
        countingUntil = Date().addingTimeInterval(pulseGap * Double(times))
        for index in 0..<times {
            DispatchQueue.main.asyncAfter(deadline: .now() + pulseGap * Double(index)) {
                if run == count { perform(.levelChange) }
            }
        }
    }

    private static func perform(_ pattern: NSHapticFeedbackManager.FeedbackPattern) {
        NSHapticFeedbackManager.defaultPerformer.perform(pattern, performanceTime: .now)
    }
}
