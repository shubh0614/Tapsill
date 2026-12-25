import XCTest
@testable import TrackpadCore

final class GestureStateMachineTests: XCTestCase {
    var config = Config()
    var gate = true, typing = false
    var machine = GestureStateMachine(surface: Surface(width: 122, height: 74))
    var time = 0.0

    @discardableResult
    func frame(_ points: [(Double, Double)], after dt: Double = 0.01, major: Double = 8) -> [GestureEvent] {
        time += dt
        let touches = points.enumerated().map { Touch(id: Int32($0.offset), x: $0.element.0, y: $0.element.1, majorAxis: major) }
        return machine.process(touches, time: time, config: config, gate: { self.gate }, typing: { self.typing })
    }

    func testRightEdgeSlideRaisesVolumeUntilGateReleased() {
        frame([(118, 20)])
        XCTAssertTrue(machine.isCapturing)
        XCTAssertEqual(frame([(118, 23)]), [.slideBegan(.right)])
        guard case .slideMoved(.right, let amount)? = frame([(118, 33)]).first else { return XCTFail() }
        XCTAssertEqual(amount, 10 / (74 * 0.85), accuracy: 0.0001)
        gate = false
        XCTAssertEqual(frame([(118, 40)]), [])
        XCTAssertFalse(machine.isCapturing)
        gate = true
        XCTAssertEqual(frame([(118, 50)]), [], "must lift before starting again")
    }

    func testInvertedSlide() {
        config.edges[.left]!.inverted = true
        frame([(3, 20)]); frame([(3, 23)])
        guard case .slideMoved(.left, let amount)? = frame([(3, 30)]).first else { return XCTFail() }
        XCTAssertLessThan(amount, 0)
    }

    func testNothingHappensWithoutGateOrWhileTyping() {
        gate = false
        frame([(118, 20)]); XCTAssertEqual(frame([(118, 40)]), []); XCTAssertFalse(machine.isCapturing); frame([])
        gate = true; typing = true
        frame([(118, 20)]); XCTAssertEqual(frame([(118, 40)]), []); XCTAssertFalse(machine.isCapturing)
    }

    func testSecondFingerAndPalmCancelSlide() {
        frame([(118, 20)]); frame([(118, 23)])
        XCTAssertEqual(frame([(118, 26), (60, 30)]), [])
        XCTAssertFalse(machine.isCapturing)
        frame([])
        frame([(118, 20)], major: 20)
        XCTAssertEqual(frame([(118, 40)]), [])
    }

    func testRepeatedFingerIdIsIgnored() {
        config.gestures.windowSnapping = true
        let twins = [Touch(id: 1, x: 40, y: 40), Touch(id: 1, x: 80, y: 40)]
        for step in 1...3 {
            XCTAssertEqual(machine.process(twins, time: Double(step) / 100, config: config, gate: { true }, typing: { false }), [])
        }
        XCTAssertFalse(machine.isCapturing)
    }

    func testMovingInwardFromRimIsReleased() {
        frame([(118, 37)])
        XCTAssertEqual(frame([(110, 37)]), [])
        XCTAssertFalse(machine.isCapturing)
    }

    func testDisabledEdgeIsLeftAlone() {
        config.edges[.bottom]!.action = .none
        frame([(60, 2)])
        XCTAssertFalse(machine.isCapturing)
    }

    func testCornerTapVersusHoldVersusSlide() {
        frame([(120, 2)]); XCTAssertEqual(frame([], after: 0.1), [.corner(.bottomRight)])
        frame([(120, 2)]); XCTAssertEqual(frame([], after: 0.4), [])
        frame([(120, 72)]); XCTAssertEqual(frame([(110, 72)]), [.slideBegan(.top)])
        frame([])
        frame([(120, 72)]); XCTAssertEqual(frame([(120, 60)]), [.slideBegan(.right)])
    }

    func testUndoEdgeNeedsAKey() {
        frame([(60, 2)]); XCTAssertEqual(frame([(50, 2)]), [.slideBegan(.bottom)])
        frame([])
        config.activationModifier = .alwaysOn
        frame([(60, 2)]); XCTAssertEqual(frame([(50, 2)]), [])
    }

    func testShortcutEdgeNeedsAKey() {
        config.edges[.left]!.action = .pressKeys
        frame([(3, 30)]); XCTAssertEqual(frame([(3, 40)]), [.slideBegan(.left)])
        frame([])
        config.activationModifier = .alwaysOn
        frame([(3, 30)]); XCTAssertEqual(frame([(3, 40)]), [])
    }

    func testHoldToTalkLastsUntilTheFingerLifts() {
        frame([(3, 72)])
        XCTAssertEqual(frame([(3, 72)], after: 0.2), [])
        XCTAssertEqual(frame([(3, 72)], after: 0.2), [.talkBegan])
        XCTAssertFalse(machine.isCapturing)
        gate = false
        XCTAssertEqual(frame([(4, 71)], after: 5), [], "letting go of the key keeps the microphone on")
        XCTAssertEqual(frame([(4, 71), (60, 30)], after: 1), [], "other fingers don't interrupt")
        XCTAssertEqual(frame([]), [.talkEnded])
        XCTAssertEqual(frame([]), [])
    }

    func testTalkingAlwaysEnds() {
        frame([(3, 72)]); frame([(3, 72)], after: 0.4)
        XCTAssertEqual(frame([(3, 60)]), [.talkEnded], "sliding away")
        XCTAssertEqual(frame([(3, 50)]), [])
        frame([])
        frame([(3, 72)]); frame([(3, 72)], after: 0.4)
        XCTAssertEqual(machine.cancel(), [.talkEnded], "app paused, Mac asleep or trackpad gone")
        XCTAssertEqual(machine.cancel(), [])
    }

    func testOnlyTheMicrophoneCornerWithAKeyTalks() {
        frame([(3, 2)]); XCTAssertEqual(frame([(3, 2)], after: 1), [])
        frame([])
        frame([(3, 72)]); XCTAssertEqual(frame([], after: 0.1), [.corner(.topLeft)], "a tap still mutes")
        config.activationModifier = .alwaysOn
        frame([(3, 72)]); XCTAssertEqual(frame([(3, 72)], after: 1), [])
    }

    func testThreeFingerTap() {
        frame([(40, 40)]); frame([(40, 40), (60, 45)]); frame([(40, 40), (60, 45), (80, 40)])
        XCTAssertTrue(machine.isCapturing)
        frame([(40, 40), (60, 45)])
        XCTAssertEqual(frame([]), [.middleClick])
        frame([(40, 40), (60, 45), (80, 40)]); frame([(50, 40), (70, 45), (90, 40)])
        XCTAssertEqual(frame([]), [], "a three-finger drag is not a tap")
    }

    func testTipTapsRepeatWhileAnchorRests() {
        frame([(60, 40)]); frame([(60, 40)], after: 0.2)
        frame([(60, 40), (80, 40)])
        XCTAssertEqual(frame([(60, 40)], after: 0.08), [.tipTap(.right)])
        frame([(60, 40)], after: 0.2)
        frame([(60, 40), (40, 40)])
        XCTAssertEqual(frame([(60, 40)], after: 0.08), [.tipTap(.left)])
        XCTAssertEqual(frame([]), [])
    }

    func testTipTapWithTwoAnchors() {
        frame([(50, 40), (65, 40)]); frame([(50, 40), (65, 40)], after: 0.2)
        frame([(50, 40), (65, 40), (85, 40)])
        XCTAssertEqual(frame([(50, 40), (65, 40)], after: 0.08), [.tipTap(.right)])
    }

    func testClockwiseDialIncreases() {
        config.gestures.rotaryDials = true
        func fingers(_ degrees: Double) -> [(Double, Double)] {
            let a = degrees * .pi / 180
            return [(60 + 20 * cos(a), 37 + 20 * sin(a)), (60 - 20 * cos(a), 37 - 20 * sin(a))]
        }
        frame(fingers(0)); frame(fingers(-6))
        XCTAssertEqual(frame(fingers(-12)), [.dialBegan(fingers: 2)])
        guard case .dialMoved(2, let amount)? = frame(fingers(-30)).first else { return XCTFail() }
        XCTAssertEqual(amount, 0.1, accuracy: 0.0001)
    }

    func testUnassignedDialIsLeftAlone() {
        config.gestures.rotaryDials = true
        config.gestures.tipTapTabSwitch = false
        config.dials.twoFinger.action = .none
        frame([(40, 37), (80, 37)])
        XCTAssertFalse(machine.isCapturing, "two fingers keep scrolling")
        XCTAssertEqual(frame([(43, 27), (77, 47)]), [])
    }

    func testWindowGesturesFireOnce() {
        config.gestures.windowSnapping = true
        frame([(50, 40), (70, 40)])
        XCTAssertEqual(frame([(36, 40), (56, 40)]), [.window(.left)])
        XCTAssertEqual(frame([(10, 40), (30, 40)]), [])
        XCTAssertTrue(machine.isCapturing)
        frame([])
        frame([(40, 40), (80, 40)])
        XCTAssertEqual(frame([(52, 40), (68, 40)]), [.window(.pinchIn)])
    }

    func testAlwaysOnNeverTakesTwoFingerScrolling() {
        config.activationModifier = .alwaysOn
        config.gestures.windowSnapping = true
        config.gestures.rotaryDials = true
        frame([(50, 40), (70, 40)])
        XCTAssertEqual(frame([(36, 40), (56, 40)]), [])
        XCTAssertFalse(machine.isCapturing)
    }
}

final class ConfigTests: XCTestCase {
    func testRoundTrip() throws {
        var config = Config()
        config.corners[.topLeft] = .openApp("com.apple.Safari")
        config.corners[.topRight] = .screenshotText
        config.appProfiles["a.b"] = AppProfile()
        config.appProfiles["a.b"]!.tipTaps = [.left: .mediaPrevious]
        XCTAssertEqual(try Config(json: config.json()), config)
        XCTAssertEqual(config.resolved(for: "a.b").tipTap(.left), .mediaPrevious)
        XCTAssertEqual(config.resolved(for: "a.b").tipTap(.right), .nextTab)
    }

    func testPartialFileKeepsDefaultsAndClamps() throws {
        let json = #"{"rimWidthPercent": 9, "edges": {"left": {"action": "none"}}, "corners": {"topLeft": "lockScreen"}}"#
        let config = try Config(json: Data(json.utf8))
        XCTAssertEqual(config.rimWidthPercent, 0.16)
        XCTAssertEqual(config.edge(.left).action, .none)
        XCTAssertEqual(config.edge(.right).action, .systemVolume)
        XCTAssertEqual(config.corner(.topLeft), .lockScreen)
    }

    func testQuartersPassed() {
        XCTAssertEqual(HapticStyle.quarter(from: 0.24, to: 0.25), 1)
        XCTAssertEqual(HapticStyle.quarter(from: 0.51, to: 0.5), 2)
        XCTAssertNil(HapticStyle.quarter(from: 0.5, to: 0.51), "already felt on arrival")
        XCTAssertNil(HapticStyle.quarter(from: 0.3, to: 0.4))
        XCTAssertEqual(HapticStyle.quarter(from: 0.1, to: 0.8), 3, "only the last one on a fast slide")
        XCTAssertEqual(HapticStyle.quarter(from: 0.9, to: 0.1), 1)
    }

    func testShortcutsAreSaved() throws {
        let combo = KeyCombo([.command, .shift], code: 40, name: "K")
        XCTAssertEqual(combo.text, "shift+command:40:K")
        var config = Config()
        config.corners[.topLeft] = .pressKeys(combo)
        config.corners[.topRight] = .pressKeys(nil)
        config.corners[.bottomLeft] = .pressKeys(KeyCombo([], code: 41, name: ":"))
        config.edges[.left]!.action = .pressKeys
        config.edges[.left]!.more = combo
        XCTAssertEqual(try Config(json: config.json()), config)
        for bad in ["K", "command:40:", "command:900:K", "hyper:40:K", "command::K"] { XCTAssertNil(KeyCombo(text: bad), bad) }
    }

    func testUnrelatedFileIsRejected() {
        XCTAssertThrowsError(try Config(json: Data(#"{"name": "other", "version": "1.0"}"#.utf8)))
    }

    func testBadActionIsRejected() {
        XCTAssertThrowsError(try Config(json: Data(#"{"corners": {"topLeft": "explode"}}"#.utf8)))
    }
}
