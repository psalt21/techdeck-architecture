import Foundation

/// Blends DMX frames along the cue timeline.
public enum LookMixer {

    /// Per-channel blend from `from` to `to` at eased progress `t`.
    /// Frames of different lengths are padded with 0 (dark).
    public static func mix(_ from: [UInt8], _ to: [UInt8], _ t: Double) -> [UInt8] {
        let k = min(1, max(0, t))
        let n = max(from.count, to.count)
        return (0..<n).map { i in
            let a = Double(i < from.count ? from[i] : 0)
            let b = Double(i < to.count ? to[i] : 0)
            return UInt8(clamping: Int((a + (b - a) * k).rounded()))
        }
    }

    /// The frame on the rig at master time `t`.
    ///
    /// - Before the first cue: blackout.
    /// - Inside a fade-in ramp: the previous look (sampled from black at the
    ///   moment this cue fired, so repeated scrubs never compound) blended
    ///   toward this cue's look.
    /// - Past the ramp: this cue's look, exactly.
    public static func frame(
        at t: Double,
        marks unsorted: [CueMark],
        looks: [String: [UInt8]],
        minFadeMs: Int = 200
    ) -> [UInt8] {
        let marks = CueTimeline.sorted(unsorted)
        let width = looks.values.map(\.count).max() ?? 0
        let black = [UInt8](repeating: 0, count: width)
        let state = CueTimeline.state(at: t, marks: marks, minFadeMs: minFadeMs)
        guard let i = state.current else { return black }
        let target = looks[marks[i].id] ?? black

        var from = black
        if let p = state.previous {
            let prevFade = FadeTiming.effectiveFadeMs(marks[p].fadeMs, minFadeMs: minFadeMs)
            let prevRaw = prevFade <= 0 ? 1 : min(1, state.previousElapsedMs / Double(prevFade))
            from = mix(black, looks[marks[p].id] ?? black, marks[p].ease.progress(prevRaw))
        }
        return mix(from, target, marks[i].ease.progress(state.rawProgress))
    }
}
