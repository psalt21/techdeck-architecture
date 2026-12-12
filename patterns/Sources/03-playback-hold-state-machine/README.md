# 03 · Playback hold state machine

**Problem.** Live theater playback is not a playlist. Performers need the show to wait for them at the end of each song, hold the break look through intermission, and never jump back to the top when the final song ends (an audience sees that). Doing this with ad-hoc timers and flags leads to double-fires, missed stops, and a playhead that drifts past where it should have parked.

**Rule.** The transport is a small, explicit state machine.

- **Track-end pause:** playback parks *exactly* on each track end and waits for Play. The look stays up; effects keep running.
- A track end inside a **crossfade overlap** is not a stop (the music carries on). **Skipped** tracks and skipped ranges never stop the show.
- A cue sitting on a track end does **not** replace the pause: the show pauses first, and Play runs the cue.
- **Breaks:** the end of an act with an intermission holds in `inBreak` until Play, which enters the next act.
- **End of show:** the transport stays parked at the end on the final look. Play is a no-op; only an explicit **Stop** returns to the top.

| File | What it does |
| --- | --- |
| [`TrackEndPause.swift`](TrackEndPause.swift) | Pure stop detection: which track ends park, and when a tick crosses one |
| [`ShowTransport.swift`](ShowTransport.swift) | Multi-act transport: playing → paused at track end → break → end of show |
| [Tests](../../Tests/03-playback-hold-state-machine/) | Overlaps, skips, park-before-cue, breaks, end of show that never wraps |
