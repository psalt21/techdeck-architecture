import Foundation
import XCTest
@testable import CompanionSync

final class CompanionSyncTests: XCTestCase {

    private let cues = [
        CueSummary(id: "c1", name: "House to Half", lookName: "Front Key", timeSeconds: 10, fadeMs: 2000),
        CueSummary(id: "c2", name: "Act I — Opening", lookName: "Stage Left Wash", timeSeconds: 40, fadeMs: 1500),
        CueSummary(id: "c3", name: "Neon Skyline Chorus", lookName: "House Spot", timeSeconds: 95, fadeMs: 500),
    ]

    private func snapshot(revision: UInt64, session: String = "host-A") -> ShowSnapshot {
        ShowSnapshot(hostSession: session, revision: revision, timestamp: 1_000,
                     showName: "Autumn Showcase", isPlaying: true, masterSeconds: 42,
                     totalShowSeconds: 600, playheadRate: 1, playheadStopSeconds: 180,
                     focusedCueId: "c2", cues: cues, activeNote: "Mic 2 hot for the duet")
    }

    // MARK: Framing

    func testFraming_roundTripsSnapshotsAndCommands() throws {
        var buffer = Data()
        buffer.append(try WireFraming.encode(.snapshot(snapshot(revision: 7))))
        buffer.append(try WireFraming.encode(.command(.jumpToCue(next: true, edge: .end))))
        buffer.append(try WireFraming.encode(.ping(12.5)))
        let messages = try WireFraming.drainFrames(from: &buffer)
        XCTAssertEqual(messages, [.snapshot(snapshot(revision: 7)),
                                  .command(.jumpToCue(next: true, edge: .end)),
                                  .ping(12.5)])
        XCTAssertTrue(buffer.isEmpty)
    }

    func testFraming_partialFrameWaitsForTheRest() throws {
        let frame = try WireFraming.encode(.command(.play))
        var buffer = frame.prefix(frame.count - 3)
        XCTAssertEqual(try WireFraming.drainFrames(from: &buffer), [])
        XCTAssertEqual(buffer.count, frame.count - 3, "nothing consumed yet")
        buffer.append(frame.suffix(3))
        XCTAssertEqual(try WireFraming.drainFrames(from: &buffer), [.command(.play)])
    }

    func testFraming_badFrameIsDroppedAlone() throws {
        let junk = Data("not json".utf8)
        var buffer = Data([0, 0, 0, UInt8(junk.count)]) + junk
        buffer.append(try WireFraming.encode(.command(.pause)))
        XCTAssertEqual(try WireFraming.drainFrames(from: &buffer), [.command(.pause)])
        XCTAssertTrue(buffer.isEmpty)
    }

    func testFraming_impossibleLengthClearsTheStream() {
        var buffer = Data([0xFF, 0xFF, 0xFF, 0xFF, 1, 2, 3])
        XCTAssertThrowsError(try WireFraming.drainFrames(from: &buffer))
        XCTAssertTrue(buffer.isEmpty)
    }

    // MARK: Versioned snapshots

    func testSnapshotGate_dropsStaleRevisions_andResetsOnNewHostSession() {
        var gate = SnapshotGate()
        XCTAssertTrue(gate.accept(snapshot(revision: 5)))
        XCTAssertFalse(gate.accept(snapshot(revision: 4)), "older snapshot overtaken in flight")
        XCTAssertFalse(gate.accept(snapshot(revision: 5)), "duplicate")
        XCTAssertTrue(gate.accept(snapshot(revision: 6)))
        XCTAssertTrue(gate.accept(snapshot(revision: 1, session: "host-B")), "host restarted")
        XCTAssertEqual(gate.latest?.revision, 1)
    }

    func testSnapshotGate_refusesANewerProtocolThanItUnderstands() {
        var gate = SnapshotGate()
        var future = snapshot(revision: 9)
        future.protocolVersion = ShowSnapshot.currentProtocolVersion + 1
        XCTAssertFalse(gate.accept(future))
        XCTAssertNil(gate.latest)
    }

    func testSnapshot_decodesAnOlderHostAndIgnoresUnknownFields() throws {
        // v1 host: no protocolVersion, hostSession, playheadRate or cues; plus a field we don't know.
        let json = #"{"revision":3,"timestamp":100,"showName":"Autumn Showcase","isPlaying":true,"masterSeconds":12,"totalShowSeconds":600,"futureField":{"x":1}}"#
        let s = try JSONDecoder().decode(ShowSnapshot.self, from: Data(json.utf8))
        XCTAssertEqual(s.protocolVersion, 1)
        XCTAssertEqual(s.playheadRate, 1, "derived from isPlaying")
        XCTAssertEqual(s.cues, [])
        XCTAssertNil(s.playheadStopSeconds)
    }

    func testCommands_roundTripThroughJSON() throws {
        let all: [CompanionCommand] = [
            .requestSnapshot, .play, .pause, .playPause, .stop,
            .jumpToCue(next: false, edge: .start), .selectCue(cueId: "c3"),
            .seekMasterSeconds(95.5), .setMasterDimmer(0.8),
            .addNote(timeSeconds: nil, text: "Hold for applause", showForSec: 8),
        ]
        let data = try JSONEncoder().encode(all)
        XCTAssertEqual(try JSONDecoder().decode([CompanionCommand].self, from: data), all)
    }

    // MARK: Cue Navigation

    func testCueNavigation_startAndEndOfTheRamp() {
        let nextStart = CueNavigator.step(next: true, edge: .start, playhead: 20, focusedCueId: nil, cues: cues)
        XCTAssertEqual(nextStart, .init(cueId: "c2", seconds: 40))
        let nextEnd = CueNavigator.step(next: true, edge: .end, playhead: 20, focusedCueId: nil, cues: cues)
        XCTAssertEqual(nextEnd, .init(cueId: "c2", seconds: 41.5), "fully revealed")
        let prevStart = CueNavigator.step(next: false, edge: .start, playhead: 60, focusedCueId: nil, cues: cues)
        XCTAssertEqual(prevStart, .init(cueId: "c2", seconds: 40))
        let prevEnd = CueNavigator.step(next: false, edge: .end, playhead: 60, focusedCueId: nil, cues: cues)
        XCTAssertEqual(prevEnd, .init(cueId: "c2", seconds: 41.5))
    }

    func testCueNavigation_stepsFromFocusedCueEdge_andWraps() {
        // Parked on the end of c2's ramp: next is c3, previous is c1.
        XCTAssertEqual(CueNavigator.step(next: true, edge: .start, playhead: 41.5, focusedCueId: "c2", cues: cues)?.cueId, "c3")
        XCTAssertEqual(CueNavigator.step(next: false, edge: .start, playhead: 41.5, focusedCueId: "c2", cues: cues)?.cueId, "c1")
        XCTAssertEqual(CueNavigator.step(next: true, edge: .start, playhead: 200, focusedCueId: nil, cues: cues)?.cueId, "c1", "wraps to first")
        XCTAssertEqual(CueNavigator.step(next: false, edge: .start, playhead: 0, focusedCueId: nil, cues: cues)?.cueId, "c3", "wraps to last")
        XCTAssertNil(CueNavigator.step(next: true, edge: .start, playhead: 0, focusedCueId: nil, cues: []))
    }

    // MARK: Taps and playhead

    func testTapGate_oneFingerSendsOneCommand() {
        var gate = TapGate()
        XCTAssertTrue(gate.shouldPerform(id: "next-start", event: .touchEnd))
        XCTAssertFalse(gate.shouldPerform(id: "next-start", event: .click), "the trailing click is swallowed")
        XCTAssertTrue(gate.shouldPerform(id: "next-start", event: .click), "a mouse click alone still counts")
        XCTAssertTrue(gate.shouldPerform(id: "play", event: .touchEnd))
        XCTAssertTrue(gate.shouldPerform(id: "next-start", event: .click), "debts are per control")
    }

    func testPlayhead_extrapolatesWhilePlaying_andStopsAtTheNextPause() {
        let s = snapshot(revision: 1) // 42 s at host t=1000, rate 1, stop at 180
        XCTAssertEqual(PlayheadSync.displayedSeconds(snapshot: s, clientNow: 1_000.5, clockOffset: 0), 42.5, accuracy: 1e-9)
        XCTAssertEqual(PlayheadSync.displayedSeconds(snapshot: s, clientNow: 990, clockOffset: 12), 44, accuracy: 1e-9)
        XCTAssertEqual(PlayheadSync.displayedSeconds(snapshot: s, clientNow: 2_000, clockOffset: 0), 180, "clamped at the track-end pause")
        var parked = s
        parked.playheadRate = 0
        XCTAssertEqual(PlayheadSync.displayedSeconds(snapshot: parked, clientNow: 2_000, clockOffset: 0), 42)
    }

    func testClockOffset_isTheRoundTripMidpoint() throws {
        let est = try XCTUnwrap(PlayheadSync.clockOffset(clientSend: 100, clientReceive: 100.2, hostTime: 150.1))
        XCTAssertEqual(est.offset, 50, accuracy: 1e-9)
        XCTAssertEqual(est.roundTrip, 0.2, accuracy: 1e-9)
        XCTAssertNil(PlayheadSync.clockOffset(clientSend: 100, clientReceive: 99, hostTime: 150), "negative round trip")
    }
}
