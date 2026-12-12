import Foundation
import XCTest
@testable import PlaybackHold

final class PlaybackHoldTests: XCTestCase {

    private let neonSkyline = Track(id: "t01", start: 0, end: 180)     // Track 01 — Neon Skyline
    private let paperLanterns = Track(id: "t02", start: 180, end: 300) // Track 02 — Paper Lanterns
    private let lastLight = Track(id: "t03", start: 300, end: 420)     // Track 03 — Last Light

    // MARK: Stop detection

    func testEveryTrackEnd_isAStop_exceptTheActsFinalOne() {
        let stops = TrackEndPause.stops(tracks: [neonSkyline, paperLanterns, lastLight])
        XCTAssertEqual(stops, [180, 300])
    }

    func testFinalTrackEnd_isAStop_whenGapCuesFollowIt() {
        let stops = TrackEndPause.stops(tracks: [neonSkyline, paperLanterns], gapCueTimes: [305])
        XCTAssertEqual(stops, [180, 300])
    }

    func testCrossfadeOverlap_isNotAStop() {
        let overlapping = Track(id: "t02", start: 170, end: 300)
        let stops = TrackEndPause.stops(tracks: [neonSkyline, overlapping, lastLight])
        XCTAssertEqual(stops, [300], "music carries on through the 180 s end")
    }

    func testSkippedTracksAndRanges_neverStopTheShow() {
        let skippedTrack = TrackEndPause.stops(tracks: [neonSkyline, paperLanterns, lastLight],
                                               skippedTrackIds: ["t01"])
        XCTAssertEqual(skippedTrack, [300])
        let skippedRange = TrackEndPause.stops(tracks: [neonSkyline, paperLanterns, lastLight],
                                               skipRanges: [SkipRange(start: 170, end: 200)])
        XCTAssertEqual(skippedRange, [300])
    }

    func testCrossed_respectsAStopAlreadyPlayedThrough() {
        XCTAssertEqual(TrackEndPause.crossed(stops: [180], prev: 179.98, now: 180.01, passed: nil), 180)
        XCTAssertNil(TrackEndPause.crossed(stops: [180], prev: 179.98, now: 180.01, passed: 180))
        XCTAssertNil(TrackEndPause.crossed(stops: [180], prev: 181, now: 180, passed: nil), "backward seek")
    }

    func testCueSittingOnTrackEnd_parksBeforeTheCueFires() {
        // Cue at 179.98 (inside epsilon of the 180 s end) is about to fire this tick.
        let park = TrackEndPause.parkStop(stops: [180], prev: 179.95, now: 179.99,
                                          passed: nil, cueTimes: [179.98])
        XCTAssertEqual(park, 180, "pause first; Play then runs that cue")
        let farCue = TrackEndPause.parkStop(stops: [180], prev: 150, now: 150.02,
                                            passed: nil, cueTimes: [150.01])
        XCTAssertNil(farCue, "a cue mid-song does not park the show")
    }

    // MARK: Transport

    private func autumnShowcase() -> ShowTransport {
        ShowTransport(acts: [
            Act(name: "Act I — Opening", tracks: [neonSkyline, paperLanterns], breakAfter: "Intermission"),
            Act(name: "Act II — Finale", tracks: [Track(id: "t04", start: 0, end: 200)]),
        ])
    }

    func testTrackEnd_parksExactlyOnTheEnd_andHoldsTheLook() {
        var show = autumnShowcase()
        show.play()
        show.advance(to: 120)
        show.advance(to: 180.4) // a late tick overshoots the end
        XCTAssertEqual(show.phase, .pausedAtTrackEnd(time: 180))
        XCTAssertEqual(show.position, 180, "parked on the end, not where the tick landed")
        XCTAssertTrue(show.holdsCurrentLook)
        show.advance(to: 200)
        XCTAssertEqual(show.position, 180, "ticks don't move a parked transport")
        show.play()
        show.advance(to: 181)
        XCTAssertEqual(show.phase, .playing)
        XCTAssertEqual(show.position, 181, "Play carries on past the stop it parked on")
    }

    func testEndOfActWithBreak_holdsUntilPlay_thenEntersNextAct() {
        var show = autumnShowcase()
        show.play()
        show.advance(to: 180)
        show.play()
        show.advance(to: 300)
        XCTAssertEqual(show.phase, .inBreak(label: "Intermission"))
        XCTAssertTrue(show.holdsCurrentLook)
        show.play()
        XCTAssertEqual(show.actIndex, 1)
        XCTAssertEqual(show.position, 0)
        XCTAssertEqual(show.phase, .playing)
    }

    func testEndOfShow_staysAtTheEnd_andPlayNeverWrapsToTheTop() {
        var show = autumnShowcase()
        show.play()
        show.advance(to: 180); show.play()
        show.advance(to: 300); show.play()
        show.advance(to: 250)
        XCTAssertEqual(show.phase, .endOfShow)
        XCTAssertEqual(show.actIndex, 1)
        XCTAssertEqual(show.position, 200)
        show.play()
        XCTAssertEqual(show.phase, .endOfShow, "Play at the end of the show is a no-op")
        XCTAssertEqual(show.position, 200)
        XCTAssertEqual(show.actIndex, 1)
        show.stop()
        XCTAssertEqual(show.phase, .stopped, "only Stop parks at the top")
        XCTAssertEqual(show.actIndex, 0)
        XCTAssertEqual(show.position, 0)
        XCTAssertFalse(show.holdsCurrentLook)
    }

    func testActWithoutBreak_rollsStraightIntoTheNextAct() {
        var show = ShowTransport(acts: [
            Act(name: "Act I", tracks: [Track(id: "a", start: 0, end: 60)]),
            Act(name: "Act II", tracks: [Track(id: "b", start: 0, end: 60)]),
        ])
        show.play()
        show.advance(to: 61)
        XCTAssertEqual(show.actIndex, 1)
        XCTAssertEqual(show.phase, .playing)
    }
}
