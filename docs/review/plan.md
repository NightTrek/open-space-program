# Plan a review from a trusted checkout

Use the optional planner to find a first test, the owners of a changed contract and gaps to investigate. A successful command means the plan was built. It runs no tests and grants no approval.

```sh
python3 tools/dev.py review
python3 tools/dev.py review --base origin/main --head HEAD
python3 tools/dev.py review --base origin/main --head HEAD --exact --json
python3 tools/dev.py review --task M50-01 --path tests/rigid/clock_partitions.gd
python3 tools/dev.py review --path core/rigid/propulsion.gd --path tools/work/claims.py
```

- Review the original committed objects even when a local `git replace` overlay exists. This keeps revision comparisons consistent with `full`. With no revisions, compare HEAD to the index and the index to the working tree. Include untracked files that Git does not ignore. An unstaged reversal leaves the staged change visible. Use `--base` alone to start the index comparison at another commit. Git hooks can set `GIT_INDEX_FILE`. A gap calls out that alternate index without printing its path. Compare from a clean shell when it was inherited by mistake.
- With both revisions, compare their merge base to the head, as in a pull request. Use `--exact` for the two named trees. Both commits must be available locally. Run the planner on trusted tooling and point `--head` at the candidate. The planner reads Git data without checking out the candidate.
- In a source archive, use `--path` with repository-relative names, including proposed or deleted files. Repeat it or supply multiple names. This mode needs no Git and has no earlier test declarations to compare. Revision and working tree comparisons require the checkout’s own `.git` entry, even inside another repository.
- `--task` highlights paths outside an assignment. A Godot script sidecar such as `clock_partitions.gd.uid` keeps its own name in the diff and also contributes the script’s task and check suggestions. A path can appear in several historical tasks. Check [the conversation and current claims](../agent-coordination.md) before treating an overlap as active.

## Review a sandbox change

[The design title change](https://github.com/NightTrek/open-space-program/commit/21dadc0076a61c66c48a5a39ccc99125b30b15b7) made long and multiline names readable across several screens. With both commits available, try this comparison.

```sh
python3 tools/dev.py review --base e322157 --head 21dadc0 --task M52-01
```

Using the map at `31fbe8d`, the 11 changed paths reach interface, range and sandbox. The task record itself falls outside its declared paths. Review that edit alongside [UI-01](../08-engine.md#ui-01--operating-under-pressure). Read the [title test](../../tests/sandbox/centre/titles.gd) and check that display formatting preserves the original name through save and restore. Inspect the flight controls for clipped text. On a reviewed build, start with the following commands. The last one needs a display.

```sh
python3 tools/check.py --suite centre_titles
python3 tools/check.py --suite flyline_ui
python3 tools/check.py --rendered --suite flyline_ui
```

## Trace a shared colour change to docking

[PR #95](https://github.com/NightTrek/open-space-program/pull/95) at `88c53cc` exposed a failure in `BERTH_UI.band.ports.1`. The [docking collar chooser](../../client/berthing/ports.gd) uses the common palette. The [rendered test](../../tests/berthing_ui.gd) samples light, dark and distinct colours in the right side of the frame. The headless run skips that sample.

```sh
python3 tools/dev.py review --path client/program/palette.gd
python3 tools/check.py --rendered --suite berthing_ui
```

Inspect `berth_ports.png` in the focused report’s image folder. For overlapping attempts, give each run a distinct `--report` path. Match the PNG’s SHA-256 to its screenshot entry in that report. A previous capture can remain in a reused folder after an interrupted attempt. The planner keeps this observed regression alongside static references and checks that the [suite still declares the case](../../tests/suites/engineering/berthing_ui.json). If the case disappears, look for replacement coverage.

## Check both map centres after a chart change

[PR #298](https://github.com/NightTrek/open-space-program/pull/298) shifted the Ground track map to reserve space for the scale. The [rendered comparison](../../tests/maneuvers/burn_surface.gd) still sampled the Inertial globe around the Ground track centre. Both the orbit and plane comparisons failed. [PR #300](https://github.com/NightTrek/open-space-program/pull/300) fixed the sampling without changing the images or the threshold.

```sh
python3 tools/dev.py review --path client/projection/chart.gd
python3 tools/check.py --rendered --suite burn_surface
```

The planner suggests this inherited check alongside `projection_ui`. If `PROJUI.burn_surface.globe.orbit` fails, compare the Inertial globe in `burn_surface_map.png` with `burn_surface_orbit.png` and `burn_surface_plane.png` at the same body-fixed coordinates. Use the Ground track centre for the separate comparison against `burn_surface_track.png`.

## Read the evidence gaps

`--json` gives the resolved revisions, individual changes and distinct paths. Both sides of a detected move contribute to impact. The trusted [context map](../12-domains.md) supplies owners, downstream consumers and related suites. `focus` identifies the script and selection reason. Changed test declarations and scripts come first, followed by matching names, static references and a local example where needed. Dynamic loads and behavior inside a test still need inspection.

Check phase order and capture filenames even when totals stay unchanged. Compare deleted phases, lower declared counts and removed captures with their replacements. An added suite on another branch needs review before its commands can be trusted. The planner uses the local [journey registry](../proposals/suites.md) for suggestions.

Changes to the contributor commands suggest `python3 -B tools/test_dev.py` and `python3 tools/dev.py quick`. For edits to onboarding guides, agent prompts or the pull request template, start with `python3 -B tools/devtools/test_guide.py`. Read the resulting instructions as a new contributor would. A valid link can still point to the wrong example.

## Find a small Python regression first

Try a change that touches the live test viewer and the propellant observation checker.

```sh
python3 tools/dev.py review --path tools/live_check.py verification/propellant/check.py
```

The two focused suggestions are independent. In a reviewed checkout, try each one.

```sh
python3 -B tools/test_live_check.py
python3 -B verification/propellant/test_check.py
```

The [viewer test](../../tools/test_live_check.py) checks that a disconnected reader cannot change a failed run into a different result. The [observation test](../../verification/propellant/test_check.py) replaces a part ID with a Boolean whose value compares equal to the integer. Both run without Godot. For a mixed change, the planner lists individual offline tests before focused game journeys and puts the broader Python sweep last when relevant. A full model run still needs the actual game observations. Follow the [live example](../early-feedback.md) for a focused game rerun and the [verification guide](../10-verification.md) for integration.

These suggestions use script names in the trusted planner. A path in the proposed change can select an existing check. It cannot register a new command. Keep directory names when comparing similarly named scripts such as `tools/test_check.py`, `verification/coast/test_check.py` and `verification/propellant/test_check.py`.

To look for gaps, compare `python3 tools/dev.py quick --list` with `python3 tools/dev.py review --path tools/devtools/packet.py` or another path you know. The quick list discovers scripts in its own checkout. Inspect new, renamed and removed tests separately. Only run `quick` after reviewing the checkout. The planner can suggest a trusted test that the proposed change has removed.

## Review the offline picture viewer

Try `python3 -B tools/dev.py review --path tools/flight_frames.py`. The plan suggests two offline checks.

```sh
python3 -B tools/test_review_evidence.py
python3 -B tools/test_flight_frames.py
```

The first checks the archive reader. The second uses small synthetic archives to check the [picture viewer](flight-frames.md), including the links back to the index. It also runs through the assembly shelf declaration, so a change to that fixture can affect both the game journey and this offline test. The planner only lists commands. Run them in a reviewed checkout.

The same approach works for other offline tools. Use the full path to distinguish scripts with the same name.

| Changed file | Matching offline test |
| --- | --- |
| `tools/board_reconcile.py` | `tools/test_board_reconcile.py` |
| `tools/package_inventory.py` | `tools/test_package_inventory.py` |
| `tools/registry_diff.py` | `tools/test_registry_diff.py` |
| `tools/benchmarks/fleet/run.py` | `tools/benchmarks/fleet/test_run.py` |
| `verification/run.py` | `verification/test_run.py` |
| `verification/thermal_balance/balance.py` | `verification/thermal_balance/test_balance.py` |

The thermal balance unit test exercises the independent heat model. For the game observation and the deliberate fault control, the planner also suggests `python3 tools/dev.py proof --only thermal_balance`. See the [heat comparison](../../verification/thermal_balance/README.md) for the measured cases.

## Reproduce a model failure

The [Runway](../../core/flightline/runway.gd) handles both staging and docking. After the focused flightline test, check that releasing a locked pair changes both control owners from `locked` to `berthing` and keeps both reservations. The [docking replay](../../verification/berthing/README.md) also checks an intentionally one-sided release.

```sh
python3 tools/dev.py review --path core/flightline/runway.gd
python3 -B verification/berthing/test_model.py
python3 tools/dev.py proof --only berthing
```

For [undo and redo](../../verification/editor_history/README.md), use `python3 tools/dev.py proof --only editor_history`. Both game replays require Godot. For [review evidence](../../verification/review/README.md), use `python3 tools/dev.py proof --only review`. Each replay checks the expected failure of its control. A different failure needs investigation. The broader optional `python3 tools/dev.py proof --all --prove` requires Godot and local Z3. Add `--list` to preview its commands.

## Verify the integrated revision

The [Linux workflow](../../.github/workflows/check.yml) uses software rendering and a fresh home for the production self-test. With Godot 4.7.2 on PATH, the plan gives these commands.

```sh
python3 tools/verify.py --phase-timeout 0
xvfb-run -a env LIBGL_ALWAYS_SOFTWARE=1 python3 tools/verify.py --rendered --phase-timeout 0
python3 tools/dev.py self-test
```

The last command runs `godot --headless -- --self-test` in a temporary profile. It checks for a successful exit, one `SELF-TEST PASS` line and no engine errors. Use `--log FILE` to keep an unshared log at a new path. Setting only `HOME` can still send startup logs and caches to inherited XDG paths. On a clean trusted commit, `python3 tools/dev.py full --plan` previews the optional isolated run. See [full verification](../10-verification.md) for the evidence to preserve.

The report omits raw Git errors, branch labels and private claim data. Relative file names can still be sensitive. Inspect the output before sharing it and never evaluate it as a shell script. Run `python3 -B tools/test_review.py` for the offline examples.
