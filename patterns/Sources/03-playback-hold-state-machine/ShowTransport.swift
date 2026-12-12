import Foundation

/// One act of the show.
public struct Act: Equatable, Sendable {
    public var name: String
    public var tracks: [Track]
    /// Cues placed in gaps after tracks (they extend the act).
    public var gapCueTimes: [Double]
    /// Intermission after this act (nil = roll straight into the next act).
    public var breakAfter: String?

    public init(name: String, tracks: [Track], gapCueTimes: [Double] = [], breakAfter: String? = nil) {
        self.name = name
        self.tracks = tracks
        self.gapCueTimes = gapCueTimes
        self.breakAfter = breakAfter
    }

    public var end: Double {
        max(tracks.map(\.end).max() ?? 0, gapCueTimes.max() ?? 0)
    }
}

public enum TransportPhase: Equatable, Sendable {
    /// Parked at the top of the show; nothing has run.
    case stopped
    case playing
    /// Waiting for Play at the end of a track. The look stays up.
    case pausedAtTrackEnd(time: Double)
    /// Between acts. The break look stays up until Play.
    case inBreak(label: String)
    /// The last act ran out. Parked on the final look, at the end.
    case endOfShow
}

/// Show transport across acts: pause at track ends, hold through breaks,
/// and stay at the end when the show is over. Stop is the only thing that
/// sends the playhead back to the top.
public struct ShowTransport: Sendable {
    public let acts: [Act]
    public private(set) var actIndex = 0
    /// Act-local playhead (seconds).
    public private(set) var position: Double = 0
    public private(set) var phase: TransportPhase = .stopped
    private var passedStop: Double?

    public init(acts: [Act]) {
        precondition(!acts.isEmpty, "a show needs at least one act")
        self.acts = acts
    }

    public var currentAct: Act { acts[actIndex] }

    /// True whenever the transport is parked on stage: the current look is
    /// held (never faded to black) and running effects keep going.
    public var holdsCurrentLook: Bool {
        switch phase {
        case .pausedAtTrackEnd, .inBreak, .endOfShow: return true
        case .stopped, .playing: return false
        }
    }

    public mutating func play() {
        switch phase {
        case .stopped:
            phase = .playing
        case .pausedAtTrackEnd(let e):
            passedStop = e
            phase = .playing
        case .inBreak:
            enter(act: actIndex + 1)
        case .endOfShow, .playing:
            // End of show: Play does not wrap to the top. Use stop() for that.
            return
        }
    }

    /// Explicit Stop: end playback and park at the start of the show.
    public mutating func stop() {
        actIndex = 0
        position = 0
        passedStop = nil
        phase = .stopped
    }

    /// One clock tick while playing (act-local seconds).
    public mutating func advance(to now: Double) {
        guard phase == .playing, now > position else { return }
        let act = currentAct
        let stops = TrackEndPause.stops(tracks: act.tracks, gapCueTimes: act.gapCueTimes)
        if let e = TrackEndPause.crossed(stops: stops, prev: position, now: now, passed: passedStop) {
            // Park exactly on the track end, not wherever the tick landed.
            position = e
            phase = .pausedAtTrackEnd(time: e)
            return
        }
        if now >= act.end {
            position = act.end
            reachedEndOfAct()
        } else {
            position = now
        }
    }

    private mutating func reachedEndOfAct() {
        if actIndex == acts.count - 1 {
            phase = .endOfShow
        } else if let label = currentAct.breakAfter {
            phase = .inBreak(label: label)
        } else {
            enter(act: actIndex + 1)
        }
    }

    private mutating func enter(act index: Int) {
        actIndex = index
        position = 0
        passedStop = nil
        phase = .playing
    }
}
