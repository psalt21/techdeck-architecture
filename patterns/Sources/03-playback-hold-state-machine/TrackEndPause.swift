import Foundation

/// One placed audio track on an act's clock (seconds, act-local).
public struct Track: Equatable, Sendable {
    public var id: String
    public var start: Double
    public var end: Double

    public init(id: String, start: Double, end: Double) {
        self.id = id
        self.start = start
        self.end = end
    }
}

/// Content skipped for tonight's performance (a night-specific cut).
public struct SkipRange: Equatable, Sendable {
    public var start: Double
    public var end: Double

    public init(start: Double, end: Double) {
        self.start = start
        self.end = end
    }
}

/// Playback pauses at the end of every track and waits for Play. The
/// current look stays up (no fade to black) and running effects keep going.
/// Play carries on into whatever comes next.
public enum TrackEndPause {
    /// Window that counts as "this cue sits on that spot".
    public static let epsilon = 0.05

    /// Track ends where the engine parks while playing an act.
    ///
    /// - A track end where another track keeps playing (a crossfade overlap)
    ///   is not a stop: the music does not end there.
    /// - Skipped tracks and track ends inside skipped content never stop the show.
    /// - The act's final track end is a stop only when cues follow it in the
    ///   act; otherwise the end-of-act logic decides (next act, break, end of show).
    public static func stops(
        tracks: [Track],
        skippedTrackIds: Set<String> = [],
        skipRanges: [SkipRange] = [],
        gapCueTimes: [Double] = []
    ) -> [Double] {
        let playable = tracks.filter {
            !skippedTrackIds.contains($0.id) && $0.end.isFinite && $0.end > $0.start
        }
        guard let lastEnd = playable.map(\.end).max() else { return [] }
        var out: [Double] = []
        for track in playable {
            let e = track.end
            if out.contains(where: { abs($0 - e) <= 0.001 }) { continue }
            let musicCarriesOn = playable.contains {
                $0.id != track.id && $0.start < e - epsilon && $0.end > e + epsilon
            }
            if musicCarriesOn { continue }
            if skipRanges.contains(where: { $0.start + 0.0005 < e && e < $0.end }) { continue }
            if e >= lastEnd - epsilon, !gapCueTimes.contains(where: { $0 >= e - epsilon }) { continue }
            out.append(e)
        }
        return out.sorted()
    }

    /// The first stop the clock crossed going from `prev` to `now`, unless
    /// the operator already played through it.
    public static func crossed(stops: [Double], prev: Double, now: Double, passed: Double?) -> Double? {
        guard now > prev else { return nil }
        return stops.first { e in
            e > prev && e <= now && !(passed.map { abs($0 - e) <= 0.001 } ?? false)
        }
    }

    /// Where to park for the tick `prev` → `now`: a stop the clock crossed,
    /// or a stop a cue sits on (up to `epsilon` before it) that is about to
    /// fire this tick. The pause comes first; Play then runs that cue.
    public static func parkStop(
        stops: [Double],
        prev: Double,
        now: Double,
        passed: Double?,
        cueTimes: [Double]
    ) -> Double? {
        if let e = crossed(stops: stops, prev: prev, now: now, passed: passed) { return e }
        guard now > prev else { return nil }
        return stops.first { e in
            e > now
                && !(passed.map { abs($0 - e) <= 0.001 } ?? false)
                && cueTimes.contains { $0 > prev && $0 <= now && $0 >= e - epsilon }
        }
    }
}
