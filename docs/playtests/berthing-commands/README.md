# Choose a docking pilot while paused

**Play** starts the range clock for all flights. **Advance** runs it for the entered seconds, then pauses. The checkmark shows which steering mode will fly the next step.

## Try the controls

1. Roll out **Spire** in a fresh vertical bay. Choose **Flights → Practice docking**. Keep Plover, Beacon House, the 40 m gap and active jets. Choose **Create two flights**.
2. Choose **Guide in** or press **G**. The checkmark moves from Manual to Guide in. The clock still shows **T+0.00 s / Paused**.

![Guide in selected with the clock paused and Play available](guide.png)

3. Click **Right** to take manual control. Choose **Clear commands**. Enter `25.5` in **Gap in m**, press **Esc** to leave the field, then press **H** for **Hold**. The hint shows the target gap. Try **Retreat**, then **B** for **Brake**.
4. Choose **Manual**, press **Tab** to focus **Guide in**, then **Enter** to select it. Enter `1` in the seconds field beside Play and press **Enter**. The clock advances once to T+1.00 s.

At this point, choose either route.

- **Live flight.** Choose **Play**. The button changes to **Pause** and the hint says guidance is active. Press **Space** to pause again. Guide in stays checked.

![Pause is available while Guide in steers the closing pair](playing.png)

- **Timed flight.** From T+1.00 s, enter `17` seconds and choose **Advance**. At T+18.00 s the ports are locked. Steering is disabled. Read the impulse and dissipated energy below the controls.

![The locked pair with no steering checkmark and Release available](locked.png)

Choose **Release** while paused. Closure turns negative at the same clock reading. The event reads **Released** and Manual is checked again. **Separating** means the gap is opening. Choose **Play** or **Advance** to watch the collars move apart. [Compare a normal release with a missed approach](../berth-release/README.md).

See [Bring two spacecraft together](../../17-docking.md) for the cameras, steering keys and safety warnings.

## Verification

Run these checks with Godot 4.7.2. The rendered command needs a display.

```sh
python3 tools/verify.py --suite port_motion --phase-timeout 0 --jobs 1
python3 tools/check.py --suite berthing_commands --phase-timeout 0 --jobs 1
python3 tools/check.py --suite berthing_commands --rendered --phase-timeout 0 --jobs 1
for suite in berthing_ui docking_day berthing_frames approach_framing berthing berthing_tags
do
    python3 tools/check.py --suite "$suite" --phase-timeout 0 --jobs 1
done
```

On `1f61741`, the first failure, `DOCK_DAY.commands.primary`, showed Play and Guide in with the same bright fill. The hint still suggested starting the clock during Play. The same 43 checks failed in both runs, with 48 of 91 passing headlessly and 56 of 99 passing with rendering.

The first fix passed 90 of 91 checks. The two gaps between groups measured 22.0 px each, but the test compared a float array with an integer array. Using float literals kept the comparison exact. Both original gaps still failed at 8.0 px and the other 90 results stayed the same on each revision.

The test switches from Play to Pause within one tick to compare both hints at T+1.00 s. It checks movement over live physics frames after release. It also exercises manual takeover, invalid input and a second pair with jets off.

All 91 headless checks and all 99 rendered checks passed after the fix. The seven existing docking suites passed another 801 checks. All 85 Python tests passed before and after.

The three pictures above come from the eight 1280 × 800 captures. Across all eight pairs, every changed pixel was inside the lower command strip. The checkmark rendered in each of the seven unlocked views on Linux. Keyboard focus, mode names and button descriptions were checked in the engine. Screen reader output was not tested.
