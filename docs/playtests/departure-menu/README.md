# Fly east from Vela

Use a disposable sandbox. For each launch route, start with a fresh **Spire** at **Vela** and choose **Roll out**.

- On the flight deck, **Guide to orbit** starts the clock at **1×** on success.
- For a paused launch, press **H** to open **Orbital departure**. Keep **Height** at 150 km. Complete the checks below before starting the clock.

![Spire on Vela with E 90° underlined, the compass pointing east and Guide to orbit highlighted](ready.png)

## Choose a bearing

Enter degrees clockwise from north in **Bearing**. Press **Enter** or **Esc** to leave the field before using flight shortcuts.

- Try `89.99` and `89.999999`. Neither selects a preset, even when the compass caption rounds to 90.00°.
- Try `450` for east, `-90` for west and `360` for north. Check the underline after each entry.
- Enter `invalid` and choose **Guide to orbit**. The notice should request a finite compass bearing.
- Click **E 90°** or focus it and press **Enter**. Check for the underline and the accessible description “Selected direction”.

## Arm and fly

1. Use **Tab** and **Shift+Tab**. Focus should reach all four directions and **Guide to orbit**, skipping **Manual control** and **To insertion**.
2. Focus **Guide to orbit** and press **Enter**. Focus moves to **Play**. Check for T+0, zero thrust, locked but readable **Height** and **Bearing**, and **Plane tangent 90.00°**.
3. Cycle both ways again. Focus should reach **Manual control** and **Play**, skipping the four directions, **Guide to orbit** and **To insertion**.

![Paused vertical departure with the request locked at 150 km and 90°, Manual control available and Play highlighted](armed.png)

Choose **Play**. **Space** also works outside the header and text fields. For an outside view, choose **Flight** (**H**) while paused, then **1×**.

## Check simultaneous ignition and separation

1. Arm a fresh Spire at Vela in **Orbital departure**. Set the interval beside **Play** to `1` and choose **Advance s**. Check for thrust when the clock pauses again.
2. Hover over **Stage** without clicking. The notice and tooltip should say “Stage activates an engine and drops a branch.” Kite and the Fallow 160 release share stage 1. The tooltip also warns that an accepted command cancels guidance and cuts throttle. Check the same takeover warning on **Retract** or **Deploy** (**G**).
3. Choose **Play**. During powered flight at **1.0×**, press **X** for **Cut**. Expect manual control and **Demand 0.0%**. Time keeps advancing, the button reads **Pause** and the advice stops asking you to play. Pause promptly. Check that the directions and **Guide to orbit** are reachable again.

## Check separation alone

In **Assembly**, choose a fresh Spire and select **Skein** under **Site**. In **Stages**, select **Towline**, set **Stage number for selection** to `2` and choose **Apply**. Repeat with **Fallow 160** at `0`. Keep **Kite** at `1`. Choose **Roll out**, then press **H**.

**Stage** should be available without a highlight. Both the notice and tooltip should say “Stage drops a branch without starting an engine.” Check that the vehicle stays intact until you click **Stage** once while paused. Choose **Flight**, then **Flights**. Expect a detached booster and no ignition. Select the primary vehicle for guidance.

## Check Arch on Skein

1. In **Assembly**, choose **New rocket** in the vertical bay. Search for **Wayfinder**, select it and choose **Place first part**. Search for **Arch**, select it, choose **Below**, then **Attach part**. Choose **Skein** under **Site**. Choose **Roll out** and press **H**.
2. Leave time paused. **Stage** is available without a highlight. Check the notice and tooltip for “Stage lights a solid motor that cannot restart.” **Cut** cannot stop a lit solid motor.
3. Choose **Stage** once. Check for “Solid motor lit. Play starts thrust.” **Active stage Δv** now has a value, while **Thrust** stays at **0.00 kN**.
4. **Guide to orbit** remains available without a highlight. Its tooltip and accessible description should explain the restart requirement. Click it. The notice must change to “Guidance unavailable. Airless insertion needs an active stage that can cut and restart.” Verify manual control, unchanged fuel and a paused clock.

## Check an empty Arch

1. Return to **Assembly**. Select **Arch**, open **Adjust** and leave **Part active** selected. Set **Fuel fill / %** to `0` and choose **Apply changes**.
2. Roll out at **Skein** and press **H**. Check **On board 0.00 kg**. The advice, **Guide to orbit** tooltip and accessible description should all say “Load propellant before departure.”
3. Check that **Stage** and **Guide to orbit** are both available without a highlight. Leave them untouched. Return to **Assembly**, switch **Site** to **Vela** and repeat the check.

## Other launch conditions

- For stock Spire at **Skein**, roll out, press **H**, keep 120 km and choose **Stage**. **Guide to orbit** should now arm the pilot. **Play** starts flight.
- On a fresh Spire at Vela, press **T**, choose **Engage hold**, then press **T** and **H**. Check the controller replacement warning. **Full thrust** (**Z**) and **Cut** (**X**) leave hold active. Choose **Manual control** to release it.
- A docked vehicle must release its joint before independent steering.

## Repository checks

The screenshots show a local integration preview including [Flight centre #108](https://github.com/NightTrek/open-space-program/pull/108) and [power controls #115](https://github.com/NightTrek/open-space-program/issues/115). Physical controller and assistive technology testing remains open.

Run these from the repository root. The checks run headless except for the last command, which needs a display for the 1280 × 800 captures.

```sh
python3 tools/check.py --suite departure_menu --phase-timeout 0
python3 tools/check.py --suite relaunch_controls --phase-timeout 0
python3 tools/check.py --suite relaunch_authority --phase-timeout 0
python3 tools/check.py --suite relaunch_readings --phase-timeout 0
python3 tools/check.py --suite relaunch_heading --phase-timeout 0
python3 tools/check.py --suite relaunch_frames --phase-timeout 0
python3 tools/check.py --suite departure_menu --rendered --phase-timeout 0
```
