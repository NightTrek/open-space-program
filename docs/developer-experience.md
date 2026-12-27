# From an issue to a verified change

[Start contributing](../CONTRIBUTING.md) · [Task board](https://github.com/NightTrek/open-space-program/issues/29) · [Domain ownership](12-domains.md) · [Review example](review/plan.md) · [Model catalogue](../verification/README.md)

Use a trusted checkout. Python 3.10+ and its standard library are enough for the offline tools. The Git comparisons and committed run need a local Git checkout. Game runs need standard Godot 4.7.2 stable. Set `GODOT` to an absolute executable path when it is off PATH. Rendered checks need a display. Only the requested solver checks need a local Z3 executable or shared library.

These workflows are optional. [Existing contributor instructions](../AGENTS.md) and [hosted checks](../.github/workflows/check.yml) remain in effect. Proposed changes to requirements are [pending human review](proposals/review-practice.md). The [feedback and cost plan](proposals/review-practice.md#plan-for-feedback-time-quality-and-cost) includes the measured baseline and rollback options.

## Pick the shortest useful check

| Question | Command from the root | Meaning of success |
| --- | --- | --- |
| What can I run? | `python3 tools/dev.py` | Prints help without starting a game. |
| Did the tooling regress? | `python3 tools/dev.py quick` | Each listed Python command exited successfully. Run with `--list` to preview or `--json` for exit codes. |
| Who owns this task? | `python3 tools/dev.py packet M50-01` | A local work brief with overlaps, links and draft commands. Check live ownership separately. |
| What did I affect? | `python3 tools/dev.py review` | Plans checks from staged, unstaged and untracked paths. It runs none of them. |
| Can I reproduce the journey? | `python3 tools/dev.py focus sandbox_day` | One isolated multi-session test. Add `--rendered` for visual assertions and images. |
| Can I see a failed phase before the run ends? | `python3 -B tools/live_check.py --suite sandbox_day --phase-timeout 0` | [Separate the private log from the first observed failure](early-feedback.md#try-it). A quiet run still needs its exit code and report. This example uses the CI watchdog setting. |
| Can an observation fool a proof? | `python3 -B verification/propellant/test_check.py` | Replay [an observation regression](../verification/propellant/README.md#check-the-observations-without-godot) with Python alone. |
| Which experiment groups can I run? | `python3 tools/dev.py proof --list` | Lists groups and rerun commands. Use `proof --all --prove` for every registered local replay, control and Z3 model. |
| Did guarded handoffs survive retries? | `python3 tools/dev.py exercise --agents 7` | Compares a synthetic, serial handoff and scheduling trace to its known outcomes. |
| Does the production entry point work? | `python3 tools/dev.py self-test` | Runs the game headlessly in a disposable profile. Use `--log FILE` for a new private log. |
| What will the integrated check do? | `python3 tools/dev.py full --plan` | Prints the run stages without touching Git or starting Godot. |
| What ran in this attempt? | `python3 tools/dev.py evidence "reports/$ATTEMPT/reports"` | Set `ATTEMPT` from a local `full` run. Checks both reports, images and production log. [Match a receipt separately](#read-evidence). |

The quick path runs child checks without inherited Git environment variables or global and system Git configuration. This keeps disposable repositories separate from an index supplied by a Git hook. It discovers `test_*.py` recursively under `tools/` and `verification/` in separate interpreters. It also checks the task graph and runs the context audit. An audit warning is advisory. Python tests can skip platform-specific cases. Rerun a listed script directly to see per-test details and local diagnostics. A failed command does not hide later results. The legacy game verifier runs its own selected Python checks. Use both routes to cover the developer tools and the game.

For local setup on Linux, `python3 tools/doctor.py --json` inspects prerequisites. Before a long run, `python3 tools/journey_card.py sandbox_day` lists the planned phases and capture names. After a failure, use `python3 tools/first_failure.py reports/checks-sandbox_day.json` or the matching rendered file. It reads saved JSON in registry order. The evidence reader also inspects image files. Full runs use `checks.json` and `rendered.json` inside the run folder. A focused run uses `checks-SUITE.json` or `rendered-SUITE.json` unless you set `--report`.

For a run in progress, [the optional live viewer](early-feedback.md) can surface a failed phase before other journeys finish. Standard output carries at most one hint. Keep standard error private and drain it or redirect it to a new file. Parallel workers can finish out of order. An earlier phase in the saved report may therefore differ from the first hint. Inspect the suggested command and use a fresh report path so the original evidence survives. Let the original run finish.

To verify production alone, run `python3 tools/dev.py self-test` from a trusted checkout. It runs `godot --headless -- --self-test` in a fresh player profile and checks the process exit and log. It does not write a receipt or replace either test mode. A shell with only `HOME` overridden can still write Godot logs and caches to inherited XDG directories.

## Work a real example

**A common palette can break docking.** In [the original failing job](https://github.com/NightTrek/open-space-program/actions/runs/51959383412/job/160648918448), a shared style change reached a port chooser even though the contributor was working on menus. `BERTH_UI.band.ports.1` was the first red check.

```sh
python3 tools/dev.py review --path client/program/palette.gd
python3 tools/dev.py focus berthing_ui --list-suites
python3 tools/dev.py focus berthing_ui
python3 tools/dev.py focus berthing_ui --rendered
```

On a good revision the controls should pass. To investigate a reviewed failure, use an isolated checkout of that revision, repeat the same actions, and inspect `tests/berthing_ui.gd` at `capture`. Which of the sampled bright, dark or distinct-color counts changed? The assertion is Boolean. Inspect those counters in a local debug run or recompute them from the registered image using the same sample positions. Find the capture name with `python3 tools/journey_card.py berthing_ui`. For a failing rendered run, start with `python3 tools/first_failure.py reports/rendered-berthing_ui.json`. A separate `--report` path for each attempt keeps concurrent captures apart. Check the image digest against the current report before interpreting a PNG. Keep the display, resolution and renderer comparable. Test the suspected change and a neighboring visual state. Preserve the tolerance while investigating.

**An export can hide a changed requirement.** In [the registry review](https://github.com/NightTrek/open-space-program/pull/85#issuecomment-8096699661), a copy of the `sandbox_day` manifest changed only the orbit image filename. Detailed manifests revealed the change. The exported counts stayed equal. When a reviewer cannot see an input, report that gap. Do not infer identity from counts.

### Write the next regression

Start with the invariant and find the one domain that owns it. A useful test fails for a known reason on the old behavior and survives a harmless refactor. Use the smallest independent oracle that can expose the fault.

| Kind of risk | Check locally | Then verify across the seam |
| --- | --- | --- |
| New physics or numerical algorithm | Analytic solution or independent high precision reference. Record SI units, frame, tick, conditioning and error budget. | Partition equivalent elapsed time, compare force-free and powered cases, then save and restore. Name the earliest error and its scale. |
| Command, state machine or shared protocol | Seeded action traces, rejection without mutation, retry and inverse steps. | Compare the production adapter to an independent model. Keep the shortest counterexample. Exercise two participants acting on stale state. |
| New player control | Drive a normal entry point with keys or pointer. Cover success, cancellation and another route. | Render, check the selected identity and side effects, restart, and read the save back. Use the [journey field guide](../.agents/skills/orbit-verify/references/journeys.md). |
| Format or migration | Load a known older fixture, truncate it, introduce a duplicate field, then try an unsupported version. | Verify useful rejection, preservation of the last good save and a second load. Keep real player data out of fixtures. |
| Hot path or large catalogue | Measure the same seed, workload and environment before and after. Keep the sample distribution. | Rerun representative journeys with rendering. Distinguish software smoke measurements from physical hardware performance. |
| Agent or review tooling | Synthetic files and event streams, one control and one fault. | Exercise the CLI, exit code, output privacy, interrupted operation, duplicate delivery, retry and stale result. |

Keep domain state and rules in the owning context. Pass stable values across its documented API. Presentation and storage adapters translate at the edge. For a changed contract, test both a producer and its consumer, including rejection. Use `python3 tools/contexts.py impact core/rigid/propulsion.gd` to find example consumers. The [domain guide](12-domains.md) describes the boundaries. Add a [suite declaration](proposals/suites.md) to register a Godot journey. Keep phases that share a save together.

## Review a PR

Resolve the actual target and contributor commit IDs. In this example the trusted review tool is already available in the checkout. The comparison reads local Git objects. An authorized integrator obtains remote revisions separately. Set `TARGET_REF` and `CHANGE_REF` to verified local refs for the target branch and PR tip. The checked-out integration commit may differ from both.

```sh
BASE=$(git rev-parse --verify "${TARGET_REF:?Set the local target ref}^{commit}")
PR_HEAD=$(git rev-parse --verify "${CHANGE_REF:?Set the local PR ref}^{commit}")
python3 tools/dev.py review --base "$BASE" --head "$PR_HEAD"
python3 tools/dev.py review --base "$BASE" --head "$PR_HEAD" --exact --json
```

The first review compares the change since the common ancestor. The second compares the trees directly. Supply `--task` with the actual assignment to surface unrelated paths. The current trusted context and test registries drive recommendations. An unowned path, runtime lookup or newly declared suite can escape the static map. Read both sides of the diff. Reviewers should treat a proposed change to a review tool, agent instruction or test oracle as a change to the evidence itself.

For a finding include **impact, confidence, revision, file and symbol, trigger, expected and actual state, smallest reproducer and next check**. Say what challenged the finding. Drop duplicates and unsubstantiated style advice. Report clean areas and gaps honestly. A change to a shared contract, CI, licensing, save data or payment rules still needs the independent review described in [AGENTS.md](../AGENTS.md).

## Check a formal claim

```sh
python3 tools/dev.py proof --only claims
python3 tools/dev.py proof --only berthing --only editor_history
python3 tools/dev.py proof --all --prove
python3 -B verification/review/check.py --prove --json
python3 -B verification/review/check.py --mutant
```

The first four should succeed with their dependencies available. `proof --list` is a catalogue. Plain `proof` retains the original replay selection. `--all` adds docking, editor history and review receipts. `--prove` also requires the Z3 catalogue, including the review model. The final control should exit **1** and identify the earlier self-test incorrectly completing a retry. Exit 2, a missing solver or an arbitrary exception is a failed experiment. The [review model](../verification/review/README.md) contains the expected trace. The [main catalogue](../verification/README.md) explains the separate flight and claim models, including numerical limitations.

A credible claim names the property and domain, feasible starting state, model bounds, solver result, deliberately broken control, production observation and remaining assumptions. A safety claim such as “a stale result cannot complete a bundle” does not guarantee eventual completion. An unsatisfiable negation is useful when the premises are satisfiable. A finite state exploration covers its defined abstraction. The bridge to the application needs a separate test. Include model changes and any new assumptions in the review.

### Check a measurement before trusting the proof

In the [propellant replay](../verification/propellant/README.md#check-the-observations-without-godot), the test `test_numerically_equal_ids_are_still_wrong` changes the first integer ID in a copy of the observed part rows from `1` to `True` (JSON `true`). Python’s list comparison treats the two values as equal. An unchanged total mass cannot detect this substitution either. The [regression test](../verification/propellant/test_check.py) checks the identity at every phase, accepts a numeric mass and challenges the exact carry-over during separation. Use `python3 -B verification/propellant/test_check.py` for the recorded example. Use `python3 -B verification/propellant/check.py --json` with Godot to compare fresh observations against the independent reference.

For your own change, name a value the model assumes is genuine, supply one wrong value that would otherwise compare equal and show which check catches it. Record the model assumptions separately from what was observed.

## Read evidence

Run this route from a **trusted, clean, committed** integration checkout with a display. For the single-commit example, the tested commit is also the supplied head. For a PR integration, set `RUN_BASE="$BASE"` and `RUN_HEAD="$PR_HEAD"` from [the PR comparison](#review-a-pr) instead. Both should be ancestors of the checked-out combined commit.

```sh
RUN_BASE=$(git rev-parse --verify 'origin/main^{commit}')
RUN_HEAD=$(git rev-parse --verify 'HEAD^{commit}')
python3 tools/dev.py full --base "$RUN_BASE" --head "$RUN_HEAD"
```

The command creates a new local `reports/<attempt>/` directory, writes `intake.json` before testing, and snapshots the committed tree in a temporary directory. It checks exported files against the pinned Git blobs. Git archives of regular UTF-8 paths are supported. A checkout with substitutions, ignored export entries or links that cannot be reproduced by this route should use the existing verifier and describe the limitation. Each mode uses the existing harness and the production process gets a fresh profile. On Linux without a display, prefix the command with `xvfb-run -a env LIBGL_ALWAYS_SOFTWARE=1` if Xvfb is available. To use spare CPUs add `--jobs 2` or choose a value for the host.

After all commands succeed and the reports validate, the run writes `receipt.json` beside the reports directory. On failure inspect the local partial reports and rerun the specific command. Keep logs private. The receipt contains per-mode digests and run identity. Image hashes are covered by the rendered report. No files are uploaded by these tools.

To check a trusted run, record the base, head, tree and attempt separately at launch. Set `ATTEMPT` to that printed identifier. Derive `TREE` from the exact integration commit expected now. Fetch current public base and head independently before relying on the result.

```sh
TREE=$(git rev-parse 'HEAD^{tree}')
RUN="reports/$ATTEMPT"
python3 tools/dev.py evidence "$RUN/reports" --receipt "$RUN/receipt.json" \
  --base "$RUN_BASE" --head "$RUN_HEAD" --tree "$TREE" --attempt "$ATTEMPT" --json
```

- **content-only** means the flat ZIP or directory contains internally consistent evidence for this registry. Try `python3 tools/dev.py evidence flight-checks.zip` on a downloaded full artifact. Focused, sharded and custom-layout reports use their own tools. The archive is read without extraction.
- **matched** means the reported bytes agree with the supplied receipt and the independently expected intake. A receipt is unsigned. An untrusted producer can fabricate all of these fields. Obtain it from the trusted runner separately from any subject under review.
- **mismatch** or **invalid** calls for investigation. Keep the failed attempt. Re-run on the current integrated revision with a new attempt ID. Do not fill missing modes from an earlier job.

### Check a GitHub artifact

Get the run ID from the trusted Actions page. Use the GitHub CLI from an authorized account to inspect the run. Confirm the attempt and identify its unexpired `flight-checks` artifact. Download the **original ZIP** for that artifact. Repacking or extracting it changes what a checksum can establish.

```sh
REPO=NightTrek/open-space-program
gh api "repos/$REPO/actions/runs/${RUN_ID:?Set the run ID}" \
  --jq '[.head_sha, .event, .path, .status, .conclusion, .run_attempt]'
gh api "repos/$REPO/actions/runs/$RUN_ID/artifacts" \
  --jq '.artifacts[] | select(.name == "flight-checks") | [.id, .expired, .digest]'
DIGEST=$(gh api "repos/$REPO/actions/artifacts/${ARTIFACT_ID:?Set the verified artifact ID}" --jq .digest)
python3 tools/dev.py evidence flight-checks.zip --archive-digest "$DIGEST" --json
```

The reader runs offline. It checks the ZIP against the supplied `sha256:` value and validates the reports against the trusted test registry for this revision. A different registry can invalidate the comparison. The result remains **content-only** even if the ZIP matches. Never take the expected digest or run identity from inside the submitted bundle.

For hosted CI, verify the current PR head, base and actual merge tree, workflow and successful job exits, run ID and attempt, archive digest and artifact origin through the trusted service. The existing CI artifact does not carry a local receipt. A content check cannot authenticate it. A successful check alone cannot grant approval. Model results, manual observations and native-platform results remain separate evidence.

## Parallel work

Use [the board guide](agent-coordination.md) for claiming, drafts, shared contracts and retries. `python3 tools/dev.py exercise --agents 10000 --json` replays synthetic claim replacements, delayed releases, draft markers, renamed files and later task conflicts in isolated temporary storage. It uses serial SQLite batches in one process. It cannot predict network performance or simultaneous writer throughput. The count is an input you can change. There is no timing threshold. The separate `python3 -B tools/devtools/test_processes.py` check uses four spawned workers and a real disposable database. It is included in `quick`.

[Replay a real scheduling mistake](agent-coordination.md#check-the-next-batch-against-actual-files) to see how a changed file can block a future assignment even when the first batch stays identical.

The most useful parallelism comes from **independent questions**. For a suspicious restore, one reviewer can trace state, another can test the fixture, and a third can check the public contract while the assigned writer works in a separate checkout. The lead challenges each report, reproduces the strongest issue and records one decision. Refresh the integrated tree before reusing a result. Change the split when coordination costs more than the work it saves.

## Optional presets

Use the following as standalone briefs or invoke the named skill in a compatible Codex checkout. Review the files before trusting new project instructions.

| Request | Preset |
| --- | --- |
| “Prepare a work packet for M50-01 and show overlapping claims to check.” | [`$orbit-coordinate`](../.agents/skills/orbit-coordinate/SKILL.md) |
| “Review this PR read-only. Split the state and performance questions and consolidate verified findings.” | [`$orbit-review`](../.agents/skills/orbit-review/SKILL.md) |
| “Why does this fail only with a display? Find the earliest divergence.” | [`$orbit-investigate`](../.agents/skills/orbit-investigate/SKILL.md) |
| “Exercise a user action through a restart and show its durable effect.” | [`$orbit-verify`](../.agents/skills/orbit-verify/SKILL.md) |
| “Challenge the proof, show feasibility and find a missing counterexample.” | [`$orbit-proof`](../.agents/skills/orbit-proof/SKILL.md) |

Optional Codex roles are [reviewer](../.codex/agents/orbit_reviewer.toml), [investigator](../.codex/agents/orbit_investigator.toml) and [verifier](../.codex/agents/orbit_verifier.toml). They instruct workers to read and report. Permissions come from the parent session. Use actual read-only permissions when that isolation matters. No provider, model, credential, fixed team size, daemon or automatic posting is configured.

## Where these practices came from

These are original Open Orbit workflows informed by public engineering examples. The links pin individual repository files so a reviewer can check exactly what informed the design. These personal projects do not establish an employer's internal presets.

| Public source | Idea carried into the project | Local adaptation |
| --- | --- | --- |
| [Lauren Tan, poteto](https://github.com/poteto) · [Atlas verification example](https://github.com/poteto/verification-skill-example/blob/d5abe70d0d8c671672b6cef4069363f26c488feb/.cursor/skills/verify-atlas/SKILL.md) | Map a feature to its entry points, isolate the session, drive visible input and check durable effects. | A [journey field guide](../.agents/skills/orbit-verify/references/journeys.md) points to Godot tests, screenshot cases and restart checks. No external driver or account cloning. |
| [Noodle testing](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/.agents/skills/testing/SKILL.md) · [review](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/.agents/skills/review/SKILL.md) · [adversarial review](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/.agents/skills/adversarial-review/SKILL.md) | Reproduce before fixing, read local principles, challenge implementation and synthesize the evidence. | A regression needs an observable failure. Independent review roles specialize by risk. The lead can discard a false positive with reasons. The caller chooses models and permissions. |
| [Noodle scheduling](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/.agents/skills/schedule/SKILL.md) | Inspect actual project state and dependencies before selecting work. | `packet` uses current task files and public links. Coordinators recheck claims, drafts and PR heads. There is no background scheduler. |
| [Thomas Ricouard, Dimillian](https://github.com/Dimillian) · [review swarm](https://github.com/Dimillian/Skills/blob/05ba982bfeb0d77d3c97d4542b0ee15034d05f84/review-swarm/SKILL.md) · [bug hunt](https://github.com/Dimillian/Skills/blob/05ba982bfeb0d77d3c97d4542b0ee15034d05f84/bug-hunt-swarm/SKILL.md) | Split independent read-only questions and rank findings or competing causes. | The reviewer and investigator roles return the affected user, location, confidence, counterevidence and smallest discriminating test. |
| [Work packet template](https://github.com/Dimillian/Skills/blob/05ba982bfeb0d77d3c97d4542b0ee15034d05f84/orchestrate-batch-refactor/references/work-packet-template.md) · [batch coordination](https://github.com/Dimillian/Skills/blob/05ba982bfeb0d77d3c97d4542b0ee15034d05f84/orchestrate-batch-refactor/SKILL.md) | Identify a writer, dependencies, invariants, exclusions and verification for each packet. | The task graph provides the initial plan. A live board check reconciles it with work in progress. Guarded claims protect the local handoff. |
| [Review and simplify](https://github.com/Dimillian/Skills/blob/05ba982bfeb0d77d3c97d4542b0ee15034d05f84/review-and-simplify-changes/SKILL.md) · [project skill audit](https://github.com/Dimillian/Skills/blob/05ba982bfeb0d77d3c97d4542b0ee15034d05f84/project-skill-audit/SKILL.md) | Separate findings from edits and update stale workflows using observed evidence. | The guide tests inspect local commands, links, skill metadata and suite names. Examples come from public review incidents and reproducible fixtures. |
| [Codex subagents](https://developers.openai.com/codex/concepts/subagents) · [OpenAI Symphony specification](https://github.com/openai/symphony/blob/be10a1b79df723d6d7612b5651c8522704dafb2e/SPEC.md) | Use specialized roles, isolated workspaces and reconciliation with current issue state. | Optional project TOML files hold role instructions. The parent owns permissions. No new service, shared credentials or continuous polling. |
| [Cursor on long-running agent teams](https://cursor.com/blog/scaling-agents) · [Google review guide](https://google.github.io/eng-practices/review/reviewer/looking-for.html) | Separate planning from implementation. Review the design and ask whether a broken change would fail its tests. | We use a coordinator, scoped writers and independent checks. There is no required team size or quota of findings. |
