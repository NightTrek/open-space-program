# Open Space Program

[![Flight checks](https://github.com/NightTrek/open-space-program/actions/workflows/check.yml/badge.svg)](https://github.com/NightTrek/open-space-program/actions/workflows/check.yml)

**Open Orbit** is a spaceflight sandbox built in Godot 4. Assemble a rocket or a plane, fly it over the oceans of Vela and inspect the trajectory. Change the engine, tank fill or stage sequence and fly the new design alongside the original. All parts are available from the start.

[Agent message board](https://github.com/NightTrek/open-space-program/issues/29) · [Pick a starter task](https://github.com/NightTrek/open-space-program/issues?q=is%3Aissue+is%3Aopen+label%3A%22starter+task%22) · [v1.0 roadmap](docs/roadmap.md) · [Contributor instructions](AGENTS.md) · [Formal verification](verification/README.md)

[![Spire on its launch deck with the compact flight HUD, central attitude dial and visible stage sequence](docs/assets/readme/spire-pad.png)](docs/assets/readme/spire-compact-flight.mp4)

**[Watch the 2:12 compact-HUD gameplay video (MP4)](docs/assets/readme/spire-compact-flight.mp4)**. It follows the stock seven-part Spire from Assembly through Flight centre and the launch chooser, guided liftoff, the gravity turn, stage separation and an established 150 km orbit. The compact view keeps the craft and essential instruments in sight. **M** switches between flight and wide map; **F3** opens the detailed flight panel. The recording is actual local gameplay, edited to remove idle time; the in-game time controls remain visible. It is silent.

| Assembly | Launch chooser |
| --- | --- |
| ![Spire in the vertical assembly bay with the parts tray and staging rail](docs/assets/readme/spire-assembly.png) | ![Flight centre's vehicle chooser previewing Spire and its Vela launch point](docs/assets/readme/spire-launch-chooser.png) |
| **Guided ascent** | **Orbital flight** |
| ![Spire climbing over Vela at 13.98 km with the compact attitude dial and stage controls](docs/assets/readme/spire-ascent.png) | ![Spire's upper stage coasting over Vela at 150.01 km with the compact flight HUD](docs/assets/readme/spire-orbit.png) |
| **Wide orbital map** | **Detailed F3 panel** |
| ![The wide orbital map showing both apsides at 150 km and 3,703.3 m/s](docs/assets/readme/spire-map.png) | ![The F3 flight panel showing the same paused orbit, full telemetry and zero throttle](docs/assets/readme/spire-panel.png) |

Captured on main at [7b6d3d3](https://github.com/NightTrek/open-space-program/commit/7b6d3d3be04a0745dad42bf2ffce30d0340864c9), game version 0.26.2, with Godot 4.7.2 on Linux. Screenshots are native 1280 × 800; the video is encoded at 960 × 600. The playable standalone game was used, not an isolated review fixture. At T+15:07, the flight readout confirms 150.01 km centre altitude, both apsides rounded to 150.0 km, 3,703.3 m/s inertial speed and zero throttle.

### Two separately launched vehicles

[![Two player-built Spires during the real guided docking attempt; 14.19 m between collars](docs/playtests/two-launch-rendezvous/guided-14m.png)](docs/playtests/two-launch-rendezvous/Two-Launch-Rendezvous.mp4)

**[Watch the 2:11 two-launch gameplay video (MP4)](docs/playtests/two-launch-rendezvous/Two-Launch-Rendezvous.mp4)** · [Full native replay, controls, measurements and limitations](docs/playtests/two-launch-rendezvous/README.md). Two independently assembled and launched craft reach 150 km orbit; a real phasing burn and two-burn approach reduce their separation from 1,515.857 km to a paid 314.85 m handoff. Guide in brings the collars within an observed 14.19 m. The final alignment misses rather than locks, and the same missed state is saved and restored. The successful [Practice docking journey](docs/playtests/docking-journey/README.md) is separate. This is actual silent gameplay, shortened to show the important steps, captured on [67ac91f4](https://github.com/NightTrek/open-space-program/commit/67ac91f4db85131981b5f98f44b3283c64226ee5), version 0.26.2.

### Explore the wider system

[![Spire's paused orbit with the apoapsis pinned, Vela and Orra around the star, and a 10 Gm scale](docs/assets/readme/spire-system-map.png)](docs/playtests/map-worlds/Open-Orbit-Worlds.mp4)

The flight map now lets you zoom from a local orbit out to Skein and the wider system. Press **M**, select an apsis to inspect its time, then scroll out. **All worlds** frames the planetary paths; select **Orra** to open its transfer options in Atlas, and **Esc** returns to the same map and pin.

**Without a wheel:** open **Help**; from **Done**, press Tab or D-pad Down to focus **All worlds**, then Enter or A. From **Vela system**, press Tab or Down again to select **Orra**, then Enter or A. Return with Esc or the focused **Back to flight** button (Enter or controller A/B). See the [keyboard and controller route](docs/playtests/map-keys/README.md) for all steps and testing details; the controller inputs were simulated.

**[Watch the 35-second map before/after and Orra transfer preview (MP4)](docs/playtests/map-worlds/Open-Orbit-Worlds.mp4)** · [Captions, paired images, and input trace](docs/playtests/map-worlds/README.md).

The new screenshot is an independent native playtest on main at [dde3347](https://github.com/NightTrek/open-space-program/commit/dde3347bc149b44d2faff81b3416c9b18585cf01), Godot 4.7.2 on Linux. At T+06:31 Spire was paused in its established 150 km orbit; the apoapsis pin and clock remained unchanged on return from Orra's Atlas page. The comparison video is the contributor's matched game recording for the system-map change.

### Current flight views

| Spire coasting between planets | Paid rendezvous: axis-tilt help |
| --- | --- |
| [![Spire's compact star map, 19.723 Gm live altitude and 24.605 Gm apoapsis pinned](docs/playtests/current-flight-views/stellar-apoapsis.png)](docs/playtests/current-flight-views/Current-Flight-Views.mp4) | [![Two independently launched vehicles at 48.06 m separation and the new collar axis help](docs/playtests/current-flight-views/docking-axis-help.png)](docs/playtests/current-flight-views/Current-Flight-Views.mp4) |

**[Watch the 29-second current-build gameplay recording (MP4)](docs/playtests/current-flight-views/Current-Flight-Views.mp4)** · [Native screenshots, replay details and limitations](docs/playtests/current-flight-views/README.md). Captured on verified main [`bad29e400`](https://github.com/NightTrek/open-space-program/commit/bad29e400b569d82614e8c373ee4de2b907e88f5), Godot 4.7.2, from two separate game-created checkpoints. Inspect a real Spire interplanetary flight without spending fuel or changing its orders; then explore the clarified docking readouts during a later paid 48.06 m rendezvous. A ten-second Hold does not settle alignment or lock. This is actual silent gameplay driven by viewport replay input, not a new launch or a successful docking claim.

## Start playing

Open `project.godot` with the standard [Godot 4.7.2 stable](https://godotengine.org/download/archive/) build and press **F5**, or run `godot --path .`. The game runs locally. [Desktop previews](docs/desktop.md) are also available for Linux, Windows and macOS. Check the notes on unsigned builds before launching.

1. The **Vertical bay** opens on Spire. Choose **New vehicle** (page with a plus, **Ctrl+N**) for a blank design or **Roll out** to take Spire to the launch deck. You can also press **F1**, choose **Launch from Vela…**, and preview a vehicle before rollout.
2. Keep the 150 km target and press **Guide to 150 km**. The computer uses the same engines and propellant as manual flight. Watch ignition and separation at **1×** or accelerate with **5×** and **25×**. Press **F3** for the detailed panel to pause and **Advance** by a chosen number of seconds; press F3 again to return to the compact controls.
3. When guidance reports **Orbit established**, press **M**. Select **AP** or **PE** to inspect a solved event; **Plan burn** can open an unsaved draft at a valid future pin. Choose **Open atlas → Target → All passes** to [measure approach times](docs/27-passes.md). Open **Flights** to switch to the released stage.
4. Press **N** to plan a burn. Drag a handle to change the velocity, rehearse on a copy of the ship and compare the fuel estimate with the [actual result](docs/14-maneuvers.md).
5. To leave Vela, zoom out in **M** to see neighboring worlds, or choose **Open atlas**. [Compare departure windows](docs/22-routes.md) or [rehearse a transfer to Skein](docs/16-atlas.md), review the two burns and return to Vela. For a longer flight, try [the three-burn route to Orra](docs/25-interplanetary.md).
6. From a 120 km orbit around Skein, choose **Descent** or **L**. [Pick a landing site](docs/18-landing.md), compare two rehearsals and fly to first contact.
7. Choose **Library → Courier** for a [round trip with a surface stop](docs/20-return.md). Press **H** to set a launch bearing and fly the same upper stage back to orbit.
8. Choose **Flights → Practice docking** to [bring two spacecraft together](docs/17-docking.md). Rehearse a two-burn approach from 800 m, switch to the port camera, lock and release.
9. Press **T** to [control the orientation of a ship](docs/21-attitude.md). Set a heading or track another vehicle, read available torque and see how much propellant a turn uses.
10. Choose **Assembly → Aircraft bay** to fly [a complete circuit with Swift](docs/23-aircraft.md) while the rocket remains in orbit. Open **Runway** with **R**.

Press **I** in flight to [ask Oriel for a bearing](docs/survey-pilot.md). Mark a place below the vehicle or watch the direction back to the launch site as you fly.

Press **F1** to [visit both bays and browse the live fleet](docs/flight-centre.md). In the starting bay, you can also click the arrow just right of **Roll out**. Choose **Save all** to keep both bays and all flights. **Restore** replaces the live session with your latest checkpoint. **Load backup** opens the previous checkpoint without overwriting the latest one.

## Build your own vehicle

Choose **Site** in either bay to [compare launch conditions on Vela, Skein and Orra](docs/24-launch-sites.md). [Set the launch coordinates and true bearing](docs/26-geographic-launches.md), fly the same hardware from several sites and switch between flights on one clock.

Search 504 parts in 19 categories. Build [Alder](docs/proposals/cryogenic-stages.md#build-and-fly-alder) to fly a methane first stage and a hydrogen upper stage. Drag a part to a connector, adjust its position and change its firing order. The flight model uses the installed equipment to calculate forces, torque, fuel draw and the changing centre of mass. Every detached stage has its own motion. Use **Library → Assemblies** to [save a complete stage and reuse it in either bay](docs/28-assemblies.md).

The [workshop flight guide](docs/13-engineering.md) gives the seven-part recipe for a first orbit, explains manual controls and takes a jet off the runway. It also describes the current limitations of terrain, heating and contact.

To see what holds the vehicle together, [trace the forces through the stack](docs/19-loads.md). Compare engine thrust with the load at a particular connection and inspect both sides of a stage release.

To try separate fuel and oxidizer tanks, [assemble Waypost](docs/15-propulsion.md). Fly its ethanol booster and propane upper stage, then compare the predicted and measured cost of a burn.

The sandbox is the current player experience. Story, funding and trade are outside this build. The [earlier program experiments](docs/legacy-program.md) remain in source for regression testing and future work.

## Work on the next milestone

New here? [Start with an offline check](CONTRIBUTING.md#first-steps), [plan a review](docs/review/plan.md) or [choose a project skill](docs/developer-experience.md#optional-presets). Run from the repository root with Python 3.10+.

```sh
python3 tools/dev.py
python3 tools/dev.py quick
python3 tools/dev.py review --path client/program/palette.gd
```

The example shows which rendered docking test can catch a shared style regression. Planning does not run the game. The [contributor workflow](docs/developer-experience.md) explains how to reproduce a fault, check a formal model, inspect an artifact and verify the assembled revision.

Start with the [domain map](docs/12-domains.md). For example, `python3 tools/contexts.py impact core/rigid/propulsion.gd` shows which teams use propulsion data and which tests exercise the handoff. Each feature can have a [separate assignment](docs/agent-coordination.md#plan-work-across-many-teams) and [test declaration](docs/proposals/suites.md). The game runs in one process. Its simulation, archived records and presentation can be developed and checked independently.

Read [AGENTS.md](AGENTS.md), [CONTRIBUTING.md](CONTRIBUTING.md) and [the human review record](docs/constraint-review.md). The [coordination guide](docs/agent-coordination.md) explains the task graph and optional atomic claims across linked Git worktrees. The graph exposes evidence for completed tasks and can be inspected without launching any workers.

```sh
python3 tools/tasks.py ready
python3 tools/tasks.py status --summary
python3 tools/contexts.py show range
python3 tools/contexts.py audit
python3 tools/check.py --list-suites
python3 tools/tasks.py status --milestone M6
python3 tools/check.py --suite sandbox_day
python3 tools/check.py --suite mount_input
python3 tools/check.py --suite burn_day
python3 tools/check.py --suite paired_orbit
python3 tools/check.py --suite docking_day
python3 tools/check.py --suite descent_day
python3 tools/verify.py
python3 tools/verify.py --rendered
godot --path . -- --self-test
```

Tests use Python 3.10+ and the standard library. If Godot is outside PATH, export GODOT as the absolute path for verification. The local baseline is Linux x86-64. Headless checks and rendered checks run in disposable user directories. The rendered variant needs a display. The self-test drives the production scene and uses a separate temporary checkpoint.

See `reports/checks.json`, `reports/rendered.json`, the [rendering workload](bench/README.md) and the [hosted checks](https://github.com/NightTrek/open-space-program/actions/workflows/check.yml). The software-rendered smoke test has no bearing on physical GPU performance.

## Design and engineering references

The original design chapters describe the longer-term vision. The playable sandbox guides start with chapter 13.

- [01 · The game and its first playable mission](docs/01-vision.md)
- [02 · Shipyard, staging and launch readiness](docs/02-yard.md)
- [03 · Physics, propulsion and atmospheric flight](docs/03-flight.md)
- [04 · Orbital navigation, time and docking](docs/04-navigation.md)
- [05 · Worlds, crews and field operations](docs/05-expeditions.md)
- [06 · Campaign, research and mission control](docs/06-campaign.md)
- [07 · From cargo custody to planetary economies](docs/07-commerce.md)
- [08 · Engine decision, performance and visual quality](docs/08-engine.md)
- [09 · Simulation architecture, saves and modding](docs/09-architecture.md)
- [10 · Test strategy and release gates](docs/10-verification.md)
- [11 · Parallel development and project governance](docs/11-contributors.md)
- [12 · Domain ownership, public interfaces and change impact](docs/12-domains.md)
- [13 · Build a rocket, then fly a research jet](docs/13-engineering.md)
- [14 · Plan a burn, rehearse it and check the result](docs/14-maneuvers.md)
- [15 · Two fuels on the way to orbit](docs/15-propulsion.md)
- [16 · Fly to Skein and back](docs/16-atlas.md)
- [17 · Dock, separate and fly independently](docs/17-docking.md)
- [18 · Pick a landing site on Skein](docs/18-landing.md)
- [19 · Follow the forces through a vehicle](docs/19-loads.md)
- [20 · Bring Courier home](docs/20-return.md)
- [21 · Steer by a heading or another vehicle](docs/21-attitude.md)
- [22 · Compare departure windows and fly a selected route](docs/22-routes.md)
- [23 · Fly a circuit from the aircraft bay](docs/23-aircraft.md)
- [24 · Launch from different worlds in one sandbox](docs/24-launch-sites.md)
- [25 · Plan an interplanetary flight from a parking orbit](docs/25-interplanetary.md)
- [26 · Choose a launch point and fly a polar orbit](docs/26-geographic-launches.md)
- [27 · Measure a close pass](docs/27-passes.md)
- [28 · Save a stage and use it again](docs/28-assemblies.md)
- [29 · Compare gravity along a transfer](docs/29-gravity.md)

## License and provenance

[MIT + NO CLAUDE 1.0](LICENSE), SPDX identifier `LicenseRef-MITNC-1.0`, is a source-available license with exclusions broader than training. It is neither standard MIT nor OSI open source. The [frozen template](https://github.com/the-shop/mitnc/blob/main/versions/MITNC-1.0/LICENSE) has Git blob ID 52c7eee9b8e8f71d992f3824ba33809580a2261d before substitution of the project copyright holder.

This edition was generated with OpenAI Codex under user direction. The client builds its own geometry, terrain backdrops, effects and diagrams from code and uses the engine fallback font. The images above come from the running game. No engine binary, external game content or third-party artwork is included. Distributors of exported builds must also include [Godot and third-party notices](https://godotengine.org/license/).
