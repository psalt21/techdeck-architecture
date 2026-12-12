# 02 · Cue fade-ramp interpolation

**Problem.** On the timeline every lighting cue is drawn as a fade-in ramp followed by a solid bar (fully revealed). Operators scrub constantly: back to rehearse a transition, forward to check a look, Play from a parked spot. If scrubbing restarts fades or depends on what happened before, the rig shows something live playback never would.

**Rule.** The playhead decides the look, deterministically.

- `CueTimeline.state(at:)` is pure: same cues + same time = same answer, whichever direction you got there.
- Before the first cue, the rig is in **blackout**.
- Landing inside a ramp shows the crossfade part-way through, from the previous look **sampled from black at the moment this cue fired**, so repeated scrubs never compound.
- Cues stacked on one instant keep their list order (stable sort); the later one wins.
- Fades under the minimum are stretched (a 30 ms snap still reads on LEDs); `0` stays a hard cut.
- Two easing curves: `linear` and `smooth` (ease-in-out sine).

| File | What it does |
| --- | --- |
| [`FadeMath.swift`](FadeMath.swift) | Easing, effective fade, cue ordering, pure lighting state at time `t` |
| [`LookMixer.swift`](LookMixer.swift) | Frame blending and the DMX frame at any playhead position |
| [Tests](../../Tests/02-cue-fade-ramp-interpolation/) | Blackout before first cue, ramp math, determinism under scrubbing, stacked cues |
