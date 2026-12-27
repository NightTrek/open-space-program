# Compare live and rehearsed approaches

## Load the draft

1. Roll out Spire in a fresh sandbox. Open **Flights → Practice docking** and keep Plover and Beacon House. Enter `800` m for the gap. Choose **Create two flights**, then **Range → Flights → End approach**.
2. Open **Flights → Pair flights → Plan approach**. Leave the range paused. Keep the 60 s delay, 210 s flight time and 48 m stop distance. Choose **Rehearse**, then **Load both burns**.
3. Click **Live**. The time beside **Approach target** should match Plover’s current age. Press **Tab** to focus **Rehearsal**. The underline should stay on **Live** until you press **Enter**. The camera and measurements should now show the prediction at T+273.65 s.
4. Read the line below the propulsion figures and hover **New rehearsal**. Choosing it once closes the comparison and unlocks the three fields. Both burns stay in the draft. The range clock should still read zero.

![Rehearsal selected on the loaded draft. The camera shows the predicted gap. The note below the supply numbers says both burns will stay in the draft.](draft.png)

## Replace the schedule

Try `-2` for the flight time and choose **Rehearse**. The planner should ask for a positive time. Restore `210`, choose **Rehearse** and use **Stop rehearsal** while the calculation runs. The original draft should remain in the burn schedule.

Start the rehearsal again. Check the replacement warning below the camera and the description on **Replace schedule**. Choose it to load a new unarmed draft. Press **Tab** to focus **Arm**. The burns should stay unarmed. Press **Enter** to arm them.

![The new rehearsal is ready. The warning reports two scheduled burns and the highlighted action offers to replace the schedule.](replace.png)

## Inspect the armed flight

After arming, the camera returns to **Live**. Click **Live**, then press **Tab**. The amber outline follows keyboard focus to **Rehearsal**. The underline stays with **Live**.

![Live selected at time zero with Rehearsal focused. The next action advances the range to handoff.](armed.png)

To check the clock, choose **Advance to handoff**. Switching to **Rehearsal** lets you inspect the prediction while all flights advance. Choose **Pause** before handoff to stop the range clock. Choosing **New rehearsal** now keeps the remaining burns armed and returns the view to **Live**. Closing the comparison also removes the handoff shortcut. To try the [full docking sequence](../../17-docking.md), leave the comparison open and resume with **Advance to handoff**.

## Verification

Run from the project root with Godot 4.7.2. The rendered run needs a display.

```sh
python3 tools/check.py --suite approach_menu --phase-timeout 0
python3 tools/check.py --suite approach_menu --rendered --phase-timeout 0
python3 tools/check.py --suite approach_day --phase-timeout 0
python3 tools/verify.py --suite approach_framing --phase-timeout 0
```

On `9e582521`, 18 of 46 checks passed. The first failure was `APPROACH_MENU.draft.action` at range time zero. **New rehearsal** still offered to “Test the two burns on independent copies” and its accessibility description was empty. The original planner already preserved both the draft and the armed schedule when the comparison closed.

The focused test compares complete flight and burn snapshots exactly. It sends **Advance to handoff**, the view change and **Pause** in one frame so the same tick can be compared. All 55 checks in the separate `approach_day` test passed. It flew the transfer to the predicted handoff at T+273.654 s using 1.940 kg of propellant, checked both vehicle snapshots, saved during alignment, restored the locked pair and released the collars.

All 46 focused checks and all 58 rendered checks passed. At 1280 × 800, the note fits below Plover’s propulsion figures with no clipping. The native tooltips in the draft and armed frames shade part of the selected view’s underline. Its contrast against the adjacent button is 8.94:1 in the clear and at least 3.39:1 under the tooltip. The amber ring stays on the focused button. Move the pointer off the buttons to dismiss the tooltip and see the full underline.
