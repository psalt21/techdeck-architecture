import Foundation

/// Cue Navigation: ◀︎ start / ◀︎ end / ▶︎ start / ▶︎ end. Steps to the
/// previous or next cue and lands on the start of its fade-in ramp or the
/// far end of it (fully revealed). Wraps at both ends of the show.
public enum CueNavigator {
    public static let epsilon = 0.05

    public struct Target: Equatable, Sendable {
        public var cueId: String
        public var seconds: Double
    }

    public static func ordered(_ cues: [CueSummary]) -> [CueSummary] {
        cues.enumerated().sorted { a, b in
            a.element.timeSeconds != b.element.timeSeconds
                ? a.element.timeSeconds < b.element.timeSeconds
                : a.offset < b.offset
        }.map(\.element)
    }

    public static func step(
        next: Bool,
        edge: CueJumpEdge,
        playhead: Double?,
        focusedCueId: String?,
        cues: [CueSummary]
    ) -> Target? {
        let list = ordered(cues)
        guard !list.isEmpty else { return nil }
        let chosen: CueSummary
        if let px = playhead, px.isFinite {
            if let fid = focusedCueId,
               let idx = list.firstIndex(where: { $0.id == fid }),
               abs(px - list[idx].timeSeconds) <= epsilon || abs(px - list[idx].endSeconds) <= epsilon {
                // Parked on the focused cue's edge: step by index so stacked cues step cleanly.
                chosen = list[next ? (idx + 1) % list.count : (idx - 1 + list.count) % list.count]
            } else if next {
                chosen = list.first { $0.timeSeconds > px + epsilon } ?? list[0]
            } else {
                chosen = list.last { $0.timeSeconds < px - epsilon } ?? list[list.count - 1]
            }
        } else {
            chosen = next ? list[0] : list[list.count - 1]
        }
        return Target(cueId: chosen.id, seconds: edge == .start ? chosen.timeSeconds : chosen.endSeconds)
    }
}

/// One finger on a phone delivers `touchend` and then, later, a `click`.
/// The click is not a second press: Play would undo itself and Cue
/// Navigation would step twice. A click with no touchend (a mouse, or an
/// accessibility tap) still counts.
public struct TapGate: Equatable, Sendable {
    public enum Event: Equatable, Sendable {
        case touchEnd
        case click
    }

    private var owedClicks: [String: Int] = [:]

    public init() {}

    /// True when this event should send exactly one command.
    public mutating func shouldPerform(id: String, event: Event) -> Bool {
        switch event {
        case .touchEnd:
            owedClicks[id, default: 0] += 1
            return true
        case .click:
            guard let owed = owedClicks[id], owed > 0 else { return true }
            owedClicks[id] = owed == 1 ? nil : owed - 1
            return false
        }
    }
}

/// The remote draws its playhead from one timestamped sample, so it moves
/// smoothly between snapshots instead of jumping each time one lands.
public enum PlayheadSync {

    /// `hostClock - clientClock` from one round trip (midpoint estimate).
    /// Nil when the stamps can't be a real round trip.
    public static func clockOffset(clientSend: Double, clientReceive: Double, hostTime: Double)
        -> (offset: Double, roundTrip: Double)? {
        guard clientSend.isFinite, clientReceive.isFinite, hostTime.isFinite else { return nil }
        let roundTrip = clientReceive - clientSend
        guard roundTrip >= 0 else { return nil }
        return (hostTime - (clientSend + clientReceive) / 2, roundTrip)
    }

    /// Show seconds to draw at `clientNow`. Never runs past the next stop
    /// (track end or hold) or the end of the show, and never goes negative.
    public static func displayedSeconds(snapshot s: ShowSnapshot, clientNow: Double, clockOffset: Double) -> Double {
        func clamp(_ t: Double) -> Double {
            var x = t.isFinite ? max(0, t) : 0
            if s.totalShowSeconds > 0 { x = min(x, s.totalShowSeconds) }
            return x
        }
        guard s.playheadRate > 0, clientNow.isFinite, clockOffset.isFinite else { return clamp(s.masterSeconds) }
        let elapsed = max(0, clientNow + clockOffset - s.timestamp)
        var t = s.masterSeconds + s.playheadRate * elapsed
        if let stop = s.playheadStopSeconds, stop + 0.000_001 >= s.masterSeconds {
            t = min(t, max(stop, s.masterSeconds))
        }
        return clamp(t)
    }
}
