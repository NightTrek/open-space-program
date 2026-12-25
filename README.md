# Open Space Program

Build a ship, fly a route, keep a community supplied. Open Orbit is the working title for this original space engineering game. This repository contains the design, a runnable **M0** orbital logistics exercise and a playable **M1** docking trainer. It is pre-production software.

## Run First Freight

Use standard [Godot 4.7.2 stable](https://godotengine.org/download/archive/) and Python 3.10+ for tests. The local baseline is Linux x86-64. No editor import, paid service or add-on is required for the tests.

```sh
python3 tools/verify.py
godot --path .
```

If Godot is outside PATH, export GODOT as the absolute path for verification and use that executable for launch. Alternatively import project.godot in the Godot editor and run the main scene.

Load filters, burn, save and close. Reopen, restore, coast, match, dock and hand over the cargo. A correct run delivers 200 kg, leaves 46.04 kg of propellant and earns 600 credits. Fly again starts a fresh mission. Saving replaces the single checkpoint. Headless checks use a separate temporary directory.

The map is schematic and the encounter uses a pre-aligned, coplanar transfer. The button sequence models command order, fuel, time, persistence and payment. The shipyard, surface exploration and planetary markets are future work.

## Fly the last kilometre

Choose **Fly final kilometre** at the start. This places a loaded tug 1,000 m out, aligned, cleared and closing at 2 m/s. Each control runs for a fixed duration, with motion paused between commands. Save and restore share a slot with First Freight.

1. Choose **Coast 465 s**, then **Brake 12 s**. Check that you reach 0.8 m/s before crossing 50 m.
2. **Coast 62.5 s** to the braking point, then **Brake 20 s**. A soft capture interrupts the pulse.
3. Choose **Hold 238 ticks**, save at 239/240 and restore. **Step 1 tick** locks the berth. Hand over the filters to get paid.
4. For a missed approach, start fresh, coast 490 s and coast another 10 s. Retreat, coast 10 s, accelerate inward for 40 s, then brake for 20 s to retry. Reset approach restarts the exercise without changing the saved checkpoint.

This is a fixed-axis training exercise with a relative-motion solver, lateral dynamics in the core and a constrained soft capture. Thruster fuel, attitude control and two-body momentum exchange during contact are outside this trainer. The trainer has no prescribed command count or flight duration.

## Work on the next milestone

Read [AGENTS.md](AGENTS.md) and [CONTRIBUTING.md](CONTRIBUTING.md). The first four components and E1 integration are included. Run `python3 tools/tasks.py M1-01 M1-02 M1-03 M1-04 M1-05` for the next gate, then inspect [the task definitions](tasks/m1.json) and [the shared state](fixtures/approach.json). No workers or remote jobs start automatically.

The verification command runs six task graph tests and 441 headless Godot assertions, including cross-process input and saves. See reports/checks.json after running. Use `python3 tools/verify.py --rendered` with a display to run 444 Godot assertions including screenshots, plus the same six task graph tests. See reports/rendered.json and [the rendering workload](bench/README.md). GitHub Actions is configured to exercise both paths. The [hosted checks](https://github.com/NightTrek/open-space-program/actions/workflows/check.yml) run on Linux. Production GPU performance remains unverified. Read the [human review policy](docs/constraint-review.md) before proposing a new constraint.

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

This edition was generated with OpenAI Codex under user direction. The client draws its own schematic from primitives and uses the engine fallback font. No engine binary, external game content or third-party artwork is included. Distributors of exported builds must also include [Godot and third-party notices](https://godotengine.org/license/).
