# Open Orbit contributor contract

For orientation, use [the context map](docs/12-domains.md), `python3 tools/contexts.py show CONTEXT` and `python3 tools/contexts.py impact PATH`. The output suggests owners and focused tests. It cannot prove a runtime dependency is absent. [Task files](docs/agent-coordination.md) and [test suites](docs/proposals/suites.md) can live beside their own domain's records. The project is public. Do not include private checkout locations, credentials, personal contact data, raw coordination exports or real player saves in public reports.

Read README.md, docs/01-vision.md, docs/09-architecture.md and the chapter for your requirement. The current shared goal is a sandbox that starts in the assembly hall. Players can design their own hardware, fly it to orbit, switch to another vehicle and resume after saving. The earlier program, freight, crew and training experiments have source regressions and independent checkpoints. Keep the desktop entry in client/sandbox/main.tscn. See docs/10-verification.md for tested behavior and pending scenarios.

1. Run `python3 tools/verify.py` from a clean checkout before editing. Report baseline failures separately. Use the standard Godot 4.7.2 stable executable, set GODOT to its absolute path if needed.
2. Use `python3 tools/tasks.py ready` and `python3 tools/tasks.py show TASK-ID` with the coordinator. Record the base commit, task, dependent merges and paths in your claim. One branch and worktree per task. Optional local claims coordinate linked Git worktrees. See docs/agent-coordination.md for commands.
3. Stay within that task's write scope. New adjacent Godot .uid files belong to their script. Never edit generated .godot files. If you need a shared interface, propose a small contract change first. No unrelated formatting or refactors.
4. Add a failing test that exposes the requirement, then implement the minimum complete change. Standalone Godot tests must extend SceneTree and exit nonzero on failure. Run them with `godot --headless -s tests/<name>.gd`. A contributor or the integrator can register a test with a file under tests/suites/. Never loosen a tolerance, regenerate a golden file or skip a failure to get green.
5. Keep physics in SI, qualify frames and ticks, and use stable IDs. Core logic cannot access real time, the network, display nodes or global player saves. No hidden random seeds. Preserve old scenarios or provide an explicit migration. No imported game assets.
6. Re-run verification, include commands, check IDs, any seed, first divergence, performance delta and remaining risks in the handoff. Preserve failures in the report. Require independent review for shared contracts, licenses, CI, save data and payment rules.
7. Respect LICENSE and asset provenance. Never paste secrets into tests. No production credentials, unreviewed binaries, external uploads, remote pushes or release activity as part of an ordinary coding task.

Focused checks such as `python3 tools/check.py --suite dispatch` have their own reports. Use them to reproduce a fault between full verification runs. See the [coordination guide](docs/agent-coordination.md) for examples.

## Project owner direction

Document every proposed constraint in [the human review record](docs/constraint-review.md) or its linked proposals. Leave new limits inactive until a human reviews and approves them. Record the human decision, never infer approval from agent reviews or a passing test. Do not add arbitrary caps to simulation time, player actions or content to make a test pass.
