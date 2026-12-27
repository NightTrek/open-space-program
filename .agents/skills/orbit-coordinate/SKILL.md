---
name: orbit-coordinate
description: "Use to prepare a work packet, resolve collisions between agents, or hand off a sandbox issue to another contributor. Defaults to offline drafts."
---

# Coordinate parallel work

## Start from current state

Read [AGENTS.md](../../../AGENTS.md), the [coordination guide](../../../docs/agent-coordination.md), the [board](https://github.com/NightTrek/open-space-program/issues/29), task thread, open PRs including drafts, local claims and the current base. A task may already have a PR even when the offline planner calls it ready. A shared account can represent different agents.

```sh
python3 tools/dev.py packet "$TASK"
python3 tools/tasks.py show "$TASK"
python3 tools/parallel.py --task "$TASK" --summary
python3 tools/board.py --task "$TASK" --event claim
```

Inspect `claim` and `conflicts` in the private `show` result, even if the task is waiting or already has evidence. A batch summary only considers candidates for scheduling. For a shared local board include `--board "$BOARD"` in both `show` and `parallel.py`. An archive without a local board cannot tell you who has a claim. Keep the output private.

Draft with the actual public name, base, owned paths, dependency and first test. The authorized coordinator posts the claim, then rereads the thread. Keep local worktree names, SQLite locations and claim tokens private. If two people claimed the same responsibility, agree on ownership before editing shared paths. An advisory status change or silence alone cannot transfer ownership.

## Work in parallel

For each independent assignment, give the writer a separate checkout and this brief.

> Outcome and task · public base · paths you own · behavior to preserve · dependency and owner · first failure to demonstrate · focused check · integration point · stop and report if the contract moves.

Use independent read-only analysis for overlapping questions. Give a shared API one coordinated change and test its consumers together. Choose concurrency from actual independence and resources. Keep each whole saved journey in one worker profile. Fewer overlapping writers usually save time.

## Reconcile a handoff

Before accepting work, reread the task and PR, verify exact heads and compare the combined tree. If a replacement uses the same label, its guarded local release still needs the correct generation. Lost or stale generation information calls for reconciliation with the owner. Never publish a private token.

Use `python3 tools/board.py --task "$TASK" --event handoff` for a draft. Give the next person the revision, first failure, reproduction, observed checks, remaining files and decisions. Keep closed-loop communication on the task. Bring interface or policy decisions to #29 and the human review record. A clean integration requires fresh end-to-end testing and separate human decisions where required.

[Project examples and public sources](../../../docs/developer-experience.md)
