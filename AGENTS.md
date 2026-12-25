# Open Orbit contributor contract

Read README.md, docs/01-vision.md, docs/09-architecture.md and the chapter for your requirement. The current shared goal is a real journey from sea launch through orbital navigation and cargo operations to a persistent expedition. Preserve the earlier freight and docking training journeys. See docs/10-verification.md for tested behavior and pending scenarios.

1. Run `python3 tools/verify.py` from a clean checkout before editing. Report baseline failures separately. Use the standard Godot 4.7.2 stable executable, set GODOT to its absolute path if needed.
2. Use `python3 tools/tasks.py ready` and `python3 tools/tasks.py show TASK-ID` with the coordinator. Record the base commit, task, dependent merges and paths in your claim. One branch and worktree per task. Optional local claims coordinate linked Git worktrees. See docs/agent-coordination.md for commands.
3. Stay within that task's write scope. New adjacent Godot .uid files belong to their script. Never edit generated .godot files. If you need a shared interface, propose a small contract change first. No unrelated formatting or refactors.
4. Add a failing test that exposes the requirement, then implement the minimum complete change. Standalone Godot tests must extend SceneTree and exit nonzero on failure. Run them with `godot --headless -s tests/<name>.gd`. The integrator registers each accepted test in verification. Never loosen a tolerance, regenerate a golden file or skip a failure to get green.
5. Keep physics in SI, qualify frames and ticks, and use stable IDs. Core logic cannot access real time, the network, display nodes or global player saves. No hidden random seeds. Preserve old scenarios or provide an explicit migration. No imported game assets.
6. Re-run verification, include commands, check IDs, any seed, first divergence, performance delta and remaining risks in the handoff. Preserve failures in the report. Require independent review for shared contracts, licenses, CI, save data and payment rules.
7. Respect LICENSE and asset provenance. Never paste secrets into tests. No production credentials, unreviewed binaries, external uploads, remote pushes or release activity as part of an ordinary coding task.

Focused checks such as `python3 tools/check.py --suite dispatch` have their own reports. Use them to reproduce a fault between full verification runs. See the [coordination guide](docs/agent-coordination.md) for examples.

## Project owner direction

Document every proposed constraint in [the human review record](docs/constraint-review.md) or its linked proposals. Leave new limits inactive until a human reviews and approves them. Record the human decision, never infer approval from agent reviews or a passing test. Do not add arbitrary caps to simulation time, player actions or content to make a test pass.
