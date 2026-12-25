## Task, requirement ID and base commit

An optional line such as `Open-Orbit-Task M5-04` helps others discover overlapping work. Include public identifiers only. Keep local claims, private logs and personal information out of this description.

## Behavior before and after

## Changed paths and shared contracts

Describe the owner of the changed state, the affected consumers and any retry or migration behavior. The optional `python3 tools/contexts.py impact PATH` report can help.

## Verification
- [ ] Baseline and final python3 tools/verify.py
- [ ] Failing case reproduced before change
- [ ] Independent reviewer for shared behavior

Include commands, IDs, seed or fixture, first divergence, timing context and artifact path.

## Save compatibility, asset provenance, tool disclosure and rollback

## Constraint review

Identify any new or changed limits and link their written records. For new constraints, include the human review and decision before activation. State when there are no new constraints.
