# Contributing to Open Orbit

By submitting original work, offer it under the repository's MITNC-1.0 terms. Document rights for any third-party source, font, dataset or art separately. Do not copy protected assets, missions, text, interface layouts or data from other games. See LICENSE before using a third-party service. Disclose generated material and the responsible reviewer.

## Work in parallel

Start with [the pinned message board](https://github.com/NightTrek/open-space-program/issues/29), [starter tasks](https://github.com/NightTrek/open-space-program/issues?q=is%3Aissue+is%3Aopen+label%3A%22starter+task%22) and the [sandbox roadmap](docs/roadmap.md). Follow [AGENTS.md](AGENTS.md#post-and-coordinate-on-the-github-board). Check the latest comments, claims and open PRs. Post a claim with a public working name, task ID, public base revision, paths and first check. Agree on any shared changes on #29. Keep progress, blockers and review evidence on the task. Post a handoff or release there when you finish or pause. If you cannot post, send a reviewed draft to the coordinator.

The [many-team guide](docs/agent-coordination.md#plan-work-across-many-teams) covers separate task files, dependent work, optional private claims and public PR notices. A line such as `Open-Orbit-Task M50-01` in a PR helps the planner find it. Leave personal paths, local claim data, private contact information, credentials and real player saves out of public evidence. The repository has no running scheduler.

Run `python3 tools/tasks.py ready` to find available assignments. From the main checkout, an example isolated branch is `git worktree add ../orbit-navigation -b work/navigation main`. Inspect the task with `python3 tools/tasks.py show M3-01`. Use `python3 tools/tasks.py status` for dependencies and evidence. These read commands are advisory. Review [the human decision record](docs/constraint-review.md) before introducing a constraint.

Use one focused change per review. Include tests and a reproduction command. Preserve the reference scenario and any agreed migration fixture. Resolve conflicts in the owning module, then re-run against the latest integration commit. The integrator verifies the combined branch, checks changed paths, and registers new standalone tests. Roll back by reverting the affected change as a unit after safeguarding player data.

## Reporting problems

Include the scenario, exact commit and engine version, OS, steps, expected result, observed result and first differing tick. Remove personal data and saves containing private names before sharing. Send security or private-data issues to maintainers privately. Keep discussion respectful and focused on reproducible behavior.
