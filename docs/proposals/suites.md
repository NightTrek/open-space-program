# Registering independent game journeys

**Proposal under human review.** Each domain can register its own tests in a JSON declaration beside other suites in that domain. A full run still executes every registered phase. Parallel workers and CI shards are optional. The existing game, performance budgets, watchdog default and merge policy are unchanged.

## Add a test

A contributor working on a lunar tug can add `tests/navigation/tug.gd` and `tests/suites/navigation/tug.json` in the same change. The script extends `SceneTree`, reads the phase from `OS.get_cmdline_user_args()[0]`, prints one `CASE` JSON record per assertion, prints `DONE N` with the exact total and exits with a nonzero status on failure. A declaration for two launches of Godot sharing a disposable profile could look like this.

```json
{
  "suite": "tug",
  "script": "navigation/tug.gd",
  "phases": [
    {"id": "tug_depart", "checks": 4},
    {"id": "tug_return", "checks": 5}
  ],
  "rendered": ["TUG.cabin.visible"],
  "screenshots": {"TUG.cabin.saved": "tug-cabin.png"}
}
```

The example names describe the proposed test. For a runnable example see [dispatch](../../tests/suites/commerce/dispatch.json) and its [game script](../../tests/dispatch.gd). A single process uses a one-element phases array. The script path starts at `tests/`. Suite names, script paths and phase IDs identify one owner each. A script can declare many dependent phases. Keep names stable when moving files so saved journey commands remain recognizable.

| Field | Meaning |
| --- | --- |
| `suite` | Name accepted by `--suite`. The report name `all` denotes a complete run. |
| `script` | Local relative path to an existing Godot test script. Forward slashes support nested domains. |
| `phases` | Ordered nonempty list of IDs and positive minimum check counts. The script may produce more checks in a rendered run. |
| `rendered` | Optional case IDs that the owning journey must pass with a display, including pixel comparisons and visibility checks. |
| `screenshots` | Optional map from rendered case ID to PNG basename written by the test to `res://reports/`. |
| `previews` | Optional map for scripts that write PNGs within their disposable `user://` profile when passed `--preview`. |
| `order` | Optional historical report position. New suites can omit it. Discovery then follows sorted manifest paths and phase array order. |

Each image map already declares its rendered case IDs. Write each ID in one place. Every generated PNG has a distinct basename. The runner reports conflicting declarations with their file names. Duplicate JSON keys, malformed fields, remote or escaping paths, absent selected scripts and invalid image paths produce diagnostics. Manifests carry data only. The runner invokes Godot directly using an argument array. A game test is executable project code and requires normal source review.

## Verify from a checkout

```sh
python3 tools/check.py --list-suites
python3 tools/check.py --list-suites --suite dispatch
python3 tools/check.py --suite dispatch
python3 tools/check.py --rendered --suite dispatch
python3 tools/test_check.py
python3 tools/verify.py
python3 tools/verify.py --rendered
```

Listing reads declarations and checks selected local scripts without starting Godot. Focused runs preserve `reports/checks.json`, `reports/rendered.json` and full-run PNGs. For example, the rendered cargo report is `reports/rendered-dispatch.json` with its images in `reports/rendered-dispatch.images/`. Use `--report out/cargo.json` for a separate result and `out/cargo.images/` for the corresponding image files. Run rendered checks on a display. The optional `--jobs` setting controls independent processes. The existing `--phase-timeout 0` disables the per-process watchdog for slow or shared hosts.

Every journey receives an isolated temporary home. Its phases share that profile in declaration order. Different journeys never share saves. Rendered runs create a new project view with an empty reports directory. The registry checks a case against evidence from the owning suite and collects each declared screenshot from the current run. A previous report cannot satisfy a missing capture.

## Distribute work across CI machines

For example, two workers can run the following commands at the same project revision. Each worker archives its own `reports/shards/` contents with relative paths intact. Download both artifacts into the same local `reports/shards/` directory before the final command.

```sh
python3 tools/verify.py --shard 1/2
python3 tools/verify.py --shard 2/2
python3 tools/check.py --combine reports/shards/checks-*-of-2.json
```

For rendered verification, add `--rendered` to both workers and combine `reports/shards/rendered-*-of-2.json` together with their sibling `.images/` directories. The command takes the JSON paths as arguments. The runner discovers their image directories itself. Pass `--rendered` to the combine command to require rendered inputs explicitly.

Allocation sorts whole journeys by descending declared check count and then by suite name. Each goes to the least-loaded worker, resolving ties by one-based index. Counts approximate work. Check `--list-suites --shard 1/2` to see the assignment before allocating resources. The berth workload runs after the other phases on the worker assigned the benchmark and remains last in an unsharded run.

Combination is offline. It verifies shard identities and coverage, engine and render mode, the canonical declaration digest, each phase count and case result, workload samples and rendered evidence. It opens only registered screenshot names in the sibling directory and checks PNG framing, dimensions, chunk checksums and SHA-256 values. A complete valid set restores canonical report order. Missing, duplicate, stale or inconsistent inputs leave a previous full report untouched. The declaration digest covers relative manifest paths and normalized JSON. CI still needs to associate artifacts with the same source commit and run. The digest cannot authenticate a test producer.

Public JSON omits raw process logs, local profile paths, CPU model, physical RAM and adapter names. It retains benchmark timings, renderer details, adapter presence, case diagnostics and screenshot fingerprints. Inspect local terminal output for process diagnostics. Review scenario data and images before publication.

## Migration and review

The initial conversion preserves the existing 56 scripts, 101 phases, minimum 5,728 headless assertions, historical report order and all 310 required rendered IDs. Of these IDs, 140 correspond to direct PNGs, 28 to existing preview captures and 142 to rendered checks without separate image files. The two structure fitting checks inspect pixels in the existing pair and preview captures. These figures describe this migration and do not limit future content.

Reviewers can run the ordinary full command without sharding. Confirm that each new declaration names the intended game behavior, uses meaningful assertions, checks the complete save chain and supplies evidence for the relevant mode. Whether CI distributes work, how many workers it uses and which artifacts it publishes remain decisions for the project maintainers.
