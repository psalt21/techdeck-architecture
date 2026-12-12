import Foundation
import XCTest
@testable import CueFade

final class CueFadeTests: XCTestCase {

    // Two-channel looks keep the arithmetic readable.
    private let looks: [String: [UInt8]] = [
        "warm": [200, 100],
        "cool": [0, 255],
    ]

    private let marks = [
        CueMark(id: "warm", time: 10, fadeMs: 2000, ease: .linear),
        CueMark(id: "cool", time: 30, fadeMs: 1000, ease: .linear),
    ]

    func testBeforeFirstCue_isBlackout() {
        XCTAssertEqual(CueTimeline.state(at: 5, marks: marks), .blackout)
        XCTAssertEqual(LookMixer.frame(at: 5, marks: marks, looks: looks), [0, 0])
        XCTAssertEqual(LookMixer.frame(at: 0, marks: marks, looks: looks), [0, 0])
    }

    func testExactlyOnCueTime_countsAsFired_atStartOfRamp() {
        let s = CueTimeline.state(at: 10, marks: marks)
        XCTAssertEqual(s.current, 0)
        XCTAssertEqual(s.rawProgress, 0)
        XCTAssertTrue(s.isFading)
        XCTAssertEqual(LookMixer.frame(at: 10, marks: marks, looks: looks), [0, 0], "ramp starts from black")
    }

    func testMidRamp_linearIsHalfway() {
        XCTAssertEqual(LookMixer.frame(at: 11, marks: marks, looks: looks), [100, 50])
    }

    func testPastRamp_isTheCueLookExactly() {
        let s = CueTimeline.state(at: 20, marks: marks)
        XCTAssertFalse(s.isFading)
        XCTAssertEqual(LookMixer.frame(at: 20, marks: marks, looks: looks), [200, 100])
    }

    func testSecondCue_crossfadesFromPreviousLook() {
        // 30.5 s: half-way from warm (fully up) to cool.
        XCTAssertEqual(LookMixer.frame(at: 30.5, marks: marks, looks: looks), [100, 178])
        XCTAssertEqual(LookMixer.frame(at: 31, marks: marks, looks: looks), [0, 255])
    }

    func testCueFiringMidRamp_startsFromThePartialLook_notTheFullOne() {
        // "cool" fires 1 s into a 2 s ramp: it crossfades from warm at 50%.
        let tight = [
            CueMark(id: "warm", time: 0, fadeMs: 2000, ease: .linear),
            CueMark(id: "cool", time: 1, fadeMs: 1000, ease: .linear),
        ]
        XCTAssertEqual(LookMixer.frame(at: 1, marks: tight, looks: looks), [100, 50])
        XCTAssertEqual(LookMixer.frame(at: 1.5, marks: tight, looks: looks), [50, 153])
    }

    func testSmoothEase_isSineInOut() {
        XCTAssertEqual(FadeEase.smooth.progress(0), 0)
        XCTAssertEqual(FadeEase.smooth.progress(0.5), 0.5, accuracy: 1e-12)
        XCTAssertEqual(FadeEase.smooth.progress(0.25), 0.5 * (1 - cos(Double.pi / 4)), accuracy: 1e-12)
        XCTAssertEqual(FadeEase.smooth.progress(1.7), 1, "clamped")
        XCTAssertEqual(FadeEase.linear.progress(-1), 0, "clamped")
    }

    func testEffectiveFade_stretchesSnapsAndKeepsHardCuts() {
        XCTAssertEqual(FadeTiming.effectiveFadeMs(0), 0)
        XCTAssertEqual(FadeTiming.effectiveFadeMs(30), 200)
        XCTAssertEqual(FadeTiming.effectiveFadeMs(30, minFadeMs: 0), 0)
        XCTAssertEqual(FadeTiming.effectiveFadeMs(2000), 2000)
        let hardCut = [CueMark(id: "warm", time: 1, fadeMs: 0)]
        XCTAssertEqual(LookMixer.frame(at: 1, marks: hardCut, looks: looks), [200, 100])
    }

    func testScrubbing_isDeterministicInAnyOrder() {
        let times: [Double] = [31.2, 0, 10.4, 29.99, 11, 45, 10.4, 30.25]
        let forward = times.map { LookMixer.frame(at: $0, marks: marks, looks: looks) }
        let reversed = times.reversed().map { LookMixer.frame(at: $0, marks: marks, looks: looks) }
        XCTAssertEqual(forward, Array(reversed.reversed()))
        XCTAssertEqual(forward[2], forward[6], "same time, same frame")
    }

    func testStackedCues_keepListOrder_laterOneWins() {
        let stacked = [
            CueMark(id: "cool", time: 5, fadeMs: 0),
            CueMark(id: "warm", time: 5, fadeMs: 0),
        ]
        XCTAssertEqual(CueTimeline.sorted(stacked).map(\.id), ["cool", "warm"])
        XCTAssertEqual(LookMixer.frame(at: 5, marks: stacked, looks: looks), [200, 100])
    }
}
