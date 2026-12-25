# Contributing to Open Orbit

By submitting original work, offer it under the repository's MITNC-1.0 terms. Document rights for any third-party source, font, dataset or art separately. Do not copy protected assets, missions, text, interface layouts or data from other games. See LICENSE before using a third-party service. Disclose generated material and the responsible reviewer.

## Work in parallel

Read AGENTS.md. A maintainer records one claim per task in a shared issue or coordination log before assignment. Include task ID, branch, base commit, acceptance test, paths and a handoff time. Reconfirm stale claims before reassigning. The repository has no running scheduler.

From the main checkout, create an isolated branch with `git worktree add ../orbit-M1-01 -b work/M1-01 main`. Run `python3 tools/tasks.py` to get the initial frontier. Supply only completed merged IDs as arguments to compute later frontiers, for example `python3 tools/tasks.py M1-01 M1-02 M1-03`. Output is advisory. No task is marked done by that command.

Use one focused change per review. Include tests and a reproduction command. Preserve the reference scenario and any agreed migration fixture. Resolve conflicts in the owning module, then re-run against the latest integration commit. The integrator verifies the combined branch, checks changed paths, and registers new standalone tests. Roll back by reverting the affected change as a unit after safeguarding player data.

## Reporting problems

Include the scenario, exact commit and engine version, OS, steps, expected result, observed result and first differing tick. Remove personal data and saves containing private names before sharing. Send security or private-data issues to maintainers privately. Keep discussion respectful and focused on reproducible behavior.
