# TechDeck Architecture

[![CI](https://github.com/psalt21/techdeck-architecture/actions/workflows/ci.yml/badge.svg)](https://github.com/psalt21/techdeck-architecture/actions/workflows/ci.yml)

**TechDeck is a native macOS live show-control deck, with an iOS / iPadOS companion remote, that I designed and built to run audio, lighting and cues for live stage performances.** One operator runs multi-act shows from a single timeline: `AVAudioEngine` playback and live mics, DMX lighting cues with fade-in ramps, show notes, and a stage remote that stays in sync over the local network. The production repository stays private because it holds real show files. This repo documents the architecture, the UI, and four core patterns as standalone, tested Swift.

> **Why it's here:** it shows the same engineering habits as my delivery work, in a very different domain: real-time audio and lighting state machines, deterministic show-safety invariants that are enforced by tests, and a shared Swift core that keeps a Mac host and its mobile remote from drifting apart.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/diagrams/system-architecture-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="docs/diagrams/system-architecture-light.png">
  <img alt="TechDeck system architecture: a macOS host is the source of truth. Its SwiftUI show timeline and operator UI sit above a Show Director state machine and a pure Cue Engine. Below them, the audio graph runs timeline lanes through AVAudioEngine, a matrix mixer and HAL output, with mics coming in through a lock-free ring buffer, and the lighting path runs a look resolver, a 40 Hz DMX effect engine, a serial writer and a USB-DMX interface. Versioned snapshots go out over a Bonjour LAN link with length-prefixed JSON to a shared TechDeckCore package, an iOS and iPadOS stage remote, and a zero-install web remote. Commands come back as intent only. Realtime safety rules run along the bottom." src="docs/diagrams/system-architecture-light.png" width="100%">
</picture>

## What it solves

| | Problem | How TechDeck handles it |
| --- | --- | --- |
| 🎚️ | **Live audio can't glitch** | `AVAudioEngine` in manual-rendering mode behind directly owned HAL units. Nothing on the audio thread allocates, locks or touches the UI, and routing changes are matrix-mixer level moves, never graph reconnects. |
| 💡 | **Scrubbing a lighting timeline lies** | The look on stage is a pure function of the playhead. Landing mid-fade shows the crossfade part-way through, exactly as live playback would. |
| 🛡️ | **New gear quietly changes a rehearsed show** | Lights patched later stay dark in every saved cue until someone edits that cue. Patch safeguards refuse overlapping addresses. |
| ⏸️ | **Performers need the show to wait for them** | An explicit transport state machine pauses at each track end, holds through breaks, and stays at the end of the show instead of jumping to the top. |
| 📱 | **A Wi-Fi remote must never double-fire** | Versioned snapshots, intent-only commands, tap de-duplication, and a playhead extrapolated from a measured clock offset. |

## Product walkthrough

Sanitized UI views, rebuilt from TechDeck's real SwiftUI layouts and palette with fictional show data (`Autumn Showcase`, `Track 01 — Neon Skyline`, `Stage Left Wash`).

![macOS show timeline for the fictional Autumn Showcase. Lanes for Playhead, Sections, Audio, Cues and Notes run left to right. Two audio rows show Track 01 Neon Skyline crossfading into Track 02 Paper Lanterns, then Track 03 Last Light. Each lighting cue on the Cues lane is a fade-in ramp followed by a solid bar, with red hold dots for Intermission and Bow. A red playhead sits inside the Front Key fade with a green lookahead window. Below, a cue feed shows Now, Up next, Note now and Next stop, plus a cue editor strip. The right panel shows master volume, two live mics with meters and faders, and a muted choir pair.](docs/screenshots/show-timeline-and-mixer.png)
<sub>**Show timeline & mixer:** multi-lane timeline with fade-in cue ramps, playhead lookahead, master volume, and live mic cards. The next stop is the end of Track 02, because Track 01 crossfades into it.</sub>

![Two iPhone screens of the companion app. The stage remote shows a synced connection, SHOW, SECTION and TRACK clocks, a playhead lookahead strip with cue marks over a waveform, transport buttons, four Cue Navigation buttons for previous and next cue at the start or end of its transition, the current cue with fade progress, and up-next cues. The second screen shows the note now, the next note, an Add Note at Playhead button, a top-down room lighting preview, and a grandmaster fader.](docs/screenshots/companion-remote-controller.png)
<sub>**Companion remote:** Cue Navigation (previous / next × start / end of the ramp), live show notes, room lighting preview, and a playhead that moves smoothly between snapshots.</sub>

## Cue lifecycle & show-safety invariants

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/diagrams/cue-lifecycle-and-safety-dark.png">
  <source media="(prefers-color-scheme: light)" srcset="docs/diagrams/cue-lifecycle-and-safety-light.png">
  <img alt="Cue lifecycle and show-safety invariants. Top: one lighting cue on the Cues lane. Before the first cue the rig is in blackout. The cue fires at its start edge, ramps up through an eased crossfade, and is fully revealed at its end edge, where the solid bar begins. A playhead mid-ramp shows 50 percent. The next cue crossfades from the look at its own fire time. Middle: the transport state machine, Stopped to Playing to Track-end pause to In break to End of show. Play from a track-end pause carries on, Play from a break enters the next act, and only Stop returns to the top. Bottom: four invariants: new lights stay dark, scrub equals live, pauses never go dark, and one tap equals one command." src="docs/diagrams/cue-lifecycle-and-safety-light.png" width="100%">
</picture>

## Core Swift patterns

Each pattern takes a real TechDeck design problem and its rules from the private codebase, pulled out into a standalone module. CoreAudio, AppKit and Network dependencies are removed, so the same `swift test` runs on Linux and macOS.

| Pattern | What it shows | Tests |
| --- | --- | --- |
| [`01-show-safety-fixture-isolation`](patterns/Sources/01-show-safety-fixture-isolation/) | One look resolver for every output path. Unlisted and later-patched lights stay off, opted-out spots are left untouched, and patch safeguards block overlapping or out-of-range addresses. Saved shows are byte-identical. | 9 |
| [`02-cue-fade-ramp-interpolation`](patterns/Sources/02-cue-fade-ramp-interpolation/) | Pure lighting state at any playhead: blackout before the first cue, eased fade-in ramps, crossfades from the previous look sampled at fire time, stable ordering for stacked cues, minimum-fade stretching | 10 |
| [`03-playback-hold-state-machine`](patterns/Sources/03-playback-hold-state-machine/) | Track-end pause detection (crossfade overlaps, skipped content, park-before-cue) and a multi-act transport: pause and hold the look, break, and an end of show that never wraps | 10 |
| [`04-companion-sync-protocol`](patterns/Sources/04-companion-sync-protocol/) | Length-prefixed JSON framing, a stale-snapshot gate keyed on revision and host session, forward-compatible decoding, Cue Navigation, tap de-duplication, playhead extrapolation | 13 |

```bash
cd patterns
swift test        # 42 tests (XCTest) · Linux and macOS · Foundation only
```

## Stack

Swift · SwiftUI · AppKit · `AVAudioEngine` / CoreAudio HAL · Accelerate · DMX512 over USB serial · Bonjour + `Network.framework` · XCTest · GitHub Actions

<sub>This repository contains documentation and extracted patterns only. It has no production code paths, show files, or credentials. All show, track, cue and fixture names are fictional. More of my work: [github.com/psalt21](https://github.com/psalt21). MIT licensed.</sub>
