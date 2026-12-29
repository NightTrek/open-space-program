# Which orbit did Courier reach?

The armed forecast for Skein showed a low of **−12.13 km**. Courier reached **120.14 km**. Compare the heading above **Periapsis** and **Apoapsis**. The original says **Predicted** at all three steps.

| Paused step | Vela to Skein | Skein to Vela |
|---|---|---|
| Review 2 burns | [Before](outbound_review_before.png) · [After](outbound_review.png) | [Before](return_review_before.png) · [After](return_review.png) |
| Use both burns | [Before](outbound_use_before.png) · [After](outbound_use.png) | [Before](return_use_before.png) · [After](return_use.png) |
| Arm schedule | [Before](outbound_arm_before.png) · [After](outbound_arm.png) | [Before](return_arm_before.png) · [After](return_arm.png) |

Look for **Engine trial** on Review. Atlas simulates the proposed burns on a copy, applying thrust over time. **Use both burns** replaces the schedule. The chart switches to **Impulse estimate**, treating each burn as instant. **Arm schedule** gives guidance control. Wait for each forecast. The clock and usable fuel should stay fixed until you advance.

## Fly both legs

1. In a fresh workshop, open the Library folder and choose **Courier** under **Examples**, then **Engineering → Save design → Floor → Roll out**. Press **H**. Keep 150 km and 90°. Choose **Guide to orbit**, set the interval to `420` and click **Advance s**.
2. Press **H**, then **M**. Choose **Open atlas → Transfer**. Check **Skein**, capture altitude **120** km and earliest delay **0** s. Choose **Find transfer window → Fly rehearsal**. Both trials showed **Off target**. **Review 2 burns** remained available. Check the altitude error before accepting.
3. Follow the three rows in the table. At T+420 s with **2 scheduled**, replace **Step** with `13542` and click **Advance**. Check **Maneuver complete** and **2 flown**.
4. Choose **‹ Flight**, press **L** and select **Secure on contact**. Keep **Free site** and **Drop in** 30 s. Choose **Rehearse → Use burns → Arm → To contact**. Advance 3 s. Check that Courier is secured. Press **L**, then **M** if the map remains.
5. Press **H**. Keep 120 km and 90°. Choose **Guide to orbit**, advance 33 s, choose **To insertion**, then advance 14 s. Repeat step 2 for **Vela**, **150** km and **0** s. Review, use and arm both burns. At T+16414.72 s replace `13542` with `15301` before clicking **Advance**. Expect **7 flown**, including three descent burns.

## Compare the readings

Read low × high in kilometres. The altitude errors were 148.56 m at Skein and 328.47 m at Vela.

| Destination | Engine trial · fuel cost | Impulse estimate · fuel cost | Actual orbit · fuel left |
|---|---|---|---|
| Skein | 120.14 × 120.15 · 1257.81 kg | −12.13 × 258.47 · 1232.56 kg | 120.14 × 120.15 · 1943.17 kg |
| Vela | 150.32 × 150.33 · 574.23 kg | 130.12 × 165.29 · 540.21 kg | 150.32 × 150.33 · 39.42 kg |

The last burns ended at T+9461.46 s and T+27215.64 s. The [original Courier journey](../courier-journey/) and this replay paused later, at T+13962.00 s and T+31715.72 s. The separate automated return test rounds the stop up to T+31716 s.

**Try edits separately.** While armed and paused, set **Normal** to `1` without pressing Enter or **Update burn**. Expect **Unapplied** and an impulse estimate. Before ignition, **Undo** can restore the previous schedule. It cannot reverse a flown burn.

If a forecast fails, read the warning. **Previous trial** or **Previous forecast** marks older data. **Forecast unavailable** leaves dashes for the orbit and shows only usable fuel.

## Check an interplanetary transfer

1. Roll out a fresh **Spire** on Vela. Open **F3 → H**, choose **Guide to orbit** at 150 km and 90°, and advance 420 s. Check that the flight is paused in orbit.
2. Press **Esc**. Choose **Map → Open atlas → Target → Orra → Transfer → Compare**. Keep 120 km capture altitude, zero earliest delay and 50% correction. Select **2006** in the fourth cell of the bottom row. Check **Prograde** and **2006.04 m/s**.
3. Choose **Show on atlas → Fly rehearsal → Review 3 burns**. Read the body name as well as the fuel cost. Then compare **Use 3 burns** and **Arm schedule** without starting time.

| Step | Forecast | Fuel cost |
|---|---|---:|
| Review | Engine trial · Orra, 119.96 × 119.98 km | 2,024.57 kg |
| Use or Arm | Impulse estimate · Star | 2,016.53 kg |

The shift back to **Star** is a change in the forecast model. The live vehicle is still in orbit around Vela at T+420 s with 2,920.65 kg available. The example stops before departure. It does not establish that Spire reaches Orra.

If you press **Play** as soon as you accept the burns, **Frozen trial** can remain visible until you pause. The vessel positions move while the last computed path stays on screen. Pause and wait for the estimate before comparing it to the trial.

## Repeat the checks

Use Godot 4.7.2 from the repository root. Run each test again with `--rendered` on a machine with a display.

```sh
python3 tools/check.py --suite rehearsal_label --phase-timeout 0 --jobs 1
python3 tools/check.py --suite return_day --phase-timeout 0 --jobs 1
```

The [label test](../../../tests/relaunch/rehearsal_label.gd) covers the change from a finite trial to an impulse forecast, the forecast during a pending request and a rejected edit. These twelve frames come from a separate full two-leg replay.

After the last burn, an untouched **Epoch** can fall behind the flight clock. Check the time before adding another burn. **+ New burn** proposes a fresh time. [Issue #344](https://github.com/NightTrek/open-space-program/issues/344) tracks the warning for that case.
