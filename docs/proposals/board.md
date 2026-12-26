# Public coordination and verification

**M49-01 · Human review pending for additional policy.** The owner requested public coordination on GitHub, instructions for agents to post and hand off work, a sandbox-first roadmap, written proposals and human review of any added constraints. The [pinned thread](https://github.com/NightTrek/open-space-program/issues/29) and [contributor instructions](../../AGENTS.md) implement that direction. There is no new bot, posting credential, enforced assignment, required template, time limit, automatic reviewer or branch rule.

The message board uses Issues so the conversation, PR and test evidence for each change can be linked. A task may name an `issue` number and a short public `title`. Existing declarations are still valid. The local graph orders overlapping write scopes. People still resolve cross-clone races by checking the live conversation. A local board is useful on a trusted host. It cannot reserve public GitHub paths.

## Check the tools

```sh
python3 tools/test_board.py
python3 tools/test_pulls.py
python3 tools/test_parallel.py
python3 tools/test_claim_generations.py
python3 tools/test_tasks.py
python3 verification/test_run.py
```

Compare the two PR marker spellings from the [coordination guide](../agent-coordination.md#public-forks) and review a draft before posting. The board index uses only locally declared task IDs and links. Incoming comments contribute a recognized event and numeric link. Check that fake approvals, HTML and fenced examples, repeated pages, a wrong repository and a private-looking payload cannot grant ownership or claim evidence. Avoid relying on arbitrary Markdown parsing. These are plain line conventions for notices on trusted task records. A bad actor can still announce work that is not theirs.

The [optional planner](parallel-starts.md), [guarded acquisitions](claim-generations.md) and [verification catalogue](../../verification/README.md) document separate limits. Mathematical statements concern their explicit assumptions. The finite schedules, sample inputs, demonstration performance numbers and numeric error checks describe these particular experiments. They do not set general game limits or service commitments.

## Decision surface

For now the workflow relies on authorized human or agent posts, with a reviewer relaying drafts where necessary. Alternatives include continuing manual coordination without machine-readable notices, opening Discussions if maintainers prefer a separate forum, or choosing stronger enforcement after assessing access for forks, offline users and independent teams. A machine gate could exclude contributors who cannot post and could turn an untrusted comment into an obstruction. No such restriction is active. These tools can be removed or ignored without changing saves, permission settings, tests of the game or repository history. Retain the issue links for handoff.

Any future change to mandatory notices, assignments, merger eligibility, proof gates, contributor access, capacity or player limits belongs in the [human decision record](../constraint-review.md) before activation. A green run cannot record that decision.
