# Starting the clock after ignition

On Spire, **Enter** lights Towline. The rocket stays on the pad while the flight clock is paused. To continue a manual launch, choose **1× beside Pause**. Pressing Enter again can release the booster.

## Try it on Vela

1. In a fresh profile, roll out the stock Spire. Leave Guide off and Pause selected.
2. Press **Z** for full throttle. Check that the next stage is 00. Press **Enter once**.
3. Read the short line above Guide. Press **F3** and look below the clock buttons. Check the Stage 0 event, the 100% throttle request and the measured 0.00 kN. The Stage 1 button offers the *next* action in the staging sequence.
4. Return with **F3**. **X** clears the cue. **Z** restores it without staging again. Choose **1×** at the upper left. The cue clears as the clock starts. On this flight thrust builds, fuel drops and Spire lifts off.

## Paused at local T+0

The four links open original 1280 × 800 Godot frames. The before run used [26de50e3](https://github.com/NightTrek/open-space-program/commit/26de50e37216ef684f35c514c321bdab6b1abb77) with the same new test and suite registration.

| View | Before | After |
| --- | --- | --- |
| Compact | [Manual](before_compact.png) | [Manual · Lit → 1× by Pause](after_compact.png) |
| F3 | [Interval help](before_panel.png) | [Engine lit. Select 1× beside Pause to start the clock.](after_panel.png) |

Only the two lines change. The compact text occupies 191 of 210 px and the F3 text 319 of 385 px. In this Linux X11 run the compact images differ by 1,131 pixels, the F3 images by 2,127. The four control images before ignition and after Cut match byte for byte across builds.

## Repeat the checks

Use Godot 4.7.2 and a display for the second command.

```sh
python3 tools/check.py --suite ignition_cue
python3 tools/check.py --suite ignition_cue --rendered
```

The first failing check on the original build was `PROGRAM.ignition.lit.compact`. Fifteen checks failed in each mode. The updated run passed 116 headless and 122 rendered, including six captures. The same flow starts a second flight after the first has advanced, checks its local clock at zero and tests the handoff to Guide. It checks the accessible names exposed by Godot. Screen reader output still needs a listening test.
