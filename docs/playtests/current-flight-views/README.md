# Current flight views — 30 December 2026

Captured from the production game on verified main [`bad29e400`](https://github.com/NightTrek/open-space-program/commit/bad29e400b569d82614e8c373ee4de2b907e88f5), tree `6f362044ec82a3d0e977c5f043d9fedbbc7fd7ae`, Godot 4.7.2 stable, Linux/X11 software rendering, native 1280 × 800. The [full main check](https://github.com/NightTrek/open-space-program/actions/runs/52696848681) passed before recording. This is a new capture of two separate restored, game-created journeys; not new ascent footage or a staged successful dock. The silent video records the actual rendered game with ordinary viewport input driven by replay scripts, removing startup and idle time and adding a caption below the image.

**[Watch Current Flight Views (MP4)](Current-Flight-Views.mp4)**

## Spire on its way to Orra

| Now — inspect apoapsis | Apoapsis pinned — inspect periapsis |
| --- | --- |
| ![Spire compact map, Now at 19.723 Gm and apoapsis tooltip at 24.605 Gm](stellar-now.png) | ![Apoapsis pinned at 24.605 Gm, live flight at 19.723 Gm, periapsis hover](stellar-apoapsis.png) |

![Return to the paused compact flight, Spire against the stars](stellar-flight.png)

- Replay: use the stock Spire interplanetary journey in `tests/astrodynamics/parking_day.gd` (`parking_find` then `parking_depart`), then restore the departure checkpoint on the production scene. At T+2,279,227 s (day 26), the active primary is Star and two scheduled orders remain.
- Press M, inspect AP (24.605 Gm, +96.62 days), click AP to pin it, inspect PE (19.723 Gm, +5h 17m), clear the pin and press M to return to the same paused flight. The live display remains 19.723 Gm. Fuel 1322.61630414026 kg, orders, clock, whole live snapshot and original copied save remain unchanged.
- Launch/departure checks 50/50 and 16/16 headless; native restored map replay 28/28, including visible text and two extra captures. [Matched before/after evidence](https://github.com/NightTrek/open-space-program/blob/9d5ca07af2e417b764620980294886e64dfcc963/docs/playtests/compact-height-review/README.md); [integrated review](https://github.com/NightTrek/open-space-program/pull/441#issuecomment-8211342417).

## A paid 48.06 m rendezvous — final docking remains open

| Restored handoff with the new axis-tilt help | After ten seconds of Hold |
| --- | --- |
| ![Two player-assembled craft at 48.06 m, showing face-to-face collar axes help](docking-axis-help.png) | ![Hold after ten game seconds, 50.34 m axial gap, 70.27 degree axis tilt; no lock](docking-after-hold.png) |

The separately launched chaser and receiver come from the [later real paid approach](https://github.com/NightTrek/open-space-program/issues/313#issuecomment-8193196272). Restore the saved handoff, choose F3 → Flights → Pair flights → Take control; select Exterior. Hover axis tilt and collar roll; the help explains the zero references, not how far to turn. Start paused at flight 03 age T+35,917.13 s (live range clock 36,757.445833 s), axial/face 48.06 m, lateral 15.2 cm, axis tilt 37.96°, collar roll −169.98°, 275.00 kg monopropellant.

Set the existing Hold gap to 48.06 m and Advance 10 s. The axial gap becomes 50.34 m, face 50.49 m, lateral 3.81 m, tilt 70.27°, 273.26 kg remaining; **no lock**. The intended behavior is not solved, and the original saved checkpoint remains unchanged. This replay is 32/32 native checks, including passive tooltip inspection and actual Hold readout refresh, not a new controller test or a claim that final approach works. [Prior matched before/after evidence](https://github.com/NightTrek/open-space-program/blob/5b161e8084927feff78196d48e91971e5240d2d4/docs/playtests/docking-angle-review/README.md) · [Open docking issue #409](https://github.com/NightTrek/open-space-program/issues/409).

The two sessions were recorded separately in disposable local profiles. No save files or external game assets are included. These are visual game observations, not an operating-system accessibility or physical GPU-performance claim.
