---
name: orbit-proof
description: "Use for a formal invariant, state machine, solver model, numerical error bound or proof-to-implementation review. Identify assumptions and counterexamples."
---

# Challenge a verification claim

## Define the claim

Read [AGENTS.md](../../../AGENTS.md) and the [verification catalogue](../../../verification/README.md). Write the assumption, quantified inputs, units and frames, action, forbidden state and observable consequence. Separate safety from progress. Name fairness or scheduling assumptions for eventual outcomes. Identify an admissible initial state and show the transition can occur.

## Find the weakest connection

An independent `orbit_verifier` can read the model and adapter while a trusted tester runs the experiment. Check the oracle is independent of the production calculation. Look for an unreachable premise, unchecked fallback, missing mode, missing measurement, Boolean passed as an integer, duplicate or omitted case, and a comparator that rounds away an error.

```sh
python3 tools/dev.py proof --list
python3 tools/dev.py proof --only claims
python3 tools/dev.py proof --only berthing --only editor_history
python3 tools/dev.py proof --all --prove
python3 -B verification/review/check.py --prove --json
python3 -B verification/review/check.py --mutant
```

The docking replay compares controller handoff and restored endpoints against actual Godot observations. In the broken model, pairing, contact and a one-sided release leave inconsistent endpoints. Check that specific trace. The editor replay checks that a rejected edit preserves redo. The actual change is protected only when the observation adapter sees the relevant field.

The final command should exit **1** for the mixed-attempt counterexample. Verify that exact reason and the ordinary positive control. A crash, missing solver or parse error cannot establish the expected witness. The [retry model](../../../verification/review/README.md) distinguishes a broken control from an expected discrepancy.

## Report scope

Record the property, model revision, input partitions or bounds, solver and answers, positive feasibility witness, expected fault, first differing observation and unmodeled behavior. Distinguish exact mathematics, finite exploration, numerical comparison and a running game. Explain how real observations map to the model. Include any untested transition and a follow-up that would falsify the conclusion. Record proposed changes to tolerances or gates for human review.

[Project examples and public sources](../../../docs/developer-experience.md)
