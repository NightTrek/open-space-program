# Fly Spire from Vela to a first landing on Skein

A stock Spire can land here even when **Surface guidance** declines to fly. Launch by hand, let the computer fly four burns and take the controls again for the last 23 seconds. This route ends at first contact.

The [flight record](#flight-record) comes from a scripted replay through the game's visible controls. Allow extra time for long advances and rehearsals. Use a **fresh, disposable Workshop** with no local save or backup. Restarting leaves `program.json.workshop` and `program.json.workshop.bak` in the game’s user data folder. Protect any existing saves before trying this route. After each save, wait for **Workshop saved**. The previous valid save becomes the backup. Leave the clock paused between moves and stop if the readings diverge.

## Reach Vela orbit

Choose **Vertical bay** with the stock Spire, click **Roll out**, then press **F3**. Check [the starting pad](pad.png) for **Primary · Vela**, **Manual**, **Pause**, 120 Hz and 25,700 kg of propellant.

The cockpit clock displays whole seconds. The fractional times below are totals of the entered intervals. For each step in the exterior cockpit, click the seconds field beside **Advance**, press **Ctrl+A**, type the interval and press **Enter** once. A second Enter outside the field can stage the rocket. Click **Advance** once and wait for **Pause** to light again. For a steering step, hold the key after finishing the field, keep it down while advancing and release it at the stop.

| Controls | Steps in seconds | At the stop |
| --- | --- | --- |
| **Full** → **Stage 0** | `5`, `128`, `1` | T+134 s, thrust zero, 5,700 kg left |
| **Stage 1** | `1` | **Cut** |
| Coast | `196` | T+331 s |
| **Full** | `1`, then `0.025` holding **S** | Release **S**, then **Cut** |
| Coast | `41` | T+373.025 s |
| **Full** | `1`, then `0.025` holding **W** | Release **W**, keep full power |
| Continue firing | `149` | **Cut** at T+523.05 s |

Check the clock for **00:08:43**. Look for [ORBIT](orbit.png), 336.1 km periapsis, 414.2 km apoapsis and 1,155.5 kg left.

## Transfer and save the low orbit

1. Press **M** → **Open atlas** → **Transfer**. Confirm **Target / Skein**. Set **Capture altitude** to `5` km and **Earliest delay** to `0` s. Click **Find transfer window**, wait, then **Fly rehearsal**.
2. In the atlas, expect **Off target** with **Max altitude error 54.82 m**. Click **Review 2 burns**. In [the planner preview](transfer.png), look for **Altitude error 54.82 m** and **5.05 km** for both Low and High. The live clock is still at T+523.05 s with **0 scheduled / 0 flown**.
3. Choose **Use both burns** → **Arm schedule** → **Results**. The computer now controls the burns.
4. In this planner, wait for **Play** to reappear after every advance. Click **To next burn** and wait for T+4699.84 s. Replace **Step s** with `2`, click **Advance** once and check **node-1 / live** at T+4701.84 s.
5. Click **To next burn** again. Wait for T+11083.80 s and advance another `2` seconds. Check **node-2 / live** at T+11085.80 s. Replace **Step s** with `4511` and click **Advance** once.
6. At T+15596.80 s check **Maneuver complete**, **0 scheduled / 2 flown** and 414.72 kg usable. Choose **‹ Flight** → **Save all**. [Low Skein orbit](low.png) is the first save. Starting from empty slots, there is no backup yet.

## Rehearse and enter two braking burns

Press **L** → **Secure on contact** → **Aim at site**. Set **Drop in** to `1060` s, **Latitude** to `0` and **Longitude** to `112.1949075` °E. Click **Set site** → **Rehearse**. Wait for [the first refusal](aimed.png).

> Guidance did not settle in the available firing window.

The [rehearsal](../../../core/descent/replay.gd) reached its simulated deadline before guidance finished. Steering takes time inside that window. The message alone cannot tell us which burn ran out of time or whether thrust or fuel was limiting. The attempt spent no live time or fuel. The next two burns were measured separately for this orbit. The landing does not establish that Spire can reach the marked site.

Choose **Burns** → **Burn**. Use **Ctrl+A** to replace each value. Keep every digit, even if the field later rounds its display. **Epoch** is absolute time in seconds since launch. The first epoch already includes the 1060 s delay. Pressing **Enter** in any field submits that row. Fill all four fields first, then press **Enter** once in **N Normal**. Wait for **1 scheduled / 2 flown** before clicking **+ New burn** for row two.

| Epoch · T+ s | P Tangential · m/s | R Outward · m/s | N Normal · m/s |
| --- | --- | --- | --- |
| `16656.80333661124` | `-207.15101032081944` | `0.0020700121568211216` | `0` |
| `16757.645425746075` | `-463.8068831147465` | `83.68072511211113` | `0` |

1. Type `1174` in **Forecast duration** and click **Rehearse**. Check [the forecast](brakes.png) for 346.16 kg and **2 scheduled / 2 flown**. The two already flown were the transfer burns.
2. Wait for **Rehearsed / Maneuver complete / Skein**, then click **Arm schedule**. Replace `4511` in **Step s** with `1174` and click **Advance** once. In **Results**, check T+16770.80 s and **0 scheduled / 4 flown**.
3. Choose **‹ Flight**, press **L**, then click **Free site** → **Clear** → **Rehearse**. Expect [the same refusal](refusal.png). The disabled **Drop in** box still reads 1060. The free-site trial uses zero delay. Check **Restraint armed**, 567.7 m hull clearance, −11.90 m/s vertical speed, 0.01 m/s horizontal speed and 68.6 kg left.
4. Press **Ctrl+S** once and check [Workshop saved](approach.png). The backup is now the low orbit. Click **Flight** to return to the map, then press **M** for [the cockpit](cockpit.png). The refusal, save and manual handoff share tick 2,012,496. Continue without loading or advancing.

## Fly the last 23 seconds

Keep **On contact** selected. To try the free landing instead, click it once so it reads **Secure**. Press **L** to reopen **Surface guidance**. Check **Paused** and 567.7 m. Read hull clearance here. The cockpit's centre altitude is higher.

For every row, replace the seconds to the left of **Advance s** and press Enter once. For a powered row, replace **Throttle %** with the number shown, press Enter and click **Apply**. Check **Demand**. Only then hold the steering key, if any. Click **Advance s** once, wait for **Paused**, click **Cut** on powered rows and release the key. Confirm zero demand before the next row.

| Seconds | Throttle % | Hold | Hull clearance after | Vertical speed · m/s |
| --- | --- | --- | --- | --- |
| `0.25` | `25` | **S** to start turning | 564.7 m | −12.11 |
| `13.7333` | Coast | — | 254.5 m | −32.65 |
| `0.25` | `25` | **W** to steady the nose | 246.4 m | −31.24 |
| `4.775` | Coast | — | 80.19 m | −38.39 |
| `3.95` | `18` | — | 78.0 mm | −0.06 |
| `0.2833` | Coast | — | [0.4 mm](airborne.png) | −0.49 |
| `0.0083` | Coast | — | [0.00 m](contact.png) | +0.00 with restraint |

At 0.4 mm, the countdown already reads **Coast contact in 0.00 s**. The hull is still above the surface. Advance the last row once. The panel reads **T+ 04:39:54.05**. First contact occurs on tick 2,015,286 at T+16794.050 s, just before the step ends. Check **Secured**, **Peak impact 0.50 m/s** and 46.6 kg left. Without restraint expect **On surface** and 0.03 m/s of horizontal motion. On [newer builds](https://github.com/NightTrek/open-space-program/commit/8787eb2ff6dd73e6b16e57a948781cecbb37278b) the expanded F3 instruments also show **Peak impact** after landing and the unrestrained status reads **ON SURFACE**.

## Inspect the history and recover the approach

Click **Flight** → **Flights 1**. The newest event appears first. Without restraint the last event is **Touchdown**. With restraint, **Secured** should follow **Touchdown** on the same tick. On the recorded build the [original history](history.png) lists **Touchdown** above **Secured**. Both rows show T+16794.050 s. The cockpit strip says **Touchdown** even though Surface guidance says **Secured**. [Issue #382](https://github.com/NightTrek/open-space-program/issues/382) tracks the ordering error for new landings. Restoring an old save preserves its recorded history.

Click **Close** and press **Ctrl+S** once. This third save replaces the low-orbit backup with the approach. Both runs saved the approach with restraint armed. Without saving again, press **Ctrl+O** for contact, **Ctrl+Shift+O** for approach and **Ctrl+O** for contact again. Look for **Workshop restored**, **Backup restored** and **Workshop restored**, in order. If the compact view appears, press **F3** before opening **Flights 1**.

## Flight record

Godot 4.7.2 on Linux, 1280 × 800, [source revision](https://github.com/NightTrek/open-space-program/commit/6875a8c7d085c46e104c4817cd1b2eca878037ad). The replay used mouse and keyboard events in a fresh Workshop. The twelve images come from the rendered run with restraint armed.

| Restraint at contact | Headless checks passed | Rendered checks passed | Latest event shown |
| --- | --- | --- | --- |
| Off | 212 / 212 | 246 / 246 | Touchdown |
| On | 209 / 212 | 243 / 246 | Touchdown instead of Secured |

All four runs reached the same contact tick with 0.499 m/s peak inward speed. The three failures in each armed run concern event order in the flight history, flight list and latest event. The two rendered runs also emitted an X11 socket warning at startup. Both completed the route and save checks.

This checks first contact. Human timing, sustained stability, relaunch and return to Vela remain untested.
