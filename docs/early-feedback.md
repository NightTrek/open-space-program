# See the first failed phase while the rest of the checks run

Use this optional local viewer to get a focused rerun while a long game test continues. Run it from a trusted checkout. It runs the game phases from [check.py](../tools/check.py) and keeps the selected tests, result and exit code. Full integration still needs the contributor checks, both game modes, reviewed images and the production self-test.

## Try it

In a POSIX shell, keep diagnostics in a fresh private directory. The foreground process prints at most one JSON line for a game run. It keeps running after the line appears.

```sh
attempt=$(mktemp -d) || exit 1
python3 -B tools/live_check.py --phase-timeout 0 --jobs 2 \
  --report "$attempt/checks.json" 2>"$attempt/private.log"
result=$?
printf 'Game check exit %s\n' "$result"
```

The example follows [the CI command](../.github/workflows/check.yml) and disables the per-phase watchdog. The usual 45-second default is unchanged. For example, on [a passing run](https://github.com/NightTrek/open-space-program/actions/runs/51973033114) the `capture_search` phase took about 59 seconds headless and 61 seconds rendered. A timeout alone does not establish a simulation failure. See the [verification guide](10-verification.md) for running journeys with spare cores.

Omit `--report` for a new `reports/live-<id>.json` on each invocation. A rendered run also needs a display and `--rendered`. Use a separate report path for that run. A selected journey or shard uses the usual `--suite` or `--shard` options. Listing and combining use the standard command streams.

A failed phase can produce an event like this one. The report name changes on every suggestion.

```json
{
  "event": "phase_failure",
  "mode": "headless",
  "suite": "runway_bearing",
  "phase": "strip_west",
  "command": "python3 tools/check.py --suite runway_bearing --phase-timeout 0 --report reports/rerun-84631da93c7344b88e64f3a81e13f994.json"
}
```

1. Inspect the suggested suite and command against the local registry. Run the entire journey in the same revision and mode. Each journey can carry saves between phases. The suggested report and its sibling image directory are separate from the original attempt. Pick a fresh name if repeating a suggestion.
2. Keep the original process running. Check its exit code and full report. `python3 -B tools/first_failure.py "$attempt/checks.json"` orders failures by registry position. The live view reports the first error a worker observes. Those can differ, especially under parallel execution.
3. For an image collection failure, `event` is `capture_failure` and `phase` is null. The suite owns the capture. Review the saved image evidence and the private log. Setup, benchmark or final report failures can occur outside a phase. **Silence never means success.**

## For agents and tools

- Keep stdout separate. Send stderr to a private per-attempt file or drain it concurrently. A full undrained diagnostic pipe can stall a test. Combining streams exposes game output, private paths and untrusted text.
- Treat the hint as guidance. The observer derives the command from a registered phase, mode and watchdog. It never uses an assertion name or console line as a command. Checkouts and incoming strings still require review. Do not execute arbitrary JSON or log text.
- A disconnected reader can lose the hint. On POSIX a full pipe drops the hint without holding up later phases. Use the actual exit and report even if the viewer disconnects. Do not use partial output as an approval, claim or proof.
- Use `python3 -B tools/test_live_check.py` and `python3 -B tools/test_first_failure.py` to exercise the observer and saved reports without launching the game.

## Why this example matters

On [the original revision](https://github.com/NightTrek/open-space-program/commit/7943d89909fe6f2330a60b3360a05dcedf1e200b), the west runway test observed a second liftoff and touchdown. The [push](https://github.com/NightTrek/open-space-program/actions/runs/52059551159/job/160969167653) and [PR](https://github.com/NightTrek/open-space-program/actions/runs/52059716122/job/160969711552) showed the failed phase at position 115 of 407, about 15 and 21 minutes before the jobs ended.

In a local Godot 4.7.2 replay the original three phases produced 99, 64 and 58 checks and exited 1. The [corrected revision](https://github.com/NightTrek/open-space-program/commit/a1e2495e003dd4e5510a40511e804ba7a82041ed) produced 99, 64 and 64 and exited 0. With and without the viewer, both headless and software-rendered reports matched apart from elapsed times. Replaying all 1,605 phase summaries from those two jobs and two successful neighbors gave one hint for each failed job and none for either clean control. This checks detection on a known case. The effect on human diagnosis time remains to be measured in [the pilot](https://github.com/NightTrek/open-space-program/issues/212).
