# 04 · Companion sync protocol

**Problem.** A stage manager runs the show from a phone or iPad on the venue Wi-Fi while the Mac drives audio and lights. Wi-Fi drops packets, reorders them, and adds latency, and one finger on a phone fires both `touchend` and `click`. A remote that double-steps a cue, rolls back to an old state, or shows a lagging playhead is worse than no remote.

**Rule.** The Mac is the single source of truth. The remote renders versioned snapshots and sends intent-only commands.

- **Framing:** 4-byte big-endian length + JSON. Partial frames wait for more bytes; a bad frame is dropped alone; an impossible length clears the stream.
- **Versioned snapshots:** `SnapshotGate` drops stale or out-of-order revisions and resets on a new host session. New fields decode with defaults (`decodeIfPresent`), so phone and Mac can update at different times.
- **Commands, not state:** the remote asks (`play`, `jumpToCue(next:edge:)`, `seekMasterSeconds`, `addNote`); the host decides.
- **Cue Navigation:** previous/next × start/end of the fade-in ramp, stepping by index when parked on the focused cue so stacked cues step cleanly, and wrapping at the ends.
- **One tap, one command:** `TapGate` swallows the click that follows a touchend.
- **Smooth playhead:** extrapolated from one sample with a round-trip clock offset, clamped at the next stop so it never runs past a track-end pause.

| File | What it does |
| --- | --- |
| [`Models.swift`](Models.swift) | Snapshot, cue summary, commands, wire envelope (Codable, forward-compatible) |
| [`WireFraming.swift`](WireFraming.swift) | Length-prefixed framing and the stale-snapshot gate |
| [`RemoteControl.swift`](RemoteControl.swift) | Cue Navigation, tap de-duplication, playhead extrapolation |
| [Tests](../../Tests/04-companion-sync-protocol/) | Framing edge cases, revision ordering, back-compat decode, navigation, taps, clock |
