import Foundation

/// How an incoming look blends from what was on the rig.
public enum FadeEase: String, Codable, CaseIterable, Sendable {
    case linear
    /// Ease-in-out sine: the handoff eases at both ends.
    case smooth

    /// 0...1 eased progress for 0...1 raw progress.
    public func progress(_ raw: Double) -> Double {
        let t = min(1, max(0, raw))
        switch self {
        case .linear:
            return t
        case .smooth:
            return t <= 0 ? 0 : t >= 1 ? 1 : 0.5 * (1 - cos(.pi * t))
        }
    }
}

public enum FadeTiming {
    /// The fade the engine really runs. Very short fades are stretched to
    /// `minFadeMs` so a 30 ms "snap" still reads as a cue on LED fixtures;
    /// anything under 50 ms after that is a hard cut.
    public static func effectiveFadeMs(_ fadeMs: Int, minFadeMs: Int = 200) -> Int {
        let stretched = (fadeMs > 0 && fadeMs < minFadeMs) ? minFadeMs : fadeMs
        return stretched < 50 ? 0 : stretched
    }
}

/// One look-bearing cue on the master clock.
public struct CueMark: Equatable, Sendable {
    public var id: String
    /// Seconds on the master clock when the cue fires (start of its fade-in ramp).
    public var time: Double
    public var fadeMs: Int
    public var ease: FadeEase

    public init(id: String, time: Double, fadeMs: Int, ease: FadeEase = .smooth) {
        self.id = id
        self.time = time
        self.fadeMs = fadeMs
        self.ease = ease
    }
}

/// Where the lighting stands at one instant.
public struct FadeState: Equatable, Sendable {
    /// Index of the cue whose look is on (nil = before any cue).
    public var current: Int?
    /// Cue the current one crossfades from (nil = from blackout).
    public var previous: Int?
    /// Milliseconds since the current cue fired.
    public var elapsedMs: Double
    /// Effective fade of the current cue.
    public var fadeMs: Int
    /// 0...1 un-eased progress. 1 = fully revealed (solid cue bar).
    public var rawProgress: Double
    /// How long the previous look had been up when the current cue fired.
    public var previousElapsedMs: Double

    public var isFading: Bool { current != nil && rawProgress < 1 }

    public static let blackout = FadeState(current: nil, previous: nil, elapsedMs: 0,
                                           fadeMs: 0, rawProgress: 1, previousElapsedMs: 0)
}

/// The playhead decides the look. Scrubbing, clicking, seeking, or pressing
/// Play from a parked spot shows exactly what live playback would show at
/// that moment: the cue that last fired, part-way through its fade-in ramp
/// if the time lands inside it, or the finished look past it. A fade is
/// never restarted from the top.
public enum CueTimeline {
    /// Cues at or before `t` count as fired, matching live edge detection.
    public static let fireEpsilon = 1e-9

    /// Stable time order: cues stacked on the same instant keep their order,
    /// so the later one in the list wins.
    public static func sorted(_ marks: [CueMark]) -> [CueMark] {
        marks.enumerated()
            .sorted { a, b in
                a.element.time != b.element.time ? a.element.time < b.element.time : a.offset < b.offset
            }
            .map(\.element)
    }

    /// Pure: the same marks and the same `t` always give the same answer,
    /// so scrubbing backward, forward, or across many cues lands identically.
    public static func state(at t: Double, marks: [CueMark], minFadeMs: Int = 200) -> FadeState {
        guard let i = marks.lastIndex(where: { $0.time <= t + fireEpsilon }) else { return .blackout }
        let cue = marks[i]
        let elapsed = max(0, (t - cue.time) * 1000)
        let fade = FadeTiming.effectiveFadeMs(cue.fadeMs, minFadeMs: minFadeMs)
        let progress = fade <= 0 ? 1 : min(1, elapsed / Double(fade))
        let prev = i > 0 ? i - 1 : nil
        let prevElapsed = prev.map { max(0, (cue.time - marks[$0].time) * 1000) } ?? 0
        return FadeState(current: i, previous: prev, elapsedMs: elapsed, fadeMs: fade,
                         rawProgress: progress, previousElapsedMs: prevElapsed)
    }
}
