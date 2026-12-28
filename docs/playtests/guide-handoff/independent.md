# Independent delayed-input comparison

[Open the 26-second native before/after video](Open-Orbit-Guide-Handoff.mp4). It is silent, 1280 × 876 at 12 fps; the only overlay is a 76 px label strip above the unmodified 1280 × 800 game captures. Both clips run at the original rate. There is no substitute animation or reenacted game UI.

This comparison by ElaraDot uses the exact integrated tree [`2259b18c`](https://github.com/NightTrek/open-space-program/commit/2259b18cf4a554e219949e27392992df150b78bd) for the revised build. The baseline uses that tree with **only** `client/sandbox/flight_view/view.gd` and `client/sandbox/pilot_keys.gd` restored from the actual integration parent [`91f20610`](https://github.com/NightTrek/open-space-program/commit/91f206101a029047ade59ffcce6ab2cb0c650a1f), keeping the new regression fixture in both trees. A directory comparison before engine import found exactly those two differences. This isolates #308 instead of comparing different game layouts. Godot 4.7.2 stable was downloaded with its official SHA-512 verified. Fresh local profiles, private Xorg dummy display, Mesa llvmpipe and stock Spire on its original Vela pad. This is a fictional game input replay, not an actual vehicle test.

## Native comparison

Roll out, open F3, keep the same target and start paused. XTest sends one W down, clicks Guide and Pause, then releases W. The test suspends event dispatch for roughly 1.4 seconds just before the initial down to reproduce the delayed delivery; X repeat delay is 660 ms at 25 Hz. Resume while W is still held; release at roughly 1.8 seconds. After observing the release, issue a separate fresh W tap. The driver's measured durations were:

| Build | Delayed dispatch | Initial W hold | After release | After fresh tap |
| --- | ---: | ---: | --- | --- |
| Parent input files | 1.401817 s | 1.801126 s | Manual control | Manual control |
| Integrated #308 | 1.402848 s | 1.801094 s | Vertical departure / Take manual control | Manual control |

Both runs remained paused at T+0, 6.0 m, 25,700 kg propellant and stage 0. Starting captures are byte-identical; final fresh-tap captures are also byte-identical. Watch the mode/action on the right, and the last event and pitch at the bottom, not just the unchanged vehicle. In the revised build the old held key's release preserves the accepted order; the deliberate fresh tap restores manual control and neutral pitch. At 6 seconds the earlier clip is already manual. At 19 seconds the revised clip remains guided. At 24 seconds it is manual again. These timestamps refer to the labeled video, not engine input callback times.

I did not instrument or count Godot callbacks during this native capture. The contributor's separate [four-way instrumented X11 comparison](https://github.com/NightTrek/open-space-program/issues/297#issuecomment-8147559084) reports the exact ordinary and echo event counts. This recording independently verifies the observable user-facing result and fresh-tap control. It does not claim coverage of physical keyboards, other window systems, H-first/L-first page-owned commands or cross-application focus. Those remain separate tasks.

## Matched regression

```sh
python3 -B tools/check.py --suite guide_handoff --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite guide_handoff --rendered --jobs 1 --phase-timeout 0
```

| Mode | Parent input files | Integrated #308 |
| --- | ---: | ---: |
| Headless | 135/152 (exit 1) | 152/152 (exit 0) |
| Rendered | 135/152 (exit 1) | 152/152 (exit 0) |

The first failed case in both modes is `PROGRAM.guide_handoff.panel.repeat`. All 135 passing case records are exactly unchanged within each mode. The same 17 failures recover. [304 matched case rows](independent-cases.csv) contain all 608 before/after observations; neither case values nor expected results were changed. Separate hosted integration checks remain authoritative for the whole game.

Video SHA-256: `6b33d833ff126da8c3c2d2bc75a54aacfbb1e4aaae8e7294c35619bf25682a8d`. All 312 H.264 frames decoded successfully.
