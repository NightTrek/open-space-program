# Finding the right place for a change

Open Orbit is a modular game running in one process. A bounded context names the part of the game that decides a question. Construction owns the design on the workbench. Flight owns the mass and motion of the launched vessel. Commerce owns the goods in its hold. A programmer changing how an engine drains a tank can work within flight without taking over shipment payment.

## Follow a sandbox launch

The **sandbox** context handles navigation and file selection. It asks **drafting** to edit the connected craft. Each installed part references an ID in **catalogue**. A rollout transfers an immutable design to **range**, which owns physical time and every separated piece. **Dynamics** resolves mass, forces and motion. **Guidance** issues ascent commands. **Attitude control** chooses a heading and allocates torque using a detached estimate of the installed actuators. The range chooses one steering owner and samples every target before advancing either vehicle. **Projection** reads the result to forecast a local coast. **Astrodynamics** combines those coasts across moving reference frames, measures encounters and proposes transfers. **Maneuvers** owns the editable schedule, pilot and receipts. **Orbital berthing** resolves relative pilot inputs, impact and joint motion for two primaries. **Surface guidance** reads rotating sites, ground tracks and clearance and tests a flight to first physical contact. Its forecast uses the same burn controller as the ship. **World surfaces** renders the shared terrain for flight and navigation. Saving goes through **records**, with a fresh workshop validated before adoption.

For example, to change an engine, first inspect `python3 tools/contexts.py impact core/rigid/propulsion.gd`. Exercise its force and mass accounting with `python3 tools/check.py --suite rigid` and the player journey with `python3 tools/check.py --suite sandbox_day`. The separate program experiments described below remain available for source regressions.

A docking example illustrates the split. The range identifies two launches by stable number, hands their primary vehicles to one approach and owns the common clock. The pair measures its two installed collars and requests forces from dynamics. Both histories receive the contact event at their own launch ages. The view projects a detached measurement into the port sight. Changing camera never advances the clock. See [docking in the sandbox](17-docking.md) and [the range contract](proposals/coupled-range.md).

The **aeronautics** context owns trim, runway-relative instruments and flight control for an aircraft. It asks **dynamics** to move the actual airframe. The **range** owns the shared clock, gives one controller authority and restores its history. The [aircraft journey](23-aircraft.md) checks those contracts from the horizontal workshop through touchdown.

## Read the map

```sh
python3 tools/contexts.py list
python3 tools/contexts.py show commerce
python3 tools/contexts.py impact core/relay/power.gd
git diff --name-only -z origin/main...HEAD | python3 tools/contexts.py impact --stdin0
python3 tools/contexts.py audit
```

Each file under [contexts](../contexts) describes a team's vocabulary, responsibilities, source areas, public scripts, consumed information and tests. The name of the file identifies the context. A context describes a piece of the game. It does not grant GitHub permissions or assign a particular person. Several people can own separate tasks within one context. See [parallel work](agent-coordination.md#plan-work-across-many-teams).

`show` includes the upstream producers that a feature uses and downstream consumers that depend on the feature. `impact` maps a file, folder, test registration or deleted resource back to its owners. It follows dependencies in reverse and suggests suites for local iteration. A changed radio power calculation reaches communications, research and the fleet. A changed receipt order can affect dispatch and program finances. The exact answers come from the current checkout.

The audit reads static resource references, scene paths and declared relationships. It reports ambiguous or missing ownership, unknown consumers, stale API paths, missing resources, unassigned tests, reads of internal core scripts and references from the simulation to the client. A cycle groups mutually dependent contexts across core code or explicit business relationships. An art asset shared by two screens does not create a business cycle.

The scanner never imports game code. It may miss dynamic paths, inherited references, shared dictionaries, signals, injected objects and calls through cached script constants. A clean report does not imply that every caller will compile. Changes to workflows, packaging, global settings or undocumented paths need separate review. The report is advisory. Full end-to-end verification still runs before merging.

## Follow a transaction

A freight crossing illustrates where a correction belongs.

1. **Dispatch** describes the line, due departure, carrier and quantity. A missed window belongs to dispatch.
2. **Commerce** owns the actual stock, reservation and delivery receipt. A duplicate delivery must reproduce its existing result without another payment.
3. **Flight or aviation** derives a physical mass change from that custody change. A pilot, tethered person and cargo each count once. A failed transfer cannot lighten the source.
4. **Operations** selects the next event across the fleet and advances to that epoch. It coordinates the handoffs and records what happened. It can schedule a launch without owning the fuel-flow equation.
5. **Finance** evaluates mission evidence for an optional award. An order receipt and a sponsor award have distinct identities.
6. **Presentation** formats the result as a player action, log entry and usable next step. A renderer may smooth the view while the command history stays deterministic.

For a new cross-context change, describe the decision, its single source of truth, where state changes, the facts consumed elsewhere and what a retry means. Use the smallest useful contract. A local helper needs no message bus. A dropped or repeated command with financial consequences benefits from a durable idempotency key and a receipt. A flight simulation can keep tight arrays in its inner loop.

## Applying domain-driven design here

| Concern | Current example | What to exercise |
| --- | --- | --- |
| Aggregate | The exchange owns stock movements, reservations and order receipts. | A command succeeds once or leaves the complete ledger unchanged. |
| Value | Numeric observations use [portable values](../core/storage/values.gd). | A historical JSON integer can match a float. A boolean cannot impersonate a reading. |
| Domain service | [Orbital geometry](../core/navigation/geometry.gd) calculates frame-relative quantities. | Compare with an independent physical example and edge cases. |
| Application service | [Fleet](../core/program/fleet.gd) coordinates the simulation clock and multiple owners. | Run a real journey that crosses contexts and reload halfway. |
| Adapter | [Program records](../core/persistence/record.gd) read an archive through migration and reconstruction. | Decode historical writers into an isolated candidate. A failed validation leaves the live game untouched. |
| Read model | [Attachment loads](../core/load_paths/loads.gd) reconstruct the force and moment on each branch from a detached physical observation. | Editing any displayed reading leaves the vehicle, its catalog, its controls and the next observation unchanged. |

An aggregate is the group of state that must change consistently in a command. It can contain several objects or compact numerical arrays. Distinct terms can describe the same physical object. An engine specification, an installed engine and an operating engine have different identities. A saved design describes installation choices. It never acquires the fuel consumption history of a previous flight.

### Existing seams and remaining debt

The storage codec preserves exact scalars independently of file access. Radio and research share a deliberately small set of checks for recorded measurements. Network power and orbit prediction stay out of those checks. Validating a fleet now constructs a complete, isolated candidate before changing the running program. [The restoration cases](../tests/restoration.gd) use records written by historical releases.

Some early panels and services still receive the fleet object directly. The context map makes that dependency visible only where a static import or a business contract records it. When touching one of these paths, an adapter can translate the necessary state to a detached projection and translate player intent to a domain command. Standalone numerical code can consume physical values without depending on the entire game. Keep work focused on the behavior under review.

## Parallel changes to a public contract

A producer can add a compatible reader, command or projection and a fixture while consumers continue to use an earlier version. A consumer can work against that fixture in its own worktree. Integrate both sides against the same physical and economic scenario. Exercise successful handling, rejection with no partial effects, retries and a save/reopen between causes and effects. The previous reader can be reconsidered once its archives have coverage. Record proposed restrictions and who reviewed them in the [decision record](constraint-review.md).

For a new feature, a team can keep its own context file, task file, source subtree, test script, registration and proposal in one pull request. File ownership discovery is independent of CI execution. An overview update or new required standard is a separate discussion. The [architecture proposal](proposals/domains.md) lists open review questions.
