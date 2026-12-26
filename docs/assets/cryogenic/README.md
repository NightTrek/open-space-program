# Alder flight record · M9-08

Alder reached a **149.922 × 150.040 km** orbit with 5,615.639 kg of usable mixture. A save taken **0.375 s into the next burn** reproduced the uninterrupted flight at every one of the following 2,400 ticks. This record uses the [eight-part design and flight instructions](../../proposals/cryogenic-stages.md#build-and-fly-alder) and the standard sandbox scene. All images are unedited Godot captures.

## Hardware review

![Juniper with paired pumps, Sundew with a long nozzle extension, and Krill with twin valves and heater band](engine_comparison.png)

This comparison arranges three instances of the game's inspector side by side for review. Each uses the same mesh that flies. In either bay, open **Specs → Inspect in 3D** to examine [Juniper 320](cryo_juniper.png), [Sundew 225](sundew_2160.png) or [Krill](cryo_thruster.png). Select [Outlet](cryo_throat.png) to look through the expansion bell towards the throat. The coolant line meets the outside of the jacket at right angles to its taper. The geometry test checks clearance against the inner wall of all 90 rocket nozzles.

Feed lines turn through circular elbows tangent to their straight runs. The `STUDIO.paired.outward` checks compare each face to its shading normals, including the recesses on the inside of a bend and the curved tank lettering. A separate export check found no folded or zero-area faces in 2,175,772 triangles across those 90 motors and 23 separate-feed tanks.

![Hydrogen, oxygen and methane tanks shown to the same scale on 2.25 m mounts](tank_comparison.png)

The tank comparison uses the same orthographic scale in all three views. One full Oxygen 225 balances either 1,000 kg of hydrogen for Sundew or 1,875 kg of methane for Juniper. The taller hydrogen tank carries less mass because of its lower liquid density. The flight below uses the 2.25 m upper stage and a 3.20 m booster, each with its own oxygen supply.

The Sundew screenshot shows the 3,456 × 2,160 game canvas in a 3,840 × 2,160 window. The other sandbox screenshots use the standard 1,280 × 800 window. The resize trial included 1,920 × 1,080 and 2,560 × 1,440 windows, with a return to the original size. The flight projection, pilot bezel, model drag and reset checks stayed aligned.

## Evidence from the controls

| Step | What to check in the frame |
| --- | --- |
| [Compare engine sets](cryo_sets.png) | Vacuum specific impulse by family and mount in the aircraft bay. The vertical bay uses the same catalogue. |
| [Open Flight estimates](cryo_estimates.png) | Propellants, Vacuum Δv and Load paths can all be opened above the deck estimates. |
| [Close oxygen tank 3](cryo_closed.png) | No flow in either line. The inspector names the tank and where to enable it. |
| [Load oxygen to 50%](cryo_balance.png) | 3,500 kg usable, 500 kg of stranded hydrogen and a 3,000 kg oxygen shortfall. |
| [Restore full tanks and finish the stack](cryo_stages.png) | 28,350 kg for Juniper and 7,000 kg for Sundew. Summing the unrounded estimates gives a displayed total of 11,642 m/s. |
| [Fly past separation](cryo_release.png) | At T+125 s the upper stage delivers 180 kN at 40 kg/s. The lower tanks have departed. |
| [Check the reserve](cryo_reserve.png) | At T+500 s the idle upper stage has 6,362 m/s of ideal vacuum Δv remaining. |
| [Save during firing](cryo_midburn.png) | At T+560.375 s the burn is live. The display rounds the time to 560.38 s. |
| [Restore the completed flight](cryo_saved_receipt.png) | One maneuver flown, none scheduled. The receipt and the 5,544.98 kg remaining survived another save and reload of the packed sandbox. |

## Uninterrupted and resumed measurements

The flight used the built-in 150 km guide and an armed maneuver at T+560 s with 40 m/s forward, 0 outward and 9 normal. The rehearsal and the live burn both used **70.663764065 kg** and delivered **304,529.960800 N·s**. An ideal instantaneous step would cost 67.303199526 kg. The propulsion model accounts for the complete throttle and spool history. The upper stage used 10.09482 kg of hydrogen and 60.56894 kg of oxygen.

| Quantity | At Save | First tick after Save | End of comparison |
| --- | ---: | ---: | ---: |
| Tick at 120 Hz | 67,245 | 67,246 | 69,645 |
| Thrust, N | 14,392.005 | 18,928.923 | 0 |
| Hydrogen, kg | 801.703118 | 801.698196 | 792.139353 |
| Oxygen, kg | 4,810.218708 | 4,810.189174 | 4,752.836117 |
| Usable, kg | 5,611.921826 | 5,611.887370 | 5,544.975470 |
| Remaining vacuum Δv, m/s | 6,359.416 | 6,359.395 | 6,318.614 |
| Periapsis, km | 150.000371 | 150.000340 | 150.000109 |
| Apoapsis, km | 153.808741 | 153.843788 | 227.672946 |

The two UI journeys agree exactly at these three epochs, including Vela-centred inertial position and velocity, cumulative debit and impulse. The tick comparison uses separate recorders restored from the armed, pre-ignition state and the actual mid-burn save respectively. Both match the live UI at their start, first tick and last tick. They compare position, velocity, attitude, angular rate, mass debit, impulse, thrust, flow, individual tanks, spool and throttle at every tick. `PROGRAM.cryo.first_divergent_tick` returned `-1` and `PROGRAM.cryo.one_receipt` returned `1`. No random seed is involved.

An independent check recomputed the two apsides from the recorded state vectors using orbital energy and the eccentricity vector. Vela's radius is 1,600,000 m and its gravitational parameter is 2.4 × 10¹³ m³/s². Differences from the instrument were below 0.000001 m at all three samples. The ideal Δv cross-check uses 4,500 m/s × ln(1 + usable kg / 1,805 kg) for this upper stage.

### Restoring earlier flights

The measurements above use the maneuver controller from `6867421`. Its per-substep impulse measurement changes the last digits of some guided burns. Starting from the same armed flight on `57ee4f0`, the first change in reported progress came at tick 67,201, in steering commands at 67,207, and in thrust and trajectory at 67,237. The complete burn on the newer controller used 0.00002613 kg more propellant. With the controller held fixed, the handoff propulsion code and M9-08 matched on every sample from tick 67,200 through 69,645, including controls and receipts.

The original Waypost and Alder mid-burn saves from `1ddddb7` and `57ee4f0` restored all 627 and 621 recorded values respectively. On the newer controller, the remaining Waypost rehearsal differs from the old test profile's forecast by 0.00000419 kg and 0.01247 N·s. Both versions of the propulsion code show this difference. Rehearsing from either restored save predicted the subsequent 20 seconds exactly. The source and packed games both retained a single receipt through another save and reload.

### Why a full tank can give 0 m/s

[Inspect Plover’s steering jets](shared_jets.png) in **Sensors → Propellants → All stores → Vacuum Δv** after ending a practice approach. Four Darter and four Minnow jets share one 283 kg reservoir. The stage budget counts that mass once. With all eight jets at full power, opposing thrust cancels. The approach planner selects jets pushing in the desired direction. The two readings answer different questions. Rehearse a specific maneuver to see what the selected jets will consume.

## How to repeat the checks

Use Godot 4.7.2 stable. The [journey](../../../tests/suites/propulsion/cryogenic_day.gd) boots the production scene in three fresh processes. The test harness owns a temporary profile. The hardware journey also starts each bay from the production scene. See the [proposal](../../proposals/cryogenic-stages.md#verification) for the focused commands.

```sh
python3 tools/contexts.py audit
python3 tools/verify.py --phase-timeout 0
python3 tools/verify.py --rendered --phase-timeout 0
godot --headless --path . -- --self-test
godot --path . -- --self-test
godot --headless -s tools/bench_solver.gd -- --trace
godot --headless -s tools/bench_solver.gd -- --thread-time 9
```

Look for `PROGRAM.cryo.mid.*`, `PROGRAM.cryo.next.*`, `PROGRAM.cryo.end.*`, `PROGRAM.cryo.integral` and `PROGRAM.cryo.predicted` in the reports. The full numerical checks run before screenshot rounding. For the two additional frames above, open Sundew in a 3,840 × 2,160 window and reopen **Burns → Results** after restoring the completed flight.
