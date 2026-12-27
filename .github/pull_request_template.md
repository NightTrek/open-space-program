## Task and intended behavior

Link the [task issue or board thread](https://github.com/NightTrek/open-space-program/issues/29) and your review update. Give the requirement, public base and head. For discovery add a plain line with `Open-Orbit-Task` followed by the actual task ID.

What could the player or contributor do before? What should happen now? Give the smallest reproduction.

## Scope and compatibility

Name the owning domain, changed contracts and consumers. Link the agreed file split for parallel work. Mention saves, retries, source and asset rights, tool disclosure, reviewer and rollback where relevant.

## Evidence

Include commands and the revision they exercised. Mark outstanding or inapplicable work explicitly. Keep credentials, raw logs, local claim data, private links, worktree paths and real saves out of the PR.

- **Baseline and regression** — First failing assertion, input or seed, expected state, actual state and first divergence.
- **Focused checks** — Domain, boundary and negative cases. For visible changes, show the user path and resulting state. For performance, give comparable measurements and hardware context.
- **Formal claim where relevant** — Invariant, assumptions, bounds, independent oracle, solver result, expected counterexample and remaining gaps.
- **Integration before merge** — Current combined tree and run links for headless, rendered, images and production self-test. Name any change since verification. Record the independent review for shared behavior.

## Risks and human decisions

Describe residual risks. Link the written record for any proposed constraint and the human decision before activation. State when there are no new constraints.
