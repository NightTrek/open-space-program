# Local coordination and possible future policy

**Decision pending human review.** The current [coordination helper](../agent-coordination.md) is optional. No branch protection, required claims, expiration, ownership permissions, or merge checks are introduced by it. Running verification does not require holding a claim.

## What is active

The existing dependency checker reads the milestone manifests together. Recorded results describe prior verification. Missing evidence is visible in the report. An agent may inspect the graph, reserve a task locally or coordinate entirely through an existing shared log. A reservation is one record in a SQLite transaction. Conflicting requests cannot both own the same record or overlapping path in that store. This has no effect on access to files or Git operations. A matching label on release helps catch mistakes. A label is not an authenticated user.

The task graph describes an intended integration order. The physical machine evaluation remains open separately. Completing it is not a prerequisite for implementing the yard or the next expedition. No new gameplay limits or hardware targets are proposed here.

## Options for a reviewer

- **Keep the helper optional.** This is the current behavior. A shared issue or existing assignment log can coordinate separate clones. Local transactions handle simultaneous requests within linked worktrees.
- **Require claims before editing or merging.** Inactive. This might reduce duplicated work, but would create friction for small patches and could block contributors in separate clones. A local record alone cannot prove reviewer consent or remote ownership.
- **Expire or reassign unattended claims automatically.** Inactive. A paused long simulation could lose its assignment while still working. An alternative is to inspect timestamps and handoff notes, then agree on a release with the owner.
- **Require evidence fields in CI.** Inactive. Fields help readers find a result, but their presence cannot establish that the check ran. An alternative is the current advisory report and a reviewer inspecting actual run output.

The worktree tests in [tools/test_tasks.py](../../tools/test_tasks.py) compare simultaneous claims, diverged file paths and release from another branch. Evidence for a future policy would include observed duplicate edits, stale handoffs and cross-clone conflicts. The tests exercise mechanism only. They do not establish the need for mandatory coordination.

To stop using local claims, release outstanding entries and continue with the shared log. No tracked code, permissions or branches depend on a local reservation. A future policy change could be reversed by removing its enforcement and keeping the graph informational. Record any human decision, review link, scope and reversal in the [constraint review record](../constraint-review.md).
