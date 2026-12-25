# Coordinate work across branches

Use the task graph to answer three questions. What can proceed independently? Which revision has evidence? Who else in this local checkout is editing the same files?

## Choose a task

```sh
python3 tools/tasks.py ready
python3 tools/tasks.py status --milestone M3
python3 tools/tasks.py show M3-02
```

All commands print JSON. Running the script without arguments is equivalent to `ready`. Each worktree reads its own [M1](../tasks/m1.json), [M2](../tasks/m2.json), [M3](../tasks/m3.json), [M4](../tasks/m4.json) and [M5](../tasks/m5.json) manifests. The graph checks dependencies across files. The ordinary read commands work in extracted source archives as well.

- **ready** lists tasks with recorded prerequisites and no overlapping local claim. The machine may still lack resources. For example, M1-06 needs measurements on a named reference PC. A software smoke run does not supply that evidence.
- **show** includes the goal, declared paths, acceptance example, direct dependencies and any recorded evidence. Use `waiting_for` for unmet prerequisites, including transitive ones.
- **status** shows done, ready, waiting, claims, conflicts, notes and incomplete evidence. A milestone filter narrows the graph view. Claims from every worktree remain visible, including task IDs removed on the current branch.

The three independent M2 tasks cover dynamics, the yard and scenery. Their results feed M2-04. The M3 navigation, cargo and surface tasks share the integrated M2 foundation. M3-04 connects those three results. The reference hardware evaluation has its own track, so the software work can proceed separately.

For compatibility, `python3 tools/tasks.py M1-01 M1-02 M1-03 M1-04 M1-05` simulates the original M1 frontier with exactly those completed IDs. Positional mode ignores recorded evidence and local claims and only reports the milestones named in its input. It never writes completion data.

## Optional local claims

From a feature worktree, choose the ID you inspected. These are example commands for a cargo assignment.

```sh
python3 tools/tasks.py claim M3-02 --agent cargo --handoff "After the duplicate-receipt test"
python3 tools/tasks.py show M3-02
python3 tools/tasks.py status
python3 tools/tasks.py release M3-02 --agent cargo
```

The claim records HEAD, branch, worktree location, timestamp, label, handoff note, paths, prerequisites and expected behavior. The label defaults to the worktree directory name. Use the same label to release. A claim coordinates intent. It does not create branches, run a worker, change permissions, or mark work done. A worker can record advance preparations for a waiting task. Check `waiting_for` before integration.

Linked worktrees share `osp-claims.sqlite3` in the directory returned by `git rev-parse --git-common-dir`. SQLite serializes the collision check and write. A second request for the same ID or overlapping declared path reports its local holder. The comparison uses the original claimant's paths even if another branch has renamed the task. This checks literal repository-relative paths and directories. It does not inspect a live diff, resolve aliases, or infer ownership of undeclared files.

Independent clones have separate records by default. See [the shared board and PR report](#plan-work-across-many-teams) for optional coordination. There is no background process, remote claim service, expiration or automatic takeover. For a stale entry, check with its owner before releasing it using the recorded label. Any linked worktree can release a retired ID. Labels help prevent mistakes and provide no authentication. Keep secrets and personal data out of handoff text. Local status output contains absolute paths.

## Hand off evidence

After exercising a revision, record the result in that task's manifest. Use `"status": "done"` and an `evidence` object containing `revision`, `command` and `result`. For an example, inspect `python3 tools/tasks.py show M1-05`. Describe the observed behavior and platform where relevant. Keep an unverified outcome open and put its outstanding condition in `note`.

A task marked done with an incomplete evidence object appears in `missing_evidence`. The report summarizes the recorded fields. It never executes a manifest's command, validates a claim of success or grants human approval. A local claim can outlive a commit. Release it explicitly at handoff.

Run `python3 tools/test_tasks.py` to exercise the coordination code. The worktree cases use disposable local repositories and run when Git is available. See [the pending review record](proposals/coordination.md) for the distinction between local coordination and a proposed project policy.

## Repeat one journey during development

`python3 tools/check.py --suite dispatch` starts the five processes for the cargo run. Each process receives the same disposable user directory within this run. Other isolated runs have their own directories. `--suite transfers` exercises two maneuver sessions. `--suite trade` and `--suite proximity` run the individual numerical tests. Use `--help` for all suites. Add `--rendered` on a display to collect screenshot evidence. The report names include the suite, such as `reports/rendered-dispatch.json`. Full runs retain their own reports. Separate worktrees keep rendered image paths independent.

For a failure, share the commit, exact command, operating system, Godot build, phase, first failed case and expected and actual measurements. Report seeds where present. A full integration still runs `python3 tools/verify.py`, its rendered variant and the production self-test. A focused result never establishes a full pass.


## Run independent journeys concurrently

Use `python3 tools/verify.py --jobs 2` to run two independent scripts at once. The default is one. The script that owns a journey gets a fresh profile and runs all its phases in declaration order. The terminal prints results as work finishes. The JSON report keeps the order of the test inventory, records each phase's elapsed seconds and includes failure output. The berth timing pass runs after all journeys finish. Record the worker count when comparing timing results.

The existing 45-second per-process watchdog can be adjusted with `--phase-timeout SECONDS`. Pass 0 for no process deadline when debugging a slow scene. A timed-out process is still a failure. Independent journeys continue to collect diagnostic evidence. The number of jobs and the watchdog are test-run settings and have no effect on the game.

## Plan work across many teams

The planning tools run with Python 3.9 or newer and its standard library. The repository has no running scheduler. Keep game code, task declarations and test ownership local to the feature wherever possible.

- `python3 tools/tasks.py ready --path core/navigation` finds independent work touching this subtree or one of its parent scopes.
- `python3 tools/tasks.py status --goal NAV-04 --summary` gives counts without printing the transitive dependency history. The claim count remains global so people can spot a busy board.
- `python3 tools/tasks.py show M5-04` explains one assignment. The existing detailed status command still lists every waiting prerequisite and can have a large output.

A new assignment can live in its own file such as `tasks/navigation/trajectory.json` instead of a shared milestone list. Both forms use the same fields. Multiple dependencies can point across directories. A single record looks like this example.

```json
{
  "id": "NAV-EXAMPLE",
  "goal": "NAV-04",
  "needs": ["M3-04"],
  "paths": ["core/navigation/trajectory.gd", "tests/trajectory.gd"],
  "accept": "Show the predicted closest approach and compare it with a flown encounter."
}
```

Include the actual source and test paths for your own feature. Check the dependency graph against the current branch before applying examples. Recorded evidence belongs beside the task. This keeps independent reviews from editing the same checklist. The parser names both source files when an ID is duplicated.

### Linked worktrees and independent clones

The ordinary claim commands still use the common Git directory. On **one trusted host**, separate clones can instead name a common local SQLite file outside every checkout. Choose a directory writable only by the intended collaborators. Every command participating in that board uses the same path.

```sh
python3 tools/tasks.py ready --board "$BOARD"
python3 tools/tasks.py claim M5-04 --agent team-dawn --board "$BOARD"
python3 tools/tasks.py show M5-04 --board "$BOARD"
python3 tools/tasks.py release M5-04 --agent team-dawn --board "$BOARD"
```

Set `BOARD` to an absolute file path in that private directory. The explicit board omits the absolute worktree location. It still records a branch, revision, label, scopes and handoff, so keep it out of source control. Labels do not authenticate users. A SQLite write transaction checks exact paths, parent paths and children before reserving work. A private board is separate from the default local board. SQLite locking depends on filesystem support. Use local disk on one host. Use the public workflow below across remote machines.

### Public forks

A branch named `work/M5-04` or a line such as `Open-Orbit-Task M5-04 M5-05` in a PR description announces work. Drafts count as open proposals. Anyone can run the optional read-only report from a trusted checkout. This shell example uses the GitHub CLI to stream the open PRs, including later pages.

```sh
set -o pipefail
gh api --paginate 'repos/NightTrek/open-space-program/pulls?state=open&per_page=100' \
  --jq '.[] | {number, state, branch: .head.ref, body}' \
  | python3 tools/pulls.py --summary
```

Replace `--summary` with `--task M5-04` to see the PR numbers affecting the task or its declared paths. Remove the flag to list announced work, overlapping PRs, unknown announcements, open PRs without task IDs and ready work with no matching announcements. Re-run after the task graph or PRs change. Empty input describes zero announcements, so check the pipeline exit status. Two announcements can race. A maintainer can ask the authors to coordinate or split their changes before integration.

The Python tool reads JSON lines, arrays or pages from stdin. It takes paths and completion state from the trusted local manifests. It never fetches a fork, runs PR text or writes a claim. It returns local task names and PR numbers. It excludes external names, branch text and PR bodies. A PR announcement can be wrong or stale. Git review and full verification still decide whether the code works.

### Measure planning cost

Run `python3 tools/bench_work.py --tasks 50000 --participants 20000`. It validates independent scopes, then loads a graph in which later tasks reuse earlier scopes. It simulates PR notices and reservations, checks the expected owner for every task in memory and against a temporary SQLite board, and prints CPU and elapsed seconds separately.

The Linux development run on Python 3.12.14 found 20,000 available first tasks, 20,000 distinct simulated PRs and 30,000 dependent successors. It checked the persisted index in 2.91 CPU seconds with a 13,053,952-byte database. Writes used one batch transaction. The end-to-end race tests in `tools/test_tasks.py` use two independent processes. These measurements do not establish throughput for 20,000 simultaneous writers or reviewers. GitHub capacity, CI runner availability and human review latency need measurements on a real project.

The dependency planner keeps direct edges and processes them in topological order. It only computes all ancestors for a detailed report or an overlapping write. Independent scopes avoid an all-pairs scan. A graph with many overlapping, distantly ordered writers can still require substantial traversal. Use the load exercise with production-shaped data to evaluate changes.
