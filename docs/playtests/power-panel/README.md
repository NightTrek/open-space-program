# Check the flight power panel

Run `godot --path .` at 1280 × 800. Start with Spire in the vertical bay.

![Spire on the pad with Guide to orbit highlighted below the 150 km target. Stage 0 is a separate command below the throttle.](spire.png)

This capture includes the companion navigation changes from [#108](https://github.com/NightTrek/open-space-program/pull/108). The checks below focus on the right side of the flight deck.

1. Choose **Roll out**. On the right, **Guide to orbit** should stand out above **Stage 0**. Tab through the controls and look for the amber focus ring. Hover **Manual** and check that the target stays clear. Only a clipped status shows a tooltip. If a text field has focus, press **Escape** to leave it before using flight shortcuts. Press **H** to open and close **Departure**.
2. Set the orbit target to 165 km and choose **Guide to orbit**, then **Pause**. Check that the read-only target remains legible. Click the gold **Take manual control** button and check that the target is editable again.
3. Use **Assembly bay → Roll out** for a fresh, paused Spire. Click **Secure**, then **Release**. Press **Z** for full throttle and click **Stage 0**. Enter 5 seconds and choose **Advance**. Check thrust, flow and propellant. Click **Secure**, then **On contact** to arm and disarm capture. Both tooltips should explain that capture requires propulsion off.
4. Click **Stage 1** and check for **Staging complete**. Press **X** to cut throttle. On vehicles with solid motors, a lit motor keeps burning. Press **P** and click **Cut chute** to toggle the parachute command. In **Flights**, select the detached stage and check that guidance is unavailable.
5. Choose **Assembly bay → Aircraft bay → Roll out** with Swift. **Stage 0** now stands out. Press **R** to open and close **Runway**. Use **G**, **F** and **B** for gear, flaps and brakes. Click each control to reverse it. Click **Damp**, switch to Spire and back in **Flights**, then click **Damp** again.

An underline marks an active setting. The tooltip describes the command. A gear command can be set even on a rocket with no landing gear.

**Caution during guided ascent.** Hover over **Gear** before taking manual control in step 2. Even on Spire, an accepted switch command cancels ascent guidance and cuts throttle. Lit solid motors keep burning.

## Take manual control of Swift

1. With Swift paused after step 5, press **R**. Choose **Circuit → Engage circuit** and press **R** to return to flight. Hover over **Stage 0**. Its warning should say the command releases the aircraft pilot. Click it. Check for **Staging complete** and manual control.
2. Press **R**, select **Circuit → Engage circuit** and press **R** again. Enter 1 second and choose **Advance**. The throttle should now be above zero and the clock paused.
3. Hover over **Gear** and read the warning. Note the throttle, then click **Gear**. The aircraft pilot releases control, the gear setting changes and the throttle stays where it was. Check that the warning clears.
4. Engage the circuit once more and return to flight. Choose **Cut** while paused. Check for manual control, zero throttle and zero thrust. The clock and the amount of propellant should be unchanged.

## Reproduce the checks

```sh
python3 tools/check.py --suite power_panel --phase-timeout 0
python3 tools/check.py --suite flyline_ui --phase-timeout 0
python3 tools/check.py --suite relaunch_controls --phase-timeout 0
python3 tools/check.py --suite power_panel --rendered --phase-timeout 0
```

The rendered run captures `power_rocket.png`, `power_takeover.png` and `power_aircraft.png`.
