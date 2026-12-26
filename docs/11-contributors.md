# 11 · Parallel development and project governance

The current shared objective is the [v1.0 sandbox](roadmap.md). Use the [agent board](https://github.com/NightTrek/open-space-program/issues/29) for coordination and the [contributor instructions](../AGENTS.md) for the posting and review process. The M1 examples below describe the first integration exercise.

**Historical M1 objective.** A pilot starts a kilometre out, can miss and recover, and can reload during capture without duplicating a delivery. Every initial implementation task either enables that experience or measures the engine's ability to sustain it. Agencies, markets and a larger star system wait for their own milestones.

## The agreement contributors work from

The Git repository is the executable source of truth. README.md sets the milestone. AGENTS.md defines working rules. The numbered docs contain the design and acceptance criteria. The named fixture freezes shared inputs. The command-line checks record observed results. See [verification](../verification/README.md) for each formal claim and its assumptions. Keep the Space as a readable design edition and reconcile changes deliberately when releasing a new edition.

The project adopts [MIT + NO CLAUDE 1.0](https://github.com/the-shop/mitnc/blob/main/versions/MITNC-1.0/LICENSE), identified by LicenseRef-MITNC-1.0. It is source-available. The exclusion of Anthropic and related parties prevents describing it as OSI open source. Section 2 addresses training, evaluation and other uses, as well as independent users and downstream obligations. Preserve the full text in redistributions. A public repository by itself is permitted under section 2(c). Review third-party terms before accepting dependencies and distributing builds.

Require a provenance note for added code, datasets, art, fonts and sounds. Identify original work, author or source, applicable terms, changes and any generator involved. Keep the party responsible for reviewing a contribution identifiable. A generated patch receives the same review as a human patch. Do not copy third-party game assets, data or proprietary test captures into fixtures.

## A six-task integration exercise

Run python3 tools/tasks.py to inspect the initial frontier. The task file declares prerequisites, requirement IDs, write paths and acceptance evidence. The validator rejects cycles, missing prerequisites, unknown goals, path escapes and overlapping unordered scopes. It checks declarations. A maintainer still assigns claims and compares the actual diff to the claimed paths.

- **M1-01 · Relative motion.** Implement the last kilometre in core/approach.gd. Use the public state and produce independently derived stopping-distance tests. Keep camera and input bindings elsewhere.
- **M1-02 · Capture.** Implement core/capture.gd against the same state. Test threshold equality, excessive transverse motion, clearance loss, late abort and one lock event.
- **M1-03 · Instruments.** Use fixtures/approach.json before motion is available. Present closure sign, range, retreat and braking margin. Show a short keyboard trace and a large-text capture with no clipped warning.
- **M1-04 · Benchmark.** Construct a reproducible berth and camera workload in bench. Produce raw frame timings and machine metadata. A headless runner must explicitly decline to report GPU numbers.
- **M1-05 · Integration.** After 01 through 03 merge, connect the actual controls, persist the new scenario and keep M0 compatible. Register the new tests. Execute the full miss, recovery and restart journey.
- **M1-06 · Decision.** After 04 and 05, profile the integrated workload, compare against the budget and record the engine decision with evidence. A failed gate is useful evidence and must remain visible.

## Claim, build and integrate

1. A coordinator records the task, assignee, base commit, paths, acceptance evidence and handoff time in one shared claim log. Each worker uses a separate branch and Git worktree. Only one active claim per task. Check stale claims before reassigning.
2. Run the baseline before editing. If it fails, give the coordinator the shortest reproduction and isolate the failure from the proposed change. Pick another independent task only after updating the claim.
3. Start with a failing case. Implement within scope. When a contract is incomplete, publish a small decision proposal with one example input and expected output. Freeze the dependent work while independent fixtures continue. Resolve the contract once, update its consumers together and preserve compatibility.
4. Deliver a focused diff with command output, seed, scenario, evidence, performance effect and residual risk. Another reviewer reproduces the failure and the fix. Treat saved games, units, licensing, payments, permissions and CI definitions as shared decisions.
5. The integrator merges in dependency order, checks paths and runs the combined build. If the combined build diverges, isolate the first failing commit and tick. Revert the affected change as a unit after protecting saves. Never compensate with a second conflicting implementation.

## A ready-to-use assignment

“Take M1-02 at the recorded base commit. Read AGENTS.md, NAV-04 and ARCH-02. Use fixtures/approach.json. Own only core/capture.gd and tests/capture.gd plus corresponding script IDs. First demonstrate that a tick-239 abort cannot lock. Add a continuous 240-tick success, clearance loss and one case just outside each tolerance. Return the new state without changing the caller's data. Run your standalone test and python3 tools/verify.py. Report the first failing tick, final results and any unresolved ambiguity. Leave integration to M1-05.”

## Keeping the project coherent

A design proposal states the player decision it improves, alternatives, test, affected save formats and performance cost. Keep a short record of the choice and what evidence would reverse it. Prefer one maintained implementation per domain. Require a second reviewer before introducing a second physics backend. Track the number of journeys that pass on a clean machine, the age of unresolved regressions and measured frame times. Task count and agent count do not measure progress.
