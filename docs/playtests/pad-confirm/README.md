# One confirmation per press

[M50-166 · #475](https://github.com/NightTrek/open-space-program/issues/475) · Godot 4.7.2 · 1280 × 800

On the flight map, **Inertial** and **Ground track** share one button. One press of controller A should switch the view once. Moving focus while A is held should leave the next button alone.

## What the pilot sees

These are the same paused Spire flight at T+2 s, just after two A-down events from controller 0 with no intervening release. Follow the amber outline in the lower right. Both runs start in Inertial and change to Ground track on the first down.

| Before · two activations | After · one activation |
| --- | --- |
| ![Inertial is back after the second down](before.png) | ![Ground track stays selected through the second down](after.png) |

After the fix, releasing A leaves the ground map in place. A fresh tap brings back Inertial. The clock stayed at tick 240. Stage, fuel and the live flight state were unchanged during the input sequence.

## Repeat the check

1. Fly Spire, open the map with **M** and use Tab to focus **Inertial**.
2. Press A and hold it. Move right to **Fit** with the D-pad. Fit should have focus and wait for a fresh press.
3. Release A, then tap twice. Both taps should work. With two controllers, releasing A on one should leave the other hold intact.

The automated replay injects the duplicate down directly. A physical controller may send only one down during a hold.

```sh
python3 -B tools/check.py --suite pilot_press --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite pilot_press --jobs 1 --phase-timeout 0 --rendered
```

Both runs exercise 92 checks. They cover a simulated disconnect while two controllers hold A and a release inside Flights before the next tap. With the new tests on the original game code, `pad_a.once`, `pad_a.held`, `pad_a.device_holds` and `pad_a.other_held` fail. This change tracks A only after an enabled flight button accepts it. It does not remap controller buttons or change how an embedded menu selects an item.
