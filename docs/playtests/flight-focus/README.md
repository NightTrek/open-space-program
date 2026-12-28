# Release steering when a window loses focus

Compare **Pitch W / S** and **Roll A / D** at the lower left of the flight
panel. Both runs start with W held and the roll slider set to +1.00.
The pictures show the first settled view after returning to Flight.

| [Before](https://github.com/NightTrek/open-space-program/tree/d01539d9fa8f48151a6717600ce8d2b8564a9826) | After |
| --- | --- |
| [Pitch +1.00 · Roll +1.00](before.png) | [Pitch +0.00 · Roll +1.00](after.png) |
| ![Returning to the paused pad leaves pitch at full deflection](before.png) | ![Pitch is centred and deliberate roll trim stays at full deflection](after.png) |

## Try it on the pad

1. Roll out **Spire** and stay paused. Press **F3** to see the sliders.
   Drag **Roll** to +1.00. Hold **W** and check that **Pitch** reaches +1.00.
2. While holding W, switch to another window. Release W there.
   Return to Flight without touching the controls. Check both sliders.
3. Press W in Flight once more and release it normally. Pitch should
   return to zero. Repeat with both sliders set to +1.00 by hand and
   no key held. Both settings should survive the switch.

The change takes effect on focus loss. The game can miss key-up while
another window has focus. Leaving the window does not stop a running
flight or change its selected speed.

## How the comparison was made

Godot 4.7.2 rendered the original 1280 × 800 viewport on Linux. An
isolated X11 display used XTest to send W and a second window to receive
the release. Only W repeat was disabled for this controlled comparison.
The roll setting used the game’s slider. Both runs stayed at tick zero,
with 25,700 kg of propellant and zero throttle.

The held-W frames were identical. On each build the first view away,
the view after the other window received W-up and the return view
were identical. Across builds, 984 pixels changed in the return pair,
all in the pitch readout and slider. The separate trim-only control
matched exactly.

Each desktop run sent seven presses and seven releases. Flight received
four releases and the second window received three. Both the compact
and F3 steering checks failed before the fix. The desktop check went
from 22/24 to 24/24. The [issue](https://github.com/NightTrek/open-space-program/issues/280)
also records a separate run with normal key repeat under load.

## Repeat the automated regression

```sh
python3 tools/check.py --suite flight_focus --phase-timeout 0
python3 tools/check.py --suite flight_focus --rendered --phase-timeout 0
```

These 39 checks deliver a focus notification to the game. Use the
desktop steps above to check window switching on your own system.
