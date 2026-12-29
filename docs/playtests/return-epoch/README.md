# Check the last event after touchdown

When a ship touches down with automatic restraint enabled, the flight log records **Touchdown** and then **Secured** on the same physics tick. The strip should show **Secured**. Open **Flights** to check both events, newest first.

## A landing on Skein

These 1280 × 800 Godot captures start from the same Spire approach save, with the same controls on [6875a8c7](https://github.com/NightTrek/open-space-program/commit/6875a8c7d085c46e104c4817cd1b2eca878037ad) and the revised build. In the [last airborne frame](last_step.png) the ship is descending at about 0.49 m/s. First contact comes one tick later at T+16794.05 s. Both runs measured a peak inward speed of 0.499 m/s and 46.6 kg of propellant remaining.

| Check | Earlier build | Revised build |
| --- | --- | --- |
| Flight strip | [Touchdown](before.png) | [Secured](after.png) |
| Flights, newest first | [Touchdown above Secured](history_before.png) | [Secured above Touchdown](history_after.png) |

The two timestamps look identical at the precision shown in Flights. The old calculation could round the time of contact past the end of the step, so sorting put that event last. Newly recorded terminal events now use the tick divided by the physics rate. Previously recorded histories keep their original order.

## Reproduce on the pad

The [regression](../../../tests/rigid/return_epoch.gd) exercises the same boundary in 0.3 seconds of simulated time.

1. Roll out Spire on Vela. Cut thrust and secure it before its first step.
2. At tick 35 of the 120 Hz simulation, release the restraint and enable automatic restraint on contact.
3. Advance to tick 36. Expect **Touchdown** followed by **Secured**, both at exactly 0.3 s. With automatic restraint off, **Touchdown** is the latest event.
4. Stop halfway through the contact tick, save and resume. Compare the resulting flight with a single advance to the same tick.

The suite also checks the callback before sorting, the displayed status and tooltip, the exact saved timestamps, and fuel exhaustion within a step.

```sh
python3 tools/check.py --suite return_epoch --phase-timeout 0 --jobs 1
python3 tools/check.py --suite return_epoch --rendered --phase-timeout 0 --jobs 1
```
