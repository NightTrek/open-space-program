# Resume Spire without firing a stage

[Flight centre #519](https://github.com/NightTrek/open-space-program/issues/519) · M50-186

One controller press should only resume the flight. Watch the amber button at lower left. **Stage 00** means Towline is still waiting. **Stage 01** means the first stage has already fired, even though the clock reads zero.

## Try it in a disposable workshop

1. Roll out the stock seven-part Spire. Leave it paused on the pad. Open Flight centre with F1 and focus **Resume flight**.
2. Press A on a controller with no A binding to `ui_accept`. Keep it down. Use Tab until the flight view highlights **Stage 00**.
3. The replay sends a second A-down from the same controller before releasing it. A physical controller may only send one down per hold. Releasing by itself is harmless.
4. Check that Towline is still listed at stage 00, the flight is paused and the clock has not advanced. Release A and make a fresh press to fire the stage deliberately. Repeat on another fresh flight with **1×** instead of Stage.

## What changed

These are 1280 × 800 game captures from Godot 4.7.2 on Linux with X11 and simulated controller events. Both runs start from the same paused flight.

![Flight centre with Resume flight selected for Spire](resume.png)

Before the repeated down, **Stage 00** has focus. This frame matches on both builds.

![Spire on the pad with Towline ready and the clock paused](ready.png)

On the original build the repeat fired Towline. The button now offers **Stage 01**.

![Original after the duplicate input, showing Stage 01](before.png)

The revised build keeps Towline at **Stage 00**. This image matches the ready frame byte for byte.

![After the fix, Stage 00 is still waiting](after.png)

## Repeat the checks

```sh
python3 -B tools/check.py --suite centre_release --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite centre_release --jobs 1 --phase-timeout 0 --rendered
```

On [661561e0](https://github.com/NightTrek/open-space-program/commit/661561e0c04faa918ac9a7532eaf4a9cca779705) with just the new test and manifest, each mode passed 125/131. The first failure was `PROGRAM.centre_release.stage.repeat.activation`. A duplicate down could also start 1× or fire a stage after Back. With the change to `client/sandbox/centre/page.gd`, both modes passed 131/131. The checks cover a fresh tap, another controller, reconnection, Enter and an ordinary mapped confirmation. The separate screenshot replay passed 27/29 before and 29/29 after.

This change uses the existing per-device tracking for raw A. In a separate interrupted-input replay, a custom A binding to `ui_accept` could still activate the next control after a second down on both builds. The ordinary mapped confirmation in this suite does not test that interruption.
