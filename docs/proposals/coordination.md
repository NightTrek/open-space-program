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

## Large contributor groups

**Pending human review.** Independent task files, per-host claim boards and public PR notices are optional tools. They do not change who may work on a path or merge a pull request. The earlier overlap check still compares literal path components and allows precedence through dependency edges. It now visits prior writers indexed by their scopes. A later write can replace the record of an earlier one only when the dependency graph orders the two. A write to a child keeps the older ancestor visible to siblings.

A human could propose a required PR marker, exclusive claims, a per-team quota, a service with authenticated leases, a response deadline or a performance threshold. None of those policies is active. Review evidence would include collisions observed on real contributions, fairness to small fixes, storage and privacy costs, and ways to recover from failed coordination. Stop using the optional flags or PR report to revert to ordinary Git review. The board keeps its original claims table readable by older worktrees. A label identifies intent. Host permissions protect access. A public PR cannot write a private board.

The synthetic sizes in [the load exercise](../agent-coordination.md#measure-planning-cost) are examples. They set no game or contributor limits. Hosting multiple users, granting credentials and connecting remote services are separate deployment decisions. No coordination service is deployed by this change.
