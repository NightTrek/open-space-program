# Suggest independent starts

**Pending human review.** This optional offline report helps contributors choose tasks under the existing [coordination model](../agent-coordination.md). It creates no claims, assignments, permissions, deadlines or merge conditions. It runs with Python 3.9 or newer and its standard library.

## Read a plan

```sh
python3 tools/parallel.py
python3 tools/parallel.py --milestone M5
python3 tools/parallel.py --task M5-04 M5-05 M5-08
python3 tools/parallel.py --board "$BOARD" --pulls open.ndjson --summary
```

The JSON report lists task IDs in lexical order. Choose either a milestone or a list of IDs to narrow both batches. Dependencies, held paths and incoming changes still apply across the whole checkout.

- `ready` uses the same recorded prerequisites and local board as `tools/tasks.py ready`. The planner uses the original scopes of each claim, including claims on renamed or retired tasks. `claims` counts unknown IDs and flags recorded tasks and changed scopes. A missing board gives `board_present: false` and zero claims.
- `batch` lists every locally ready ID without an overlapping active PR notice or supplied file. The validated graph orders every pair of writers on equal or nested paths by dependency. Two unfinished writers on the same path therefore cannot both be ready. This comparison uses literal repository paths. It cannot infer undeclared files, filesystem aliases or a contributor's available hardware.
- `next_if_batch_recorded` lists the newly eligible IDs if the entire first batch acquired evidence and all other inputs stayed unchanged. For example, selecting M5-04, M5-05 and M5-08 leaves M5-08 waiting while M5-06 lacks evidence. Check again at handoff.
- `excluded` explains unfinished selections outside the first batch. It lists unmet direct prerequisites and shows overlapping claims or PR numbers for tasks evaluated for either batch. `recorded_gaps` traces direct gaps behind a recorded prerequisite. `missing_evidence` identifies incomplete completion records. The planner treats evidence commands as data.
- `--summary` reports counts. A task may have several reasons. Each reason counts that task once. The summary can stop at the first matching PR for each reason. The detailed output can grow with the number of matching task and PR pairs.

## Supply a snapshot

`--pulls FILE` reads the same compact JSON pages or JSON lines as `tools/pulls.py`. Use `--pulls -` for standard input. Omitted input sets `pulls.supplied` to false. Empty input describes zero notices. The reader accepts lowercase `"open"` or omitted state, including draft PRs. It uses the existing branch and task marker parser. An optional `files` list attached to a PR record can supply changed paths independently of its marker.

```json
{"number":17,"branch":"work/M5-04","files":[{"status":"renamed","filename":"client/new.gd","previous_filename":"client/old.gd"}]}
```

Use repository-relative strings or objects with `filename` or `path`. Include `previous_filename` on a rename so both endpoints count. Repeated open records for one PR combine their markers and changes. Top-level `paths`, comments and titles carry no scope authority. The tool does no fetching or live diff inspection. Partial or outdated snapshots can miss edits, and inaccurate submissions can overstate contention. Public observations only change suggestions.

`pulls.recorded_markers` groups potentially stale notices by completed task. Their supplied file changes still count. `unknown_markers`, `no_marker` and `no_file_list` identify PRs by number. An unmatched endpoint includes the PR number, its one-based open record number for that PR, one-based file index and field. Output omits file contents, raw paths, branches, PR bodies, unrecognized IDs and local handoff details.

## Reproduce the checks

```sh
python3 tools/test_parallel.py
python3 tools/test_parallel.py --measure 20000
```

The tests compare both batches against exhaustive ancestry and path comparisons on 120 randomized graphs with seed 4904. They also exercise a 2,048-task dependency chain and the command against disposable SQLite and JSON inputs.

The optional measurement creates five sequential assignments for each independent module. Linux with Python 3.12.14 validated 100,000 assignments in 3.70 CPU seconds (3.86 elapsed). With 4,000 held claims and 12,000 open notices the in-memory planner took 3.76 CPU seconds (3.78 elapsed). It found the expected 16,000 locally ready IDs, 8,000 suggested starts and 8,000 conditional successors. In a separate summary, 20,000 changes to a parent directory covered all 20,000 ready tasks. The 400 million possible matches took 2.70 CPU seconds (2.70 elapsed) to summarize. These figures measure planning on synthetic inputs. They exclude checkout I/O, concurrent writes, build capacity, GitHub service time and human review.
