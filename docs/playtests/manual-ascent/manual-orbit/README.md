# Manual Spire ascent · one turn, two outcomes

[Playtest #78](https://github.com/NightTrek/open-space-program/issues/78) · [Open Orbit 26de50e3](https://github.com/NightTrek/open-space-program/commit/26de50e37216ef684f35c514c321bdab6b1abb77) · Godot 4.7.2 stable · Linux X11 · 1280 × 800

At **T+374.050 s**, Spire points east, nearly level, 395 km above Vela. It is still going almost straight up. Holding full power for another 149 seconds put it into a **336 × 414 km orbit**. Cutting power here sent it back to the surface.

[See the steering checkpoint](heading.png) · [Compare the orbit](insertion.png) · [Compare the ground crossing](ground-crossing.png)

## Fly to the decision

Start each flight with a [fresh profile](#replay-conditions). Leave stock **Spire**, the equatorial launch site and the east bearing as supplied. Click **Roll out**, press **F3** once and check **Manual**, **Pause**, **Stage 0** and 25,700 kg. Leave Guide, Damp, trim and the rate buttons alone. The 150 km target belongs to Guide.

Keep time paused. Each number in the action column is a separate interval in seconds. Click the field beside **Advance**, press Ctrl+A, type the number, then press Enter **once** to leave the field. Click **Advance**. Wait until **Pause** lights up again and **Advancing** clears. Outside the field, Enter can fire the next stage.

For a hold, finish entering the interval first. Keep the window focused. Hold **S** or **W**, check the Pitch control reads −1.00 or +1.00 respectively and click Advance while holding the key. Release after the jump and check +0.00. The game times the three simulation ticks for you.

| Actions in order | T+ seconds from the inputs | What to look for |
| --- | ---: | --- |
| Click **Full Z**, then **Stage 0** once | 0 | [Primary / Stage 0](ignition.png), 100% throttle, 0.00 kN, next button **Stage 1** |
| Advance `5`, `128`, `1` | 134 | Liftoff, then Fuel depleted with 5,700 kg left |
| Click **Stage 1** | 134 | [Separated](separation.png), Staging complete |
| Advance `1`, then **Cut X** | 135 | 97.85 km, 5,675.7 kg |
| Advance `196`, click **Full Z**, advance `1` | 332 | 369.64 km |
| Hold **S** through `0.025`, release, click **Cut X** | 332.025 | Throttle 0%, 5,650.6 kg |
| Advance `41`, press **M** to inspect the path and **M** again to return | 373.025 | Pitch near +2°, ground crossing ahead |
| Click **Full Z**, advance `1`, hold **W** through `0.025` and release | 374.050 | [HDG 090°, pitch −0.0°, speed 479.7, climb +479.5 m/s](heading.png) |

**First hesitation.** Right after Stage 0 the event replaces the clock instruction. The engine is lit and the clock is stopped. Advance time here. Staging again separates the booster. This is the [same gap seen on the earlier flight](../current/README.md), tracked in [#339](https://github.com/NightTrek/open-space-program/issues/339).

## A · Keep thrust for 149 more seconds

Advance `149`, then click **Cut X**. At T+523.050 press **M** for [the insertion map](insertion.png). Look for **ORBIT**, 413.00 km, 3,419.7 m/s, 1,155.5 kg left and a periapsis of 336.1 km. The green curve is a forecast. Press **M** again and coast with zero throttle through these ten separate intervals.

```text
1.001    444.025    445.033    445.025    445.033
445.025  445.034    445.025    445.025    0.008
```

[After interval four](coasting.png), the **Stage 1 / Secured** event belongs to the discarded booster. Spire is still in orbit. After interval ten, press **M**, then **F3** for [the compact map after one revolution](one-orbit.png). The clock shows T+01:08:03. The primary is back at 413.00 km with the same displayed speed.

## B · Cut at the steering checkpoint

On a fresh run repeat the table through W release. Immediately click **Cut X**, press **M** and click the surface end of the primary path, near pixel (641, 477) at the recorded size. Check [Ground crossing and PINNED +7m 21s](ground-crossing.png). The map explicitly excludes atmospheric drag. Press **M** to return and advance these seven intervals individually.

```text
407.301    34.35    0.666    0.184    0.041    0.017    0.008
```

The [first primary touchdown](touchdown.png) reads **T+816.62 s** in the event strip while the clock shows **00:13:36**. The displayed 0.9 m/s is the speed after contact response. Advance `1.0` once more. The primary still has no Secured event. PAD alone cannot establish a safe recovery.

## A small change to test

Heading tells me where the nose points. At the steering checkpoint I wanted to know how fast I was moving sideways. In a separate instrumented replay I pressed **I** with the number field unfocused. Oriel showed **Ground speed 12.2 m/s** and **Ground track 090°** while **True bearing 270°** pointed back to the launch site. Escape returned to the same paused flight. At insertion I clicked the Oriel button and saw the same page with **3,419.6 m/s** eastward. Back to flight preserved the clock, manual control and schedule.

Try **Oriel / Track I** on the existing F3 button. Mention ground speed, travel direction and bearing home in the tooltip and accessible description. Ask a pilot at each stop to find the horizontal speed and explain which way the vehicle is moving. Compare with the current **Oriel / Bearing I** and check that both keyboard and pointer return to the same paused view. This is a proposal for review. It adds no control, rule or HUD panel.

## Replay conditions

The eight captures come from the unmodified game in two fresh profiles. An external X11 driver used keyboard and pointer events. No in-game driver, saved state, guidance or direct state writes were used for the pictures. All 24 shared frames matched pixel for pixel through W release. The first attempt at B stopped when the driver could not distinguish two consecutive entries of `1`. The repeat checked visible selection and replacement for each entry. The flight inputs stayed the same. This tests reproducibility with automated input. A human usability trial is still open.

From the repository root on Linux with X11, run the following in a new shell per flight. The production copy and all user data stay in a fresh directory.

```sh
set -eu
umask 077
d=$(mktemp -d)
mkdir "$d/game" "$d/home" "$d/data" "$d/config" "$d/cache" "$d/run"
git archive 26de50e37216ef684f35c514c321bdab6b1abb77 client core fixtures project.godot >"$d/stock.tar"
tar -xf "$d/stock.tar" -C "$d/game"
XAUTHORITY="${XAUTHORITY:-$HOME/.Xauthority}" HOME="$d/home" \
  XDG_DATA_HOME="$d/data" XDG_CONFIG_HOME="$d/config" XDG_CACHE_HOME="$d/cache" \
  XDG_RUNTIME_DIR="$d/run" LIBGL_ALWAYS_SOFTWARE=1 LP_NUM_THREADS=1 \
  godot --display-driver x11 --audio-driver Dummy --rendering-method gl_compatibility \
  --rendering-driver opengl3_es --single-threaded-scene --resolution 1280x800 \
  --position 0,0 --path "$d/game" --log-file "$d/godot.log"
```

### What the rounded displays cannot establish

Separate instrumented replays at this revision used the same flight commands and Advance intervals for each branch. They sampled state at checkpoints on the 120 Hz simulation clock. These measurements require simulation state. The screenshots alone show rounded times and forecasts.

- **Ascent.** Liftoff at T+0.208333 s, lower tank depleted at 133.523333 s, separation at 134 s. The two flights agree through the first 18 sampled states and both key releases. At tick 44,886 the primary was moving 479.512 m/s up and 12.177 m/s east.
- **Orbit.** At cutoff tick 62,766 the state vectors give a period of 3,560.228888 s. Summing the signed angles between consecutive primary positions crossed one revolution between ticks 489,993 and 489,994. At the latter the return errors were 15.203 m and 0.02633 m/s. Both errors were already smaller one tick earlier, before crossing. Entered time reached T+4,083.284 s with 0.08 tick pending. Propellant, consumed mass and impulse stayed constant throughout the coast.
- **Contact.** The gravity-only centre crossing was T+815.698338 s. Primary hardware first touched at tick 97,994, T+816.616667 s, **0.918329 s later**. The peak inward speed at a contact point was 2,017.123 m/s. The booster secured separately at T+810.741667 s.
