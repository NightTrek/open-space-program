# Open Orbit

Build a ship, fly a route, keep a community supplied. This is a working name for an original space engineering game. This repository contains the design, a runnable **M0** orbital logistics exercise and the contributor environment for **M1**. It is pre-production software.

## Run First Freight

Use standard [Godot 4.7.2 stable](https://godotengine.org/download/archive/) and Python 3.10+ for tests. The local baseline is Linux x86-64. No editor import, paid service or add-on is required for the tests.

```sh
python3 tools/verify.py
godot --path .
```

If Godot is outside PATH, export GODOT as the absolute path for verification and use that executable for launch. Alternatively import project.godot in the Godot editor and run the main scene.

Load filters, burn, save and close. Reopen, restore, coast, match, dock and hand over the cargo. A correct run delivers 200 kg, leaves 46.04 kg of propellant and earns 600 credits. Fly again starts a fresh mission. Saving replaces the single checkpoint. Headless checks use a separate temporary directory.

The map is schematic and the encounter uses a pre-aligned, coplanar transfer. The button sequence models command order, fuel, time, persistence and payment. Manual control, physical docking, the shipyard, surface exploration and planetary markets are specified future work.

## Work on the next milestone

Read [AGENTS.md](AGENTS.md) and [CONTRIBUTING.md](CONTRIBUTING.md). The common goal is a recoverable, controllable final kilometre with safe save and restore. Run `python3 tools/tasks.py` for the four independent starting tasks, then inspect [the task definitions](tasks/m1.json) and [the shared state](fixtures/approach.json). No workers or remote jobs start automatically.

The verification command runs six task graph tests and 227 Godot assertions, including cross-process input and saves. See reports/checks.json after running. CI configuration is supplied for GitHub Actions. No hosted CI or GPU result is claimed.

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
