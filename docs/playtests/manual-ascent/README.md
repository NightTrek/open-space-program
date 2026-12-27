# Manual Spire ascent

M57-13 · [#78](https://github.com/NightTrek/open-space-program/issues/78) · Open Orbit `9aa3feb10e1ea415ec7c9c5346fd6e2d4d065bda` · Godot 4.7.2 on Linux · 1280 × 800

**First hesitation, still on the pad.** After **Full** and **Stage 0**, the throttle said **100 %** but the engine read **0.00 kN • 0.0 kg/s**. Stage 0 confirmation replaced the hint to start the clock. The new **Stage 1** button would release the booster. Towline was lit with zero spool, so 100 % indicated demand. Advancing time alone produced liftoff at 0.208333 s (event strip **0.21 s**).

[Paused after Stage 0](pad.png) · [Booster depleted](burnout.png) · [Upper stage turning](turn.png) · [Ground track at first contact](contact.png)

## Repeat the flight

Use a fresh disposable profile. This AI-assisted walkthrough sent mouse and keyboard events through the sandbox viewport. The solver ran at 120 Hz with 24 display frames per second requested. The captures use the same commands and the game’s own checkpoints. Leave all pilots, scheduled burns and parachute deployment off.

1. Keep stock **Spire** on Vela’s default pad. Click **Roll out**. Check **Flight 01 / Primary**, **Manual** and **Chase**. Click **Full**, then **Stage 0** once.
2. Replace the seconds beside **Advance** with **5**. Press Enter to leave the field and click **Advance**. Wait for **Pause** after each interval. Repeat with **128**, then **1** to reach 134 seconds.
3. Click **Save**, then **Sensors** → **Propellants**. Despite **Fuel depleted**, **All stores** lists 5,700 kg. Select each motor. **#4 Kite** awaits ignition with 5,700 kg available from Drum (#3). **#7 Towline** needs Kerolox and has 0 kg available from Cask (#6). Click **Close**, then **Stage 1** once to release the booster and activate Kite. Advance **1** second.
4. Press **C** for **Broadside**. Enter **0.1** and leave the field. Hold **S** through **Advance**. Once paused, release **S**, advance **1** second with no steering, then click **Cut**.
5. Press **M** for **Inertial**. Read **Atmosphere in** and **Ground crossing** here, then press **C** for **Ground track**. At the default fit, click the rightmost red diamond just beyond the amber one (near x 853, y 352). Record the **Pinned** readings. Press **M**, then click **Save** and **Restore**.
6. Advance **319** seconds, then **364**. Click **Save** at 819.1 seconds. Advance **30**. Open **Flights** and scroll down the newest-first log to the earliest primary **Touchdown** (821.483 s). Click **Close**, then **Restore**. Advance **2.375** and **0.009** to bracket contact. Press **M** to compare positions. If necessary use **C** to return to **Ground track**.

## Instrument log

I read controls, events and position from the running game. The deck shows completed seconds. The event strip rounds to hundredths and can show either body. The table uses measured altitudes before display rounding. Here the primary launched at range time zero. Its solved time equals completed ticks divided by 120. Fuel can run out partway through a tick.

| T+ in seconds | Deck | Altitude | Climb | Propellant | What changed |
| ---: | --- | ---: | ---: | ---: | --- |
| 0 | 00:00:00 | 6.03 m | 0 m/s | 25,700 kg | Towline lit, spool still zero |
| 5 | 00:00:05 | 60.85 m | +24.0 m/s | 24,978.5 kg | 436.20 kN |
| 133 | 00:02:13 | 93.65 km | +2,084.1 m/s | 5,778.5 kg | 480.00 kN |
| 134 | 00:02:14 | 95.75 km | +2,100.1 m/s | 5,700.0 kg | No thrust. Fuel depleted at 133.523333 s |
| 135 | 00:02:15 | 97.85 km | +2,103.5 m/s | 5,675.7 kg | Kite producing 104.46 kN |
| 135.1 | 00:02:15 | 98.06 km | +2,104.1 m/s | 5,672.7 kg | Pitch input −1 to 0, nose at +89.6° |
| 136.1 | 00:02:16 | 100.17 km | +2,110.3 m/s | 5,642.7 kg | Nose at +81.0°, thrust 105.00 to 0 kN |

**Separated** at 134.00 s identified the discarded collar, Cask and Towline. The 7,248 kg primary kept the pod, chute, Drum and Kite. Releasing **S** centred the pitch command while the nose kept turning. **HDG 090°** described where it pointed. Only 1.07 m/s of its velocity was eastward at cutoff.

## From map to ground

At tick 16,332 (136.100 s), **Cut** zeroed thrust and flow. The map showed two paths. The primary’s apoapsis was 418.59 km and periapsis was inside Vela.

**Use [Inertial](inertial.png) to read both events.** The labels were separate here. **Atmosphere in** read **+10m 49s**, and **Ground crossing** read **+11m 23s**. In [Ground track](crossing.png) the amber atmosphere label covered almost the entire crossing label, even with the endpoint pinned. The bottom readout still showed **+11m 23s**, **0.0 cm** altitude, **2,494.2 m/s** and **0.00° N, 0.02° E**. The forecast delay of 683.495793 s placed the crossing at **T+819.595793 s**.

At 455.1 s the primary was 418.585 km high, climbing at 5.64 m/s. At 819.1 s it was still 4.576 km up, descending at 1,988.79 m/s. **Stage 1 / T+ 810.74 s / Secured** described the discarded booster. The primary kept 5,642.7 kg of propellant throughout the coast.

**First primary contact came 1.888 s later and 28.6 m west of the predicted crossing.** Both longitudes rounded to **0.02° E** (forecast 0.020049°, actual 0.019025°). The map excludes drag and tracks the centre reaching zero altitude. Hardware hit with the centre still 3.62 m high.

- The 30-second search ended with a repeat touchdown at 843.72 s on the event strip. Replaying from the save isolated the first.
- At tick 98,577 (821.475 s) the primary was 18.94 m high, travelling at 1,839.17 m/s.
- Adding **0.009** brought the clock to 821.484 s with 0.08 tick pending. Tick 98,578 was solved at **821.483333 s**, displayed as **T+ 00:13:41** with **Touchdown** at **821.48 s**. Contact-point closing speed reached 1,837.87 m/s. The deck said **PAD** and the map said **Grounded**, but the primary was moving at 276.4 m/s after impact. It bounced on the next tick.

## One change to test

Keep the two **Ground track** labels separate when their markers are close. Repeat steps 1–5 at 1280 × 800. Before and after pinning the endpoint, both event names and delays should be readable without panning or zooming. Check that they still point to the correct diamonds and that the pinned time, speed and position match this run.
