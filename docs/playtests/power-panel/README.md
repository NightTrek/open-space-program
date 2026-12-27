# Check the flight power panel

Run `godot --path .` at 1280 × 800 with Spire in the **Vertical bay**. Leave text fields with **Escape** before using shortcuts.

![Spire on the pad with Guide to orbit highlighted below the 150 km target. Stage 0 is a separate command below the throttle.](spire.png)

Both screenshots come from the combined sandbox with the navigation changes in [#108](https://github.com/NightTrek/open-space-program/pull/108). The focused test opens the flight deck on its own, so it leaves the top navigation area empty.

## Spire on the pad

1. Choose **Roll out**. **Guide to orbit** should stand out above **Stage 0**. Tab to check the amber focus ring. Hover over **Manual**. Only clipped status text should show a tooltip.
2. Press **H** for **Departure**. Keep 150 km and click **E 90° → Guide to orbit → Flight**. Guidance arms while paused. Check the read-only target is legible.
3. Hover over **Gear** until the native tooltip appears. Look for a dark, opaque box to the left of the panel. Keep the pointer still. The entire warning should fit without covering the switches or the time controls. Check for guidance cancellation, throttle cut and the lit solid motor exception. Hovering leaves **Take manual control**, **Stage 0** and the clock unchanged.
4. Move away to dismiss the tooltip. Set the interval to `1` second and click **Advance**. Once paused at full throttle, click **Gear**. Despite Spire having no landing gear, the underline clears, guidance cancels and throttle drops to zero. Time and fuel stay unchanged.
5. Choose **Assembly** in the top bar, then **Roll out**. Set 165 km. On the deck, **Guide to orbit** starts **1×** immediately. Click **Pause → Take manual control**. Check that the target is editable.

![Gear warning while Spire is paused under ascent guidance. An accepted command cancels guidance and cuts throttle. Lit solid motors keep burning.](gear.png)

## Manual staging

1. Choose **Assembly → Roll out** again. Click **Secure**, then **Release**. Press **Z** for full throttle and click **Stage 0**. Advance 5 seconds. Check thrust, flow and propellant.
2. Click **Secure → On contact** to arm and disarm capture. Both tooltips should explain that capture requires propulsion off.
3. Click **Stage 1** and check for **Staging complete**. Press **X** to cut throttle. Lit solid motors keep burning. Press **P**, then click **Cut chute**. In **Flights**, select the detached stage and check that guidance is unavailable.

## Take manual control of Swift

1. Choose **Assembly → Library → Swift → Roll out**. Stay paused. **Stage 0** should stand out. Press **G**, **F** and **B** for **Gear**, **Flap** and **Brake**. Click each to reverse it. Click **Damp**, switch to Spire and back in **Flights**, then click **Damp** again.
2. Press **R** for **Runway**. Leave **Activate stage 0** untouched. Choose **Circuit → Engage circuit** and press **R** to return. Hover over **Stage 0** and check the pilot release warning. Click it once. Expect **Staging complete** and manual control.
3. Repeat **R → Circuit → Engage circuit → R**. The engine is already staged. Advance 1 second. Check for positive throttle and thrust with the clock paused.
4. Hover over **Gear**. The warning should say the handoff keeps throttle. Click **Gear**. Check that gear changes, the pilot releases control, the warning clears and throttle stays unchanged.
5. Engage the circuit again and return to flight. Click **Cut** while paused. Expect manual control, zero throttle and zero thrust with no change in time or fuel.

## Interrupt a scheduled burn

1. Start a fresh session with Spire. Click **Roll out → Stage 0 → Burns** while paused. Set **Epoch** to `0` s and **Outward** to `100` m/s. Leave **Tangential** and **Normal** at zero. Click **Add burn → Arm schedule → Flight**.
2. Hover over **Gear**. Check that accepting the command stops the scheduled maneuver and cuts throttle. Click **Gear**, then **Burns**. Before ignition the burn should remain scheduled and disarmed, with zero flown.
3. Choose **Arm schedule → Flight** again. Advance `0.3125` seconds. With thrust positive and time paused, hover over **Full**. Its warning should say the maneuver stops without promising a throttle cut. Click **Gear** instead. Check for zero throttle and thrust, unchanged time and fuel, and **Interrupted** under **Burns → Results**. Click **Flight** to return.

## Check a docking lock

1. Choose **Flights → Practice docking → Create two flights** with the default kits. Select **Guide in**. Advance 5 seconds, then 13 more. Once the joint locks, choose **Range**. Look for **Docked**.
2. Hover over **Gear** and the throttle slider. Both should require joint release. Click about three quarters along the slider. Expect “Release the joint before taking independent control.” The thumb should return to zero, matching **0 %**. Check that the joint stays locked and time and fuel stay unchanged.
3. Choose **Flights → Open docking → Release → Range**. **Gear** should now warn that an accepted command ends the pair and cuts throttle on both vehicles. The slider warns that only this vehicle receives the new setting. Repeat the click. Expect manual control, the pair ended and the thumb matching the new percentage.

The `power_panel` suite also restores the powered burn to check that **Full** sets 100% throttle. Its automated docking case starts with aligned collars and no lateral drift, settings unavailable in Practice docking. After 0.125 seconds it checks the lock and compares the full range state before and after the refused request.

## Reproduce the checks

```sh
python3 tools/check.py --suite power_panel --phase-timeout 0
python3 tools/check.py --suite flyline_ui --phase-timeout 0
python3 tools/check.py --suite relaunch_controls --phase-timeout 0
python3 tools/check.py --suite power_panel --rendered --phase-timeout 0
```

The rendered run captures `power_rocket.png`, `power_takeover.png` and `power_aircraft.png`.
