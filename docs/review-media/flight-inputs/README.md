# Open Orbit input reviews

Watch how the same input behaves before and after each change. These silent recordings use scripted events in Godot 4.7.2 on Linux. Labels and captions sit outside the original 1280 × 800 viewport. The playback rate is 24 frames per second.

## Holding Stage while opening Flight centre

[33-second comparison](flight-view.mp4) · [Transcript](flight-view.vtt) · [Reproduce](reproduction.md) · [Review #267](https://github.com/NightTrek/open-space-program/pull/267)

**Initial flight view candidate.** Hold Stage on the pad and press F1. The original interface activates the first stage before the mouse comes up. Both buttons emit a signal, but only the old flight advances. On fresh launches, both vehicles reach the same orbit. At T+366 s, the candidate switches between its map, compact controls and detailed panel with the flight still paused.

The baseline is [949f376f](https://github.com/NightTrek/open-space-program/commit/949f376f9451b5b9e423babda707e93dbd220090). The candidate is [2fe36797](https://github.com/NightTrek/open-space-program/commit/2fe367979222c8bbd7f6e9e0b52d7727b9fc9fca) on that base, tree `c76425e83c5963c3a631f842fb9df557f96e12a0`. This comparison covers the version affected by the [Atlas and Planner interaction](https://github.com/NightTrek/open-space-program/issues/269) and excludes that path. The takes passed 25 and 27 native checks.

[Launch](pad.png) · [Ascent at T+55 s](flight.png) · [Orbital map](map.png) · [Detailed panel](panel.png) · [Frame times](timestamps.tsv) · [Input measurements](measured-inputs.json)

## Escape while holding Play

[18-second recording](burn-release.mp4) · [Transcript](burn-release.vtt) · [Reproduce](burn-release.md) · [Review #262](https://github.com/NightTrek/open-space-program/pull/262)

This is the production sandbox. At T+2 s, Escape used to start the clock while the mouse was still down. With the correction, the flight stays paused through release. A separate deliberate release still starts playback once in both builds.

[Frame measurements](burn-release-trace.md) · [CSV](burn-release-trace.csv) · [All 56 outcomes](burn-release-checks.csv)

The same headless test on both trees exposed 15 failures before the change. All 56 passed on the merge. The rendered suite passed all 56 as well. The recording covers the Escape and deliberate Play paths.

## Keeping a selected time on the map

[25-second recording](map-pin.mp4) · [Transcript](map-pin.vtt) · [Reproduce](map-pin.md) · [Review #263](https://github.com/NightTrek/open-space-program/pull/263)

**Optional test host only.** A step of 0.125 s carried the same delay to a different instant. Plan burn used to open a draft at that later time. It now waits for the pilot to select a point again. Neither run scheduled or armed a burn.

[Input and state samples](map-pin-inputs.json) · [All 331 outcomes](map-pin-checks.csv)

With the same expanded test, the topic branch’s parent had 29 failing headless checks and the later main parent had 31. The extra failures were the fresh pin and ensuing draft on the moving wide map. The merge passed all 331 headless and 333 rendered checks. The CSV files report each check ID and outcome. They contain no flight saves or workstation logs.

[File checksums](SHA256SUMS)
