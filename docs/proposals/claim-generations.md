# Optional claim generations

**M49-05 · Pending human review.** This is an opt-in safeguard for [local coordination](../agent-coordination.md) on one trusted host. Existing reservations, label-only commands and older board records remain usable. No claim requirement, expiry, user limit, branch protection or CI policy is proposed.

## Keeping a delayed handoff from releasing new work

Suppose a contributor releases a task, claims it again under the same label, then retries the first release after a restart. Matching only the task and label can clear the second assignment. The new option identifies the acquisition itself even if the scope, branch, revision and timestamp all repeat.

On a board whose releasing clients have been updated, ask for a guarded claim and retain the original successful receipt. For example, with `BOARD` set to an absolute path on the shared local disk, the first two commands below obtain the generation. The third belongs at handoff.

```sh
receipt=$(python3 tools/tasks.py claim M3-02 --agent cargo --guarded --board "$BOARD")
generation=$(printf '%s' "$receipt" | python3 -c 'import json, sys; print(json.load(sys.stdin)["claimed"]["generation"])')
python3 tools/tasks.py release M3-02 --agent cargo --generation "$generation" --board "$BOARD"
```

Omit `--board "$BOARD"` on both commands to use the common Git directory of linked worktrees. Shell variables do not survive a restart. Keep the receipt privately outside the checkout if the handoff will resume later. A release can come from another worktree even after the task has been retired from that branch.

**Retry with the original receipt.** Never take a fresh generation from `status` or `show` to retry an earlier handoff. That generation may identify someone else's newer assignment. If the receipt is lost, coordinate with the current holder before deciding whether to release any current work.

| Stored claim | Release by its label | Release by label and generation |
| --- | --- | --- |
| Old or unguarded | Succeeds | Refused, including an empty generation |
| Guarded | Refused by updated clients | Succeeds only for the matching generation |

A different label cannot release either kind through this API. A missing claim still reports an error. For a guarded acquisition, the optional `generation` field in the existing JSON record holds a fresh UUID4 in hexadecimal. The identifier serves as an equality check. It conveys no ordering, time, identity or permissions. A collision is possible in principle. Reacquiring through the updated ledger with a recycled guarded record also issues a fresh generation. The label and generation are checked inside the same writer transaction as the deletion.

**Compatibility boundary.** Anyone with board access can read a generation. Older clients and direct SQL writers can still delete guarded claims by label alone or replace their data. Use updated clients throughout a workflow if it relies on this protection. An unguarded acquisition still permits the original retry hazard. Reverting the tools leaves the claims readable and removes enforcement by the reverted client.

## Updating the index without discarding old data

A prior writer can use only the two-column `claims` table. Four triggers queue dirty keys so the next ledger transaction can rebuild the affected prefixes. For a same-key update, both update triggers queue that key. SQLite can apply an outer `OR ABORT` or UPSERT policy to the insert inside a trigger, overriding its `OR IGNORE`. Repeated edits within one transaction expose the same failure.

The first committed ledger transaction installs versioned triggers under `BEGIN IMMEDIATE`. Each checks whether the key is already pending before inserting it. A rename still queues the old and new names. Indexed boards retain their existing records, pending keys and indexes. A pre-index board gets its initial index as before. No global SQLite version flag is overwritten. Read-only commands do not migrate the board. A failed operation rolls back the migration along with its other changes, so an older writer can still encounter the original trigger behavior until a successful upgrade.

## Checking the proposal

```sh
python3 tools/test_claim_generations.py
python3 tools/test_tasks.py
```

The focused tests use disposable local databases. They cover delayed releases after an identical reissue, process restarts with a changed revision, a retired task, concurrent releases, release rollback, old records and repeated prior-client writes on both new and indexed boards. The subprocess example uses a temporary Git repository when Git is available. The UPSERT example runs where SQLite supports that syntax. The optional claim verifier can check the original label-only contract independently. Protecting a command with its receipt does not serialize work on different boards or grant exclusive access to files.
