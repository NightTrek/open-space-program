---
name: orbit-investigate
description: "Use for an unexplained Godot failure, a flaky journey, stale receipt or regression. Identify the first divergence before assigning a fix."
---

# Investigate a failing journey

## Collect a reproducible symptom

Read [AGENTS.md](../../../AGENTS.md). Record the actual revision, input, mode, Godot build, environment, seed if any, phase and first failed assertion. Distinguish an unavailable dependency, a missing artifact, an assertion failure, an engine error and a timeout. Preserve the first failure locally. No public raw logs, save files, credentials or private paths.

Identify the good control and the smallest trusted failing case. Captured code from a public PR stays inert until reviewed. A reviewer can reason from a log while an authorized tester replays the trusted version.

```sh
python3 tools/dev.py review --path client/program/palette.gd
python3 tools/dev.py focus berthing_ui
python3 tools/dev.py focus berthing_ui --rendered
```

For the [palette regression](https://github.com/NightTrek/open-space-program/pull/95), the clue was `BERTH_UI.band.ports.1` on a rendered port picker. The common style reached a different screen. Use `python3 tools/journey_card.py berthing_ui` to locate the capture and `python3 tools/first_failure.py reports/rendered-berthing_ui.json` to find the failed phase. The Boolean test omits the counts. Recompute the bright, dark and distinct-color counts from the image or inspect them in a debug run on the same display. A passing headless journey cannot explain a failed pixel check.

## Separate competing causes

If parallel investigation was requested, give each `orbit_investigator` the same known input and a different question. A single investigator can use the same questions in turn.

- **Reproduction** — Which fresh profile, input method, clock partition or render mode removes the discrepancy?
- **State** — Trace one value from input through owner, persistence and consumer. Where does it first disagree with the expected event, frame or SI quantity?
- **History** — Which trusted diff could affect that seam? Verify both endpoints before drawing a conclusion from history.
- **Test** — Could the oracle, fixture, timeout or image mapping explain it? Identify one observation that separates a production defect from a faulty assertion.

Return a short causal chain with evidence for and against the leading explanation. Include the first divergent state, minimal command, observable failure, uncertainty and next discriminating experiment. Hand the regression to the owning writer. Changing a tolerance, snapshot or retry count requires its own rationale and review.

[Project examples and public sources](../../../docs/developer-experience.md)
