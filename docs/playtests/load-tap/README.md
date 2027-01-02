# The first Sensors tap after Load paths

[M50-200 · #547](https://github.com/NightTrek/open-space-program/issues/547) · Godot 4.7.2 · 1280 × 800

1. In Assembly, choose **Roll out** for a fresh Spire. Leave the clock paused at T+0. Press **F3** for the detailed controls.
2. Click **Sensors**. From **Heat and loads**, press Tab twice, through **Propellants** to **Load paths**. Press Enter.
3. Press Tab to focus **‹ Flight**. If A is bound to Accept, hold A here. If A has no Accept binding, Tab once more to **Front** and hold A there. An unbound A press on **‹ Flight** returns immediately.
4. Keep A down and click **Flight range** in the top bar. Load paths should stay open. Leave the pointer there.

## Release A first

Release A, then press Escape. Tab until **Sensors** has the focus outline. Tap A once. **Heat and loads** should open immediately. Press Escape to close it and tap A again. Each tap should open the report once. On the affected build, the first tap leaves Sensors focused and the second works.

The same simulated tap on the paused pad at 1280 × 800 gives these results.

| Before the fix | After the fix |
| --- | --- |
| ![Sensors retains focus but the page stays closed](missed.png) | ![Heat and loads opens on the first tap](sensors.png) |

## Press Escape first

Repeat steps 2–4 with the report closed. Press Escape while holding A and Tab to **Sensors**. A second controller can tap A to open the report. Close it with Escape. Releasing the original A should do nothing. A fresh tap should open the report once.

Check that Spire stays paused at T+0 with stage 0 and zero throttle throughout.

## Reproduce both input modes

```sh
python3 -B tools/check.py --suite load_tap --jobs 1 --phase-timeout 0
python3 -B tools/check.py --suite load_tap --rendered --jobs 1 --phase-timeout 0
```

Each run expects 83 checks. The suite sends controller, keyboard and mouse events through Godot and restores the original Accept bindings. It sends the controller buttons through the input parser, including a repeated A-down during the hold. Physical controllers may send only one press.

The code, checks and guide were prepared with AI assistance.
