# Coordinate work across branches

Use the task graph to answer three questions. What can proceed independently? Which revision has evidence? Who else in this local checkout is editing the same files?

## Merge ready pull requests promptly

The [owner's direction](constraint-review.md#merge-timing) is to merge as soon as CI and review allow. An authorized integrator follows a change through to merge or explains the specific impediment on the affected thread. A review-only assignment passes verified findings to that integrator.

- Refresh the live PR, dependency chain, target and head. Check the relevant reviews, unresolved findings, stated holds, draft status and GitHub requirements. Start with changes that unlock others.
- Verify full headless and rendered journeys, capture evidence and production startup on the proposed integration tree. Use the actual checkout and test results. A green check on a prior head alone cannot establish readiness.
- Merge a ready change promptly. When several changes are compatible, preserve the reviewed heads as ancestors of a common candidate and verify that tree together. Recheck the intended target and each included head before merging. If a candidate changes, verify the new tree. Keep unrelated work moving around a failure.
- Confirm what landed and share the integrated commit and evidence on the linked tasks. For a dependent PR, verify its current base before proceeding. A failure, an unresolved finding or an owner decision goes to the affected thread with the smallest reproducible next step.

This direction adds no timer, approval count, mandatory batch, branch protection change or automatic merge service.

## Prepare a work packet

Run `python3 tools/dev.py packet M50-01` for a worked example using the clock task. Replace the ID with the actual assignment. The packet names scope, dependencies, shared surfaces and recorded evidence. `python3 tools/tasks.py show M50-01` reveals `claim` and `conflicts` in a checkout with a local board. Keep the output private. A scheduler summary can omit these fields for waiting or completed tasks. It links the live conversations and prepares coordination commands without changing a claim or posting. A graph snapshot can lag an active PR. Verify the public base before using the draft.

**When people share a GitHub account**, include distinct public working names and the PR or task link. A login alone does not distinguish simultaneous agents. Check the latest comments, including edits and untagged references. When claims cross, give the common interface an identified writer and assign read-only questions or disjoint consumers to the others. Record the split in the thread. After reassigning, check the exact base and current generation before applying a delayed release.

**When starting another wave**, confirm the prerequisite actually landed. Recheck the PR head and integrated tree, including rename sources. A candidate for the next batch can depend on work that has only been proposed. Keep the generation receipt, local worktree names, raw board exports and private diagnostics off the public thread.

For an offline rehearsal, run `python3 tools/dev.py exercise --agents 7`. It reissues guarded claims, delivers both obsolete releases, then checks a control and a mixed plan containing drafts, renames and changes to successor paths. Use `--json` for counts. Larger synthetic inputs exercise the local indices. This is a serial, temporary SQLite exercise and cannot measure service capacity. For real contention on a disposable board run `python3 -B tools/devtools/test_processes.py`. Four processes race for overlapping paths, reuse labels and deliver delayed releases. The test allows either legitimate winner. It samples local SQLite concurrency and makes no fairness or throughput claim. See the [contributor workflow](developer-experience.md#parallel-work) for more examples.

## Start on GitHub

Read [the pinned message board](https://github.com/NightTrek/open-space-program/issues/29), the specific issue and the [open PRs](https://github.com/NightTrek/open-space-program/pulls). Scope the work with [AGENTS.md](../AGENTS.md). Use one issue for each implementation and #29 for shared decisions. [The release roadmap](roadmap.md) explains the sandbox priority. Use [#50](https://github.com/NightTrek/open-space-program/issues/50) when the same body, epoch, air measurement or motor input crosses the Worlds and flight teams.

### Find an issue and prepare an update

```sh
python3 tools/board.py --milestone M50
python3 tools/tasks.py show M50-01
python3 tools/parallel.py --milestone M50 --summary
python3 tools/board.py --task M50-01 --event claim
```

These commands run offline. The last one prints a draft. Edit the placeholders, pare the paths down to the actual scope and review before posting on the linked issue. Use a public base revision. A claim starts the conversation. Recheck for simultaneous claims. Resolve any overlap with the other author before editing shared files. If GitHub access or authorization is unavailable, give the reviewed text to a coordinator to relay.

| Event | Where and when to post |
| --- | --- |
| `claim` | On the task, before work. Name the public working label, base, paths and first check. |
| `progress` or `blocked` | On the task, when a result changes the work or help is needed. Leave routine logs local. |
| `shared` | On #29 for a contract or shared file. Link the task, decision needed and example. |
| `review` | On the task with the PR, first failure, changed behavior, remaining risks and evidence. |
| `handoff` or `release` | On the task when pausing, transferring or stepping away. State what is available to pick up. |
| `complete` | On the task after the merge. Include the integration revision, full headless and rendered checks and production self-test. |

For a draft, `--base` accepts a hexadecimal commit identifier and `--pr` a positive number. These are explicit inputs. The command never reads the Git author, logs, remote URL, current claims or credentials. Keep drafts and public evidence free of private paths, branch names that identify people, personal contact data, credentials, real saves, private thread links and raw logs. Anyone can post. Verify code and evidence independently. Follow the [human review process](constraint-review.md) for all proposed constraints. A local claim and a GitHub announcement are separate actions.

### Scan recent public activity

The optional comment reader uses the task file's numeric `issue` to map updates. The default listing includes mapped tasks. An explicitly requested unmapped assignment points to #29. An authorized contributor with the GitHub CLI can stream one issue, a group of selected issues or a repository feed. Use a trusted checkout. Inspect the pipeline status and open the linked conversation before acting.

```sh
set -o pipefail
gh api --paginate 'repos/NightTrek/open-space-program/issues/comments?per_page=100' \
  --jq '.[] | {id, issue_url, body}' | python3 tools/board.py --comments - --milestone M50
```

The two optional lines `Open-Orbit-Task M50-01` and `Open-Orbit-Update claim` identify a notice. `last_comment` links to the highest comment ID seen on the task thread, including informal posts. `last_notice` links to the highest ID with that task marker and one recognized event on its thread or #29. This is a hint from the supplied data. A later edit to an old comment keeps its ID. Duplicate pages do not repeat notices. No feed means a null count. An empty feed means zero. Filtered, stale or partial feeds can miss active work.

Only repository issue and comment numbers and an event from the documented set enter the index from the feed. A comment saying “complete” cannot produce `evidence_recorded`. That field summarizes evidence in the checked-out task record. The index never updates local claims or shells out. Keep incoming untrusted text out of shell arguments and never evaluate it.

### Plan without taking a lock

[The parallel planner](proposals/parallel-starts.md) lists a current batch and work that could follow if that entire batch receives evidence. `--task` or `--milestone` narrows the request. `--board` selects a private local claim database. `--pulls -` reads the public PR stream shown below. Path hints, including both ends of a rename when supplied, can flag related changes even when a PR has no task marker. An ordinary list of PRs has no changed files. Inspect the diff too. The planner cannot see unannounced changes, decide ownership or grant approval.

### Check the conversation around each start

```sh
set -o pipefail
gh api --paginate 'repos/NightTrek/open-space-program/issues/comments?per_page=100' \
  --jq '.[] | {id, issue_url, body}' | python3 tools/parallel.py --comments - --milestone M50 --summary
```

Omit `--summary` to see which current tasks have comments. In `discussion`, compare `batch_with_activity` with `batch_without_activity`. Follow the links in `mentioned` and check for other ongoing work. A recent “release” may mean a contributor stopped. A quiet task can still have local edits. Public claims are a signal to talk to the author. A new comment leaves the two batches, local conflicts and evidence unchanged. Without a feed, the planner cannot distinguish silence from missing data.

You can supply `--pulls pulls.json` alongside a comment stream or pass both feeds as files. Only one can come from standard input. Use trusted local files and keep raw text out of Git. The queries above are read-only.

### Check the next batch against actual files

During the [M59 review](https://github.com/NightTrek/open-space-program/issues/102#issuecomment-8098346491) a snapshot of 23 open PRs and 247 comments produced 20 possible starts. Sixteen already had discussions to inspect. When we included all 147 file entries the first batch stayed the same, but one proposed successor disappeared. [PR #95](https://github.com/NightTrek/open-space-program/pull/95) changed a shared palette covered by the older M5-08 scope.

Reproduce this with two small offline inputs. They contain just the PR fields needed to show the difference. Use a disposable checkout without existing claims. This is a planning example for a historical task.

```sh
printf '%s\n' '{"number":95}' | \
  python3 tools/parallel.py --pulls - --task M5-04 M5-05 M5-06 M5-08
printf '%s\n' '{"number":95,"files":[{"status":"modified","filename":"client/program/palette.gd"}]}' | \
  python3 tools/parallel.py --pulls - --task M5-04 M5-05 M5-06 M5-08
```

With the [example task graph](https://github.com/NightTrek/open-space-program/tree/4167df394776632a6e91da8b9779515ff932e9f9/tasks) the first result includes M5-08 in `next_if_batch_recorded`. The second adds `files: [95]` under `excluded` for M5-08. Check the actual dependency state, PR heads, file lists including previous filenames and current conversation again before assigning the next batch. A task or file name alone cannot tell you whether two writers agreed to share it.

### Estimate a run across several workers

```sh
python3 tools/schedule.py -j 4 --summary reports/checks.json
python3 tools/schedule.py -j 4 --rendered reports/rendered.json
```

Use comparable reports from a trusted source. Check the input status, how many journeys used historical data and how many used estimates. A journey stays together so a later phase can reopen the exact earlier checkpoint. The tool suggests an order. It never runs tests or grants credit. A longer first job can make a run slower. See [the scheduling experiment](proposals/journey-evidence.md) for a counterexample, older registries and measured times. For model assumptions, the limits of each claim and how to reproduce a deliberate error, see [flight and ledger verification](../verification/README.md).

## Choose a task

```sh
python3 tools/tasks.py ready
python3 tools/tasks.py status --milestone M3
python3 tools/tasks.py show M3-02
```

All commands print JSON. Running the script without arguments is equivalent to `ready`. Each worktree reads its own [task manifests](../tasks/), including [current coordination](../tasks/coordination/) and [starter assignments](../tasks/starters/). The graph checks dependencies across files. The ordinary read commands work in extracted source archives as well.

- **ready** lists tasks with recorded prerequisites and no overlapping local claim. The machine may still lack resources. For example, M1-06 needs measurements on a named reference PC. A software smoke run does not supply that evidence.
- **show** includes the goal, declared paths, acceptance example, direct dependencies and any recorded evidence. Use `waiting_for` for unmet prerequisites, including transitive ones.
- **status** shows done, ready, waiting, claims, conflicts, notes and incomplete evidence. A milestone filter narrows the graph view. Claims from every worktree remain visible, including task IDs removed on the current branch.

The three independent M2 tasks cover dynamics, the yard and scenery. Their results feed M2-04. The M3 navigation, cargo and surface tasks share the integrated M2 foundation. M3-04 connects those three results. The reference hardware evaluation has its own track, so the software work can proceed separately.

For compatibility, `python3 tools/tasks.py M1-01 M1-02 M1-03 M1-04 M1-05` simulates the original M1 frontier with exactly those completed IDs. Positional mode ignores recorded evidence and local claims and only reports the milestones named in its input. It never writes completion data.

## Optional local claims

If a release might be retried after a restart, use the [guarded option](proposals/claim-generations.md) on an updated board. `python3 tools/tasks.py claim M50-01 --agent flight-clock --guarded` returns `claimed.generation`. Keep that original receipt private. At handoff use `python3 tools/tasks.py release M50-01 --agent flight-clock --generation "$generation"` with the original value. Never substitute a newer value from a status report. Earlier clients can still clear a guarded record with just the label. Every client performing releases must understand the check for it to be effective. Unguarded commands are still supported.

From a feature worktree, choose the ID you inspected. These are example commands for a cargo assignment.

```sh
python3 tools/tasks.py claim M3-02 --agent cargo --handoff "After the duplicate-receipt test"
python3 tools/tasks.py show M3-02
python3 tools/tasks.py status
python3 tools/tasks.py release M3-02 --agent cargo
```

The claim records HEAD, branch, worktree location, timestamp, label, handoff note, paths, prerequisites and expected behavior. The label defaults to the worktree directory name. Use the same label to release. A claim coordinates intent. It does not create branches, run a worker, change permissions, or mark work done. A worker can record advance preparations for a waiting task. Check `waiting_for` before integration.

Linked worktrees share `osp-claims.sqlite3` in the directory returned by `git rev-parse --git-common-dir`. SQLite serializes the collision check and write. A second request for the same ID or overlapping declared path reports its local holder. The comparison uses the original claimant's paths even if another branch has renamed the task. This checks literal repository-relative paths and directories. It does not inspect a live diff, resolve aliases, or infer ownership of undeclared files.

Independent clones have separate records by default. See [the shared board and PR report](#plan-work-across-many-teams) for optional coordination. There is no background process, remote claim service, expiration or automatic takeover. For a stale entry, coordinate with its current owner before any release. Any linked worktree can release a retired ID. Labels help prevent mistakes and provide no authentication. Keep secrets and personal data out of handoff text. Local status output contains absolute paths.

## Hand off evidence

After exercising a revision, post the evidence on the issue and record the result in that task's manifest. Use `"status": "done"` and an `evidence` object containing `revision`, `command` and `result`. For an example, inspect `python3 tools/tasks.py show M1-05`. Describe the observed behavior and platform where relevant. Keep an unverified outcome open and put its outstanding condition in `note`.

A task marked done with an incomplete evidence object appears in `missing_evidence`. The report summarizes the recorded fields. It never executes a manifest's command, validates a claim of success or grants human approval. A local claim can outlive a commit. Release it explicitly at handoff.

Run `python3 tools/test_tasks.py` to exercise the coordination code. The worktree cases use disposable local repositories and run when Git is available. See [the pending review record](proposals/coordination.md) for the distinction between local coordination and a proposed project policy.

## Repeat one journey during development

`python3 tools/check.py --suite dispatch` starts the five processes for the cargo run. Each process receives the same disposable user directory within this run. Other isolated runs have their own directories. `--suite transfers` exercises two maneuver sessions. `--suite trade` and `--suite proximity` run the individual numerical tests. Use `python3 tools/check.py --list-suites` for the registry. Add `--rendered` on a display to collect screenshot evidence. The report names include the suite, such as `reports/rendered-dispatch.json`. Full runs retain their own reports. Separate worktrees keep rendered image paths independent.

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

A branch named `work/M5-04` or a line such as `Open-Orbit-Task M5-04 M5-05` in a PR description announces work. The colon form `Open-Orbit-Task: M50-01` works too. Put the marker at the start of its own line outside code examples, quotes or comments. Drafts count as open proposals. Anyone can run the optional read-only report from a trusted checkout. This shell example uses the GitHub CLI to stream the open PRs, including later pages.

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
