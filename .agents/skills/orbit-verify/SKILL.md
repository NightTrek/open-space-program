---
name: orbit-verify
description: "Use for a sandbox test plan, regression fixture, rendered verification or inspection of full game evidence. Covers player input and persistent side effects."
---

# Verify a player journey

## Define the observable claim

Read [AGENTS.md](../../../AGENTS.md) and use the [feature map](references/journeys.md). Name the starting state, user action, expected change and what stays unchanged. Map the claim to its owner, registered phase, acceptance test and visual or saved-state evidence. Identify a failure the old code would miss.

## Follow real input

In a trusted isolated checkout, run the focused journey in each relevant mode. Use the configured main scene, normal keys, pointer or controls for player-facing claims. Observe internal state after the action to check its effect. Use independent temporary profiles across workers and retain a common profile only within a declared multi-session journey.

```sh
python3 tools/dev.py focus sandbox_day --list-suites
python3 tools/dev.py focus sandbox_day
python3 tools/dev.py focus sandbox_day --rendered
```

Check the branch most likely to fail, such as a second entry point, cancel, empty selection, stale target, incompatible save or retry. Wait for the state change the feature promises. Check persistence after a fresh process, selected vehicle identity and simulation time. Compare both side effects and stable captures.

## Collect trustworthy results

For a trusted integrated commit, `python3 tools/dev.py full --plan` shows the three stages. `python3 tools/dev.py full` runs them on a clean committed snapshot. The [evidence guide](../../../docs/developer-experience.md#read-evidence) explains standalone ZIP inspection, independently obtained receipts and retries.

Report the exact revision and attempt, command, assertion IDs, mode, first failure and residual uncertainty. Separate focused, full, proof and native-platform outcomes. If the scenario needs a display or device you lack, name that gap. Do not publish a success on behalf of another reviewer.

[Project examples and public sources](../../../docs/developer-experience.md)
