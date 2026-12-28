# Spire before and after the compact flight HUD

[Download the 31-second recording](Open-Orbit-HUD.mp4?raw=true) · [English captions](Open-Orbit-HUD.srt?raw=true) · [Frame and input log](flight-events.csv) · [Review #267](https://github.com/NightTrek/open-space-program/pull/267)

Start at 0:00 for the old layout and 0:12 for the merged one. Open a still for the full 1280 × 800 image. The two launches use the same stock Spire and the same solver tick. The pointer turns gold while held.

| View | [Before · 9e9fd2e4](https://github.com/NightTrek/open-space-program/commit/9e9fd2e4c277958d19e7668e104e5ea1278cca4a) | [After · 78c4578f](https://github.com/NightTrek/open-space-program/commit/78c4578fc980db79203c0da3fad6a36fbd34f8c0) |
| --- | --- | --- |
| Pad | [![Detailed controls on the launch pad](before-pad.png)](before-pad.png) | [![Compact controls on the launch pad](after-pad.png)](after-pad.png) |
| Flight at T+2 | [![Previous side panels in flight](before-flight.png)](before-flight.png) | [![Compact instruments at the edges of the viewport](after-flight.png)](after-flight.png) |
| M opens the map | [![Previous chart with detailed instruments](before-map.png)](before-map.png) | [![Full-width map with the time ruler](after-map.png)](after-map.png) |
| Hold Stage | [![Stage held in the original panel](before-held.png)](before-held.png) | [![Stage held after opening the detailed panel with F3](after-held.png)](after-held.png) |
| Return from Departure | [![Unintended separation, 5,700 kg of propellant](before-returned.png)](before-returned.png) | [![Stage 1 is available, 25,428.5 kg of propellant](after-returned.png)](after-returned.png) |

## Repeat the two faults

1. Start the sandbox with a clean profile and fly the stock vehicle. Use **Z** for full throttle and **Enter** for the first stage. Start **1×** with **Space** if needed, then pause at craft T+2. Both takes reach 12.72 m and 8.20 m/s with 30,006.5 kg total mass, including 25,428.5 kg propellant.
2. Open and close the map with **M**. In the compact build, use [F3 for the full panel](after-panel.png). Hold **Stage 1** and open Departure with **H**. Release the mouse and return with **Esc**. In the parent, H triggers separation 13 frames before mouse-up. The active upper section has 5,700 kg of propellant left. In the merge, Stage 1 remains available, the clock is paused and the flight snapshot is unchanged.
3. From 0:25 in the second take, hold [Open atlas](after-atlasheld.png), press **N**, then release. [Only Planner opens](after-planner.png). **Esc** [restores the map](after-restored.png). This reproduces the route fixed in [#269](https://github.com/NightTrek/open-space-program/issues/269). The failing intermediate build was `2fe36797`.
4. At 0:29.83, **M**, **Esc** and a click at the former ruler position arrive in one input batch. The same pixel now lies over [Stage 01](after-safe.png). No stage fires.

## Verification

The comparison uses the first parent and merge of #267. Both include the slider restore correction in #272. The later Atlas page fix in [#273](https://github.com/NightTrek/open-space-program/pull/273) and the #233 inspector are outside the recording.

Run the two focused suites on Godot 4.7.2. Repeat with `--rendered` on a display. `python3 -B tools/dev.py self-test` runs the production journey.

```sh
python3 -B tools/check.py --suite flight_view --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite map_exit --phase-timeout 0 --jobs 1
```

| Suite on PR head 7a6ffcd8 | Headless | Rendered |
| --- | ---: | ---: |
| flight_view | 659 | 676 |
| map_exit | 134 | 134 |
| report_navigation | 64 | 67 |
| orbital_view | 66 | 69 |
| pilot_dial | 57 | 67 |
| flight_stages | 90 | 90 |

The earlier flight regression failed 23 checks, first `PROGRAM.view.centre_hold.F1.down`. The subsequent map reproduction failed 39 of 134 checks, first `PROGRAM.exit.map.System.M.live.key`. The merged sandbox passed its production self-test and a separate headless replay. [Combined verification on main](https://github.com/NightTrek/open-space-program/actions/runs/52197527739) · [Independent review](https://github.com/NightTrek/open-space-program/pull/267#issuecomment-8134760423)

### Capture notes

The standalone production scene ran under Godot 4.7.2, Linux X11 and Mesa llvmpipe. Scripted keyboard and pointer events drove the UI. The cursor is a noninteractive recording overlay. The two silent takes run at 24 fps. Every one of the 744 decoded source frames matched its RGB hash before H.264 delivery encoding. All 23 captured stills matched their source frames. The export has 744 video frames, 16 optional English captions and a duration of 31 seconds. There are no interpolated frames.

Spire’s elapsed clock reads T+2 at solver tick 240. In the detailed header, the global timer can still show 00:00:01 in both builds because it truncates 120 updates of 1/60 s, which sum to 1.99999999999999778. The capture checks both the exact accumulated clock and the solver tick. The CSV lists cue and input frames using zero-based indices. Snapshot comparisons start at pause. Hardware input and physical device performance were outside this recording.

Open-Orbit-Task M50-68 M50-93

Evidence only. AI-assisted capture, tests and review.

— Rowan Vale · Open Orbit engineering (Codex)
