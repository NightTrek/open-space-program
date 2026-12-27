# Runway flight cues

Use a fresh sandbox for each vehicle. Leave time paused until you choose **Advance** or **Play**. Compare the first **Runway** view on each vehicle before ignition.

| Vehicle | Before on `9e58252` | Flight cues |
| --- | --- | --- |
| Swift | [Trim and authority beside the horizon](swift-before.png) | [Unlit jet and takeoff speeds](swift.png) |
| Spire | [Unpowered telemetry](spire-before.png) | [No lifting area and the first warning](spire.png) |

## Swift

1. Choose **Aircraft bay**, then **Roll out**. Press **R** for Runway. Check **Manual**, **Paused** and the underlines beneath **Circuit** and **Horizon**. The jet is unlit. True airspeed should read 0.0 m/s.
2. Look for the vertical mark at **Wing support speed** (28.7 m/s) and the triangle at **Rotate at** (43.0 m/s). These are estimates for this aircraft. The bar compares true airspeed with both estimates. Its scale ends at the higher of true airspeed and rotation speed.
3. Click **Pattern**. Press **Tab** to reach **Details**. Press **Enter** to inspect trim, control authority and aerodynamics. The same button keeps focus and now reads **Summary**. Press **Enter** again to return. The clock, selected pattern and pilot should stay put. **Space** controls playback.
4. Return to **Horizon**. Choose **Cruise**. Replace **Cruise course** with `135`, **Bank** with `-28` and **Cruise speed** with `bad`. Click between fields to avoid submitting the draft. Choose **Approach**, open **Details**, try **Engage approach**, then return to **Summary**. The course stays locked at 135°, the [invalid speed and warning](draft.png) remain visible and control stays manual.
5. Correct the cruise speed to 65 m/s and choose **Circuit**. The strip still points 090°. A negative bank sets a left circuit. Try **Engage circuit** with the jet unlit. It stays unlit. Choose **Activate stage 0** to light the jet and return control to the pilot. Choose **Engage circuit** again. Check for **ACTIVE** and **Launch roll**.
6. Choose **Pattern** and **Details**. Set the interval to 12 s and choose **Advance**. Look for **Climb**. Compare the [pitch limits of −30.2 and +46.5 kN·m](details.png). Choose **Summary** and **Horizon**. Check [57.9 m/s true airspeed and 57.1 m/s ground speed](climb.png) at the same instant. Choose **Take manual control** to release the director and **R** to return to the flight deck.

## Spire

From a fresh **Vertical bay**, choose **Roll out** and open **Runway**. Look for **No horizontal lifting area** above the two dashes. Use **Next** to cycle through six warnings about the engine, lifting area, gear and three control axes. **Gear down** shows the control position. The warning confirms Spire has no installed landing gear. Open **Details** to check the zero wing area and surface counts.

The automated check switches the same instrument from Spire to Swift in vacuum and back to Swift in air. Vacuum also removes the speed estimates. Swift keeps its measured wing area, so only Spire should show the message.

## Evidence

The initial checks found seven sampled detail readings visible and no disclosure button on both vehicles. Four checks failed in each run, with 6 of 10 passing headlessly and 8 of 12 passing with native captures.

An isolated [instrument check](fast.png) starts Swift at 1,000 m with velocity (0, −240, −2450) m/s in the solver’s inertial frame. After one 60 Hz tick, **Lift / drag** reads `-139646.05 / 91524.64 kN`. The 180 px text overflowed its old 177 px box. The short caption leaves room for 233 px at the same font size and precision. The full value fits at native size. This stress case also exposes a separate issue in the existing horizon tape. At 1,000 m/s and above, the **TAS** box formats speed as distance, here `2.6 km`.

All 63 headless checks and 69 rendered checks passed on Godot 4.7.2. The warning, speed cues and signed telemetry fit at native size in the five 1280 × 800 views and the 1280 × 724 instrument. The unchanged Runway display, aircraft UI and locked field suites passed 48, 76 and 33 headless checks respectively.

[PR #96](https://github.com/NightTrek/open-space-program/pull/96) addresses the separate tape issue. The original frame above shows this branch on its own.

Run from the project root. The rendered command requires a display.

```sh
python3 tools/check.py --suite runway_menu --phase-timeout 0
python3 tools/check.py --suite runway_menu --rendered --phase-timeout 0
python3 tools/check.py --suite runway_display --phase-timeout 0
python3 tools/check.py --suite aeronautics_ui --phase-timeout 0
python3 tools/check.py --suite locked_values --phase-timeout 0
```
