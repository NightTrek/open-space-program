# One held key, one flight command

Evidence for [#295](https://github.com/NightTrek/open-space-program/pull/295) and [#286](https://github.com/NightTrek/open-space-program/issues/286).

[16-second native before/after comparison](Open-Orbit-Pilot-Press.mp4) · [Before result](before.png) · [After result](after.png) · [All 284 ordered regression records](pilot-press-results.json)

Both recordings start with stock Spire paused at T+0, Stage 00, 25,700.0 kg of propellant. The original pad screenshots were byte-identical. Watch the stage button at the bottom left and propellant at the right. One Enter hold previously completed both stages at tick zero; now only Stage 00 fires, leaving Stage 01 available. No game time passes.

| Observation | Before | After |
| --- | --- | --- |
| Start | Stage 00; 25,700.0 kg | Stage 00; 25,700.0 kg |
| End of one hold | Stages complete; 5,700.0 kg | Stage 01; 25,700.0 kg |
| Clock | Paused T+0 | Paused T+0 |
| Centre altitude | 11.3 m | 6.0 m |

## Native reproduction

- Before: [main 194d845](https://github.com/NightTrek/open-space-program/commit/194d8452707b4d4182aa57b5234b8a50888be268).
- After: [main a828cd6](https://github.com/NightTrek/open-space-program/commit/a828cd6f7f55bab9186f972f6fe61947a6dc9399). The native test used GitHub's combined commit `f8fe5e8ea732875d967a3b335e3a9ad7c014282b`; the two commits have identical Git tree `41910722e5365a8052a731d8b801163448d60dab` and ordered parents.
- Godot 4.7.2 stable official Linux binary, checked against the archive SHA-512. Private X11 dummy display, 1280 × 800, Mesa llvmpipe, fresh disposable profiles, repeat delay 660 ms and rate 25 Hz. No change to source or project input settings for the native comparison.

Roll out Spire without starting the clock or selecting a cockpit control. In a disposable Linux/X11 test harness, briefly suspend the game process immediately before injecting one Enter key-down using XTest. Resume the process about 1.4 seconds later, and send one key-up after about 1.8 seconds total. Observe the actual HUD. This deliberately simulates a delayed event drain; do it only in an isolated test session. The input injector sent exactly one down and one up on each build; its monotonic readings relative to the down were:

| Build | Down | Resume event drain | Up |
| --- | ---: | ---: | ---: |
| Before | 0.000 s | 1.401 s | 1.801 s |
| After | 0.000 s | 1.401 s | 1.801 s |

The X server generated repeat events between these edges. This independent recording did not instrument Godot callbacks; for native callback counts, repeat-disabled controls, and deliberate same-frame taps, see the [original engineering replay in #295](https://github.com/NightTrek/open-space-program/pull/295). The 16-second file joins two eight-second real viewport recordings without modifying their playback rates; only the heading above each viewport is added. No audio. The initial snapshots match, and each ending shown in the clip matches the corresponding native still.

## Independent registered regression

Copy only `tests/sandbox/pilot_press.gd` and `tests/suites/sandbox/pilot_press.json` from the merged tree into the old checkout; do not copy product code. Import both projects with Godot 4.7.2 and run these commands against fresh isolated profiles:

```sh
python3 -B tools/check.py --suite pilot_press --phase-timeout 0 --jobs 1
python3 -B tools/check.py --suite pilot_press --rendered --phase-timeout 0 --jobs 1
```

| Test | Before | After |
| --- | ---: | ---: |
| Headless | 56/71 (exit 1) | 71/71 (exit 0) |
| Rendered X11 | 56/71 (exit 1) | 71/71 (exit 0) |

All 56 previously passing cases are identical as JSON records in each comparison; the ordered case IDs and expected values are identical across revisions. Headless and rendered case records also match within each revision. The first failing case is `PROGRAM.pilot_press.enter.once`, actual `[-1, 2, 0, 0.0, 0.0]` before, `[1, 1, 0, 0.0, 0.0]` afterward (next stage, pieces, tick, clock, rate). `enter.commands` is `['stage','stage']` before versus `['stage']` after. `clock.once` is 0.0 versus 1.0; deliberate `taps.second` still has the same two pieces in both builds. The [sanitized records](pilot-press-results.json) retain the complete observations, including the 15 red cases before the fix. No test expectations were changed.

The native clip shows Enter, not Space; Space and deliberate second taps are covered by the registered reports and the linked engineering replay. There is no claim of a hardware-keyboard test or a fix for application reactivation: [#293](https://github.com/NightTrek/open-space-program/issues/293) remains separate. These files are evidence only; removing this directory does not affect the game.
