# Open Space Program

[![Flight checks](https://github.com/NightTrek/open-space-program/actions/workflows/check.yml/badge.svg)](https://github.com/NightTrek/open-space-program/actions/workflows/check.yml)

**Open Orbit** is an original space engineering and logistics game in Godot 4. Design a carrier, lift off from an ocean platform on Vela, take over guidance and bring a capsule home. Keep a fleet in a shared world. The longer-term goal is to support crews, settlements and dependable trade across planets.

![Kestrel in a 150 km orbit over Vela, captured from the running game](docs/assets/orbit.png)

## First flight

For a packaged game, see [desktop preview builds and downloads](docs/desktop.md). Linux and Windows use x86-64. The macOS app includes Intel and Apple Silicon binaries. The previews have no verified publisher signature.

To run the source, install the standard [Godot 4.7.2 stable](https://godotengine.org/download/archive/) build. Launch with `godot --path .` or open `project.godot` in the editor and run the main scene. The desktop sandbox starts with a two-stage Kestrel. No server, editor plugin or external data is needed.

1. Choose **Shipyard**. Select a stage to swap the tank or engine. Compare thrust to weight and ideal velocity change. Undo any changes to try a proven design first. **Petrel** adds a third stage and a heavier payload.
2. Choose **Launch**. Guidance climbs and circularizes at 150 km by default. Change the target in kilometres or take manual control. Drag and scroll around the vehicle to inspect it. Double-click to reset the camera.
3. Choose **+ 500 seconds** to reach orbit with the example design. The simulator pauses after a jump. **Map** shows the two-body coast and other vessels. Choose **Save**, close the game and use **Restore** to resume from disk.
4. In **Flight**, choose **Return**, then **+ 4000 seconds**. Watch the descent at a slower rate by selecting **10×** instead. **Log** shows separation times, deployment, contact speed and the mass ledger. Copy any flight back into the yard without modifying the original.
5. Launch a second ship. Choose a vessel on the **Program** page to switch. **Load previous save** recovers the backup of the last valid checkpoint. Training has its own independent checkpoint.

| In flight | Action |
| --- | --- |
| Space | Pause or resume |
| W / S | Raise or lower throttle |
| A / D | Adjust pitch from local vertical |
| X / G | Cut thrust or resume launch guidance |
| M | Open the orbit map |
| Mouse wheel | Adjust camera or map zoom |

This is a pre-production build. The flight model is a planar point mass with atmospheric drag, finite thrust, automatic and manual staging, vacuum coasts, guided return and progressive canopy inflation. The exterior is rendered in 3D. Dropped stages leave the mass ledger of the active craft and appear visually at separation. They have no independent trajectory yet. The orbital freight exercises below are separate from the launch sandbox. See [what is tested](docs/10-verification.md) for the distinction between current evidence and longer-term goals.

## First Freight training

Open **Training**. Load filters, burn, save and close. Reopen, enter Training, restore, coast, match, dock and hand over the cargo. A correct run delivers 200 kg, leaves 46.04 kg of propellant and earns 600 credits. Fly again starts a fresh mission. The schematic map assumes a pre-aligned, coplanar encounter.

## Fly the last kilometre

Choose **Fly final kilometre** at the start. This places a loaded tug 1,000 m out, aligned, cleared and closing at 2 m/s. Each control runs for a fixed duration, with motion paused between commands. Save and restore share a slot with First Freight.

1. Choose **Coast 465 s**, then **Brake 12 s**. Check that you reach 0.8 m/s before crossing 50 m.
2. **Coast 62.5 s** to the braking point, then **Brake 20 s**. A soft capture interrupts the pulse.
3. Choose **Hold 238 ticks**, save at 239/240 and restore. **Step 1 tick** locks the berth. Hand over the filters to get paid.
4. For a missed approach, start fresh, coast 490 s and coast another 10 s. Retreat, coast 10 s, accelerate inward for 40 s, then brake for 20 s to retry. Reset approach restarts the exercise without changing the saved checkpoint.

This is a fixed-axis training exercise with a relative-motion solver, lateral dynamics in the core and a constrained soft capture. Thruster fuel, attitude control and two-body momentum exchange during contact are outside this trainer. The trainer has no prescribed command count or flight duration.

## Work on the next milestone

Read [AGENTS.md](AGENTS.md), [CONTRIBUTING.md](CONTRIBUTING.md) and [the human review record](docs/constraint-review.md). The [coordination guide](docs/agent-coordination.md) explains the task graph and optional atomic claims across linked Git worktrees. The graph exposes evidence for completed tasks and can be inspected without launching any workers.

```sh
python3 tools/tasks.py ready
python3 tools/tasks.py status --milestone M3
python3 tools/verify.py
python3 tools/verify.py --rendered
godot --path . -- --self-test
```

Tests use Python 3.10+ and the standard library. If Godot is outside PATH, export GODOT as the absolute path for verification. The local baseline is Linux x86-64. Headless checks and rendered checks run in disposable user directories. The rendered variant needs a display. The self-test drives the production scene and uses a separate temporary checkpoint.

See `reports/checks.json`, `reports/rendered.json`, the [rendering workload](bench/README.md) and the [hosted checks](https://github.com/NightTrek/open-space-program/actions/workflows/check.yml). The software-rendered smoke test has no bearing on physical GPU performance.

## Design edition 0.1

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

## License and provenance

[MIT + NO CLAUDE 1.0](LICENSE), SPDX identifier `LicenseRef-MITNC-1.0`, is a source-available license with exclusions broader than training. It is neither standard MIT nor OSI open source. The [frozen template](https://github.com/the-shop/mitnc/blob/main/versions/MITNC-1.0/LICENSE) has Git blob ID 52c7eee9b8e8f71d992f3824ba33809580a2261d before substitution of the project copyright holder.

This edition was generated with OpenAI Codex under user direction. The client builds its own geometry, terrain backdrops, effects and diagrams from code and uses the engine fallback font. The preview above is an in-game screenshot. No engine binary, external game content or third-party artwork is included. Distributors of exported builds must also include [Godot and third-party notices](https://godotengine.org/license/).
