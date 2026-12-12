# 01 · Show-safety fixture isolation

**Problem.** A show is built weeks ahead, then the week of the show someone patches two more lights. In many lighting tools, a new light silently joins every saved cue (often at an "average" color), so a rehearsed show changes without anyone editing it.

**Rule.** Adding a light must never change an existing show.

- A cue that lists lights leaves every light it does not list **off**. No fallback color.
- Built-in "all lights" looks only paint lights that were part of the rig when they were set up. Newly patched lights default to `inBuiltInLooks: false`.
- A spot that a look opts out of is **untouched** (its channels are not claimed), which is different from **off**.
- Patching refuses duplicate IDs, out-of-universe addresses, and overlapping channel ranges.
- One resolver (`LookResolver`) feeds every output path, so live output, scrubbing, the 3D room preview and the cue editor can't disagree.

| File | What it does |
| --- | --- |
| [`Fixtures.swift`](Fixtures.swift) | Fixture kinds and footprints, the `Rig` with patch safeguards |
| [`LookResolver.swift`](LookResolver.swift) | Look → per-light output → sparse DMX frame |
| [Tests](../../Tests/01-show-safety-fixture-isolation/) | New lights stay dark, old lights are byte-identical, saved show JSON is unchanged |
