# Stop at the time you entered

A short step on the flight deck used to move the rocket one physics tick and then refuse the request. The range clock stayed put. With several ships, an earlier flight could ignite before the range discovered that another ship could not reach the requested time.

## Try the boundary on the pad

1. Roll out stock Spire on Vela and press **F3**. Stay paused at 120 Hz with the throttle at zero.
2. Enter `0.0001` in the interval beside **Advance**. Click **Advance** once.
3. Replace the interval with `0.0082333333325`. While the field still has focus, press and hold **Advance**. The ship should stay put until release.
4. Release the button. Check the orange warning area at the top and the status line below the rocket.

| [Earlier build](https://github.com/NightTrek/open-space-program/commit/4d4a7882948c63e26c3e139a2347001a0e00c160) | Revised build |
| --- | --- |
| [Two copies of the refusal](before.png) | [Step accepted](after.png) |
| Range stays at 0.0001 s, ship has solved tick 1 | Range reaches 0.0083333333325 s, tick 0 has a fraction pending |

These are 1280 × 800 Godot captures. The visible clock rounds both times to zero seconds. The [regression](../../../tests/flightline/range_stop_controls.gd) checks the tick and fraction directly.

## Check both neighbors

Repeat from the initial pad state for each row. Only the final digit of the second interval changes.

| Second interval in seconds | Expected result |
| --- | --- |
| [0.0082333333324](below.png) | Still on tick 0 |
| [0.0082333333325](after.png) | Still on tick 0 |
| [0.0082333333326](above.png) | Tick 1 under the existing carry tolerance |

A [single period](invalid.png) in the field should still give an input error. The range retains the requested stop when a valid input rounds up to the next physical tick.

## Inspect the other ship after a refused playback step

These two captures are from a scripted 1× frame on a range with three flights. Open **Flights** and look at flight 01 after the paired ships refuse the step. Both clocks at the top read 02:16:32.

| [Earlier build](play-before.png) | [Revised build](play-after.png) |
| --- | --- |
| On pad, stage 1, 100% demand | Secured, stage 0, 0% demand |
| Gravity turn, 36.61 kN | Vertical departure, 0.00 kN |
| 25,699.9 kg left, latest event Touchdown | 25,700.0 kg left, latest event Vertical departure |

The range had reached 8192.133333333333 s. The two older ships were on tick 983055 with almost one full tick pending at 120 Hz. The receiving ship had just joined. The rejected 1/60 s frame previously advanced the guided ship two ticks before the receiver refused. The same snapshot now reopens unchanged.

The error requires a particular fraction of a tick. The [playback regression](../../../tests/flightline/range_stop_pair.gd) supplies it directly, tries both flight orders, and contrasts it with an accepted step. The screenshots use ports around 28 m apart so that a separate long-range camera problem does not interfere with the check.

## Check a real refusal

The [fleet cases](../../../tests/flightline/range_stop.gd) place two launches at different ages. An unreachable stop must preserve the original clocks, fuel, impulse, commands, events and save data. Repeating the same time should do nothing. The next reachable stop should work.

The [paired cases](../../../tests/flightline/range_stop_pair.gd) exercise both flight orders, independent stages and a new receiver whose first sample would predate its launch. They check the saved state after refusal and a valid first sample at tick zero. The check applies before each range slice. Earlier completed slices remain committed.

```sh
python3 tools/check.py --suite range_stop --phase-timeout 0 --jobs 1
python3 tools/check.py --suite range_stop --rendered --phase-timeout 0 --jobs 1
```
