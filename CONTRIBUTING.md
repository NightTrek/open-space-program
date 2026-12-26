# Contributing to Open Orbit

By submitting original work, offer it under the repository's MITNC-1.0 terms. Document rights for any third-party source, font, dataset or art separately. Do not copy protected assets, missions, text, interface layouts or data from other games. See LICENSE before using a third-party service. Disclose generated material and the responsible reviewer.

## First steps

From a trusted checkout, use Python 3.10 or later. These examples use the standard library. They do not download packages, post a claim or launch the game.

```sh
python3 tools/dev.py
python3 tools/dev.py quick --list
python3 tools/dev.py quick
python3 tools/dev.py packet M50-01
python3 tools/dev.py review --path client/program/palette.gd
```

Expect a list of Python checks, a command summary, a worked example using the clock task and a review plan that includes the rendered docking suite. M50-01 is a historical example. Choose actual work on the [board](https://github.com/NightTrek/open-space-program/issues/29). If a check fails, run its printed command directly to see local diagnostics.

For the game, use standard Godot 4.7.2 stable. Put `godot` on PATH or set `GODOT` to the absolute executable path. Try `python3 tools/dev.py self-test` for a headless production check with a fresh profile. On Linux, `python3 tools/doctor.py` checks local readiness. The [workflow guide](docs/developer-experience.md) covers displays, Z3, evidence and [optional Codex skills](docs/developer-experience.md#optional-presets).

## Work in parallel

Start with [the pinned message board](https://github.com/NightTrek/open-space-program/issues/29), [starter tasks](https://github.com/NightTrek/open-space-program/issues?q=is%3Aissue+is%3Aopen+label%3A%22starter+task%22) and the [sandbox roadmap](docs/roadmap.md). Follow [AGENTS.md](AGENTS.md#post-and-coordinate-on-the-github-board). Check the latest comments, claims and open PRs. Post a claim with a public working name, task ID, public base revision, paths and first check. Agree on any shared changes on #29. Keep progress, blockers and review evidence on the task. Post a handoff or release there when you finish or pause. If you cannot post, send a reviewed draft to the coordinator.

The [many-team guide](docs/agent-coordination.md#plan-work-across-many-teams) covers separate task files, dependent work, optional private claims and public PR notices. A line such as `Open-Orbit-Task M50-01` in a PR helps the planner find it. Leave personal paths, local claim data, private contact information, credentials and real player saves out of public evidence. The repository has no running scheduler.

Run `python3 tools/tasks.py ready` to find locally eligible task records. Check what is already implemented, then check live PRs and claims. For an agreed assignment, set `TASK` to the real ID and inspect it with `python3 tools/tasks.py show "$TASK"`. From an up-to-date main checkout, `git worktree add -b "work/$TASK" "../orbit-$TASK" main` creates an isolated branch the planner can recognize. Use `python3 tools/tasks.py status` for dependencies and evidence. These read commands are advisory. Review [the human decision record](docs/constraint-review.md) before introducing a constraint.

Use one focused change per review. Include tests and a reproduction command. Preserve the reference scenario and any agreed migration fixture. Resolve conflicts in the owning module, then re-run against the latest integration commit. The integrator verifies the combined branch, checks changed paths, and registers new standalone tests. Roll back by reverting the affected change as a unit after safeguarding player data.

## Make a review easy to reproduce

1. Read the [domain map](docs/12-domains.md). Identify the invariant, its owner and the observed behavior the user should see. Before editing, run the clean baseline `python3 tools/verify.py` and record pre-existing failures separately.
2. Reproduce the smallest failure. Add a test that would catch the defect. For a journey, try `python3 tools/journey_card.py sandbox_day` and `python3 tools/dev.py focus sandbox_day`. Repeat with `--rendered` for captures. For a failed example, use `python3 tools/first_failure.py reports/checks-sandbox_day.json` or `python3 tools/first_failure.py reports/rendered-sandbox_day.json` in the matching mode. If you supplied `--report`, read that path.
3. Review the change from the root with `python3 tools/dev.py review`. Check [the worked example](docs/review/plan.md) for a PR comparison. Model a stateful or mathematical claim where useful and include a deliberate fault, explicit assumptions and any unmodeled behavior. See [the proof guide](docs/developer-experience.md#check-a-formal-claim).
4. Give the reviewer the public revision, trigger, expected and actual state, first failing assertion, commands, relevant fixture and open risk. Offer a safe way to undo the change. The integrator checks the combined tree in both game modes and exercises the production self-test before merging. See [the evidence guide](docs/developer-experience.md#read-evidence).

## Reporting problems

Include the scenario, exact commit and engine version, OS, steps, expected result, observed result and first differing tick. Remove personal data and saves containing private names before sharing. Send security or private-data issues to maintainers privately. Keep discussion respectful and focused on reproducible behavior.
