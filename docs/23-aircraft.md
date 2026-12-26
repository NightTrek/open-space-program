# 23 · Fly a circuit from the aircraft bay

The aircraft bay opens with Swift, a 500 kg fuel load and the landing gear down. The flight director can take it around the field and back. The controller moves the installed surfaces, engine and brakes. You can fly by hand, change the route in the air or let the pilot complete the circuit.

## Leave the runway

1. Open **Assembly → Aircraft bay**. Choose **Swift** from the library if the bench contains another design. Choose **Roll out**. Leave the flight paused.
2. Select **Runway** or press **R**. Choose **Circuit**. To reproduce the reference flight, use a 150 m altitude, 65 m/s cruise speed, 32° bank, 48 m/s approach speed and 3.2° descent.
3. Choose **Activate stage** to light the jet. Check **Engine staged**. Choose **Engage circuit**. If the readout says **Launch roll** the pilot has the controls.
4. Choose **Play** for continuous flight. To stop at a particular observation instead, keep the flight paused, enter a number of seconds and use **Advance**. The interval is added to the current time. Other flights on this range also advance.

![Swift banked 32 degrees to the right, with live airspeed, ground course and control authority](assets/runway_turn.png)

**Heading** shows the direction of the nose. **Course** shows where Swift is going over the ground. They can differ in a turn or crosswind. The horizon shows attitude and a flight path marker. The speed tape uses the air, while the runway diagram uses the ground. The controls panel reports the pitch, roll and yaw moments available from the installed hardware.

## Follow Swift home

These times are ages since Swift rolled out. The range clock can be older if other vehicles were launched first. The intervals below start with a fresh, paused circuit.

| Advance by | Flight age | Look for |
| ---: | ---: | --- |
| 12 s | 12 s | The wheels leave the runway and the gear retracts. |
| 33 s | 45 s | The pilot settles near 150 m and trims for level cruise. |
| 15 s | 60 s | The first right turn brings the wing down toward the horizon. |
| 70 s | 130 s | **Pattern** shows Swift going downwind, parallel to the runway in the opposite direction. |
| 75 s | 205 s | The base leg closes the distance across the strip. |
| 75 s | 280 s | **Horizon** shows final approach with flaps and gear down. |
| 37 s | 317 s | The pilot raises the nose to reduce sink rate in the flare. |
| 5 s | 322 s | Three wheels carry the aircraft. Throttle is idle and the brakes are on. |
| 9 s | 331 s | The pilot releases the controls after stopping. |

![A plan view with Swift on the downwind leg, the runway above it and the descent profile below](assets/runway_pattern.png)

On the test flight the wheels left the runway at 8.36 s. Swift touched down 309.84 m beyond the threshold, with peak inward contact speed 1.61 m/s. The pilot handed back control at 328.95 s. The aircraft settled 565.14 m down the strip, using 23.31 kg of fuel. Ordinary wheel forces held it there.

![Swift following final approach at 48 metres per second with gear lowered and the centreline in view](assets/runway_final.png)

## Try a different flight

- **Circuit** uses a positive bank for right turns and a negative bank for left turns.
- **Cruise** follows your ground course clockwise from grid north and attempts to hold altitude and true airspeed.
- **Approach** joins the descent toward the near threshold. Start facing the runway with room to align. The centerline and slope are guides. A high or late entry can miss the field.
- Changing settings previews their effects. Choose **Apply** to commit. **Take manual control** releases the pilot. Staging also returns control to you. **R** closes the instrument and pauses the clock. Returning to the normal flight view leaves the pilot's instructions in effect.
- **Save** records an active circuit. After **Restore** the range is paused. Open **Runway** to inspect the recovered leg and continue.

Trim is an estimate based on available thrust, lift and pitching moment. It does not certify a design. The pilot can trade height for airspeed when the engine runs out of fuel. An aircraft may still stall, touch down outside the painted strip or run off its end. The contact model currently uses the surrounding reference surface too.

The [journey test](../tests/aeronautics/mission.gd) drives the production controls in four fresh processes and restores during a bank, final approach and braking. Run `python3 tools/check.py --suite airfield_day --phase-timeout 0` and add `--rendered` to capture these views. The [flight model](proposals/aeronautics.md) and [authority and save behavior](proposals/aircraft-range.md) are documented for human review.
