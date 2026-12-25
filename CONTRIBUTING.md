# Contributing to Open Orbit

By submitting original work, offer it under the repository's MITNC-1.0 terms. Document rights for any third-party source, font, dataset or art separately. Do not copy protected assets, missions, text, interface layouts or data from other games. See LICENSE before using a third-party service. Disclose generated material and the responsible reviewer.

## Work in parallel

The [many-team guide](docs/agent-coordination.md#plan-work-across-many-teams) covers one file per task, dependency searches, sharing a local claim board across clones, and finding overlaps in public pull requests. A line such as `Open-Orbit-Task M5-04` in a PR body is optional. Leave personal paths, local claim data, private contact information, credentials and real player saves out of public evidence.

Read AGENTS.md. Coordinate independent assignments in a shared issue or coordination log. Linked worktrees can use [optional local claims](docs/agent-coordination.md). Include task ID, branch, base commit, acceptance test, paths and a handoff time. Reconfirm stale claims before reassigning. The repository has no running scheduler.

Run `python3 tools/tasks.py ready` to find available assignments. From the main checkout, an example isolated branch is `git worktree add ../orbit-navigation -b work/navigation main`. Inspect the task with `python3 tools/tasks.py show M3-01`. Use `python3 tools/tasks.py status` for dependencies and evidence. These read commands are advisory. Review [the human decision record](docs/constraint-review.md) before introducing a constraint.

Use one focused change per review. Include tests and a reproduction command. Preserve the reference scenario and any agreed migration fixture. Resolve conflicts in the owning module, then re-run against the latest integration commit. The integrator verifies the combined branch, checks changed paths, and registers new standalone tests. Roll back by reverting the affected change as a unit after safeguarding player data.

## Reporting problems

Include the scenario, exact commit and engine version, OS, steps, expected result, observed result and first differing tick. Remove personal data and saves containing private names before sharing. Send security or private-data issues to maintainers privately. Keep discussion respectful and focused on reproducible behavior.
