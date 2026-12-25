# 09 · Simulation architecture, saves and modding

For the implemented context boundaries, examples and outstanding work, see [chapter 12](12-domains.md). This chapter retains the initial technical design and historical fixtures. The live inventory comes from `python3 tools/contexts.py list` and `python3 tools/contexts.py audit`.

**One writer owns world state.** The client, planner, AI dispatcher and tests submit commands. The simulation validates them against an epoch and revision, advances the world and publishes snapshots plus receipts. This keeps several agents from inventing different meanings for the same flight.

## ARCH-01 · Dependency rules

- **Foundations** own frame transformations, units, clock, stable IDs and numeric utilities. They depend on no game or rendering module.
- **World** owns body states, terrain queries, illumination, atmosphere and weather. It supplies read-only samples at an epoch. Rendered surfaces cannot override authoritative height.
- **Vehicle** owns blueprints, components and network connectivity. **Dynamics** consumes resolved vehicle properties and world samples to return forces, resource deltas and potential contacts. Neither subsystem calls the UI.
- **Operations** validates authority, reconciles simultaneous events and commits topology, crew location, contracts and custody. Persistence reads committed state only. Predictions work on a fork with no external side effects.
- **Client** owns input, camera, audio, localization, rendering, file selection and presentation. Convert coordinates at this boundary. Do not send mutable engine nodes to workers. The serverless desktop game can run the same simulation in a test process without a viewport.

In M0, core/orbit.gd evaluates an analytic transfer, core/mission.gd owns a single command journal and client/checkpoint.gd handles file I/O. The larger module split is a target design. Extract modules when they have an independent consumer or performance profile. Keep the public data contract stable while implementations change.

## ARCH-02 · M1 interface freeze

Use fixtures/approach.json as the common synthetic initial state. All three first-flight modules consume this shape. Values are SI except the explicitly marked degrees. Range is Euclidean distance, closure is positive when approaching, lateral coordinates are target-frame right and up, and the fixture starts on the outward side of the port. The free approach ends at contact or crossing of the port plane. A miss transitions to retreat and must not silently reflect position.

**Approach.step(state, input)** returns a new dictionary after one 1/120 s tick. Inputs are axial acceleration in m/s², positive toward the target, and two lateral accelerations. Use keys axial_mps2 and lateral_mps2. In the first fixture cap each component to ±0.1. Hold attitude fixed until the attitude task lands. Derive axial position from range and lateral displacement, then derive axial velocity from closure and the lateral dot product. Guard the degenerate near-plane case. Emit a missed flag for an uncaptured crossing. For a held acceleration integrate displacement using the average of old and new velocity.

**Capture.step(state, abort_requested)** returns a new state at the same tick after eligibility checks. Update dwell_ticks once per completed tick. In soft capture constrain translation and damp relative motion so a compliant ship can remain within the envelope. Lock at 240 qualifying ticks. Abort wins a tie. Invalid eligibility resets dwell. A locked berth requires a separate undock command. Correct for lateral speed when testing total relative velocity.

**ApproachPanel.present(state)** receives an immutable snapshot. Draw signed velocity, range, lateral displacement, braking distance and clearance. Read locked and dwell_ticks directly. Issue intent through a separate input path. Never modify the snapshot. All three modules must accept the unmodified fixture, preserve unknown extension fields and return independently owned nested arrays where applicable.

## ARCH-03 · Commands and events

A future command envelope includes schema, branch, tick, sequence, actor, subject, expected revision, kind and payload. Accept finite values and known units only. Reject late commands with a machine-readable reason and a player-facing remedy. Use stable ordering for ties. Give emergency abort priority, then resolve integrity and contact, custody changes, completion and expiry. A command either commits all of its effects or none. Preserve a deduplication index through checkpoints.

Publish a world snapshot at the end of the tick. A presentation consumer can miss intermediate snapshots while still receiving every important receipt. A slow telemetry consumer drops optional samples before affecting simulation. Expensive predictions carry the origin revision. Discard outdated results after a new command. A planner must show how old its forecast is.

## SAVE-01 · Safe restoration

The prototype stores a scenario identifier and only the accepted action sequence. It reconstructs a new mission by replaying valid actions in order. A bad file leaves the current flight running. The current format intentionally supports only the fixed scenario. A changed initial mass or different command meaning requires a new scenario revision.

For campaigns, save a bounded snapshot plus a short event journal. Include build and schema revisions, enabled content, random streams, active reference frames, world time, vehicle topology, unprocessed events, camera-independent crew state, port reservations, balances and command receipts. Write to a temporary file, verify integrity, rotate the last known good copy, then replace the current slot atomically where supported. Test a disk-full failure and termination at each write boundary. Retain the prior original for migration.

Migrate a copy one schema version at a time. Validate identities, quantity conservation, parent links, pending deadlines and finite numeric ranges before activation. Reject future versions without rewriting them. For missing content offer a diagnostic and read-only inventory. Never erase an unknown tank, inhabited module or financial obligation. In branch mode create a new ledger namespace on rewind. Prevent receipts from one branch satisfying a request in another.

## MOD-01 · Content and tools

Start with data-only packs. Require a namespaced ID, semantic version, dependencies, declared license and source for each asset, compatible schema range and bounded data. Resolve dependencies in stable order. Reject duplicate IDs, path traversal, cycles, unbounded sizes, invalid coefficients and executable imports. Display the failing file and field. Keep save compatibility tied to the resolved pack set.

Provide validators for units, attachment frames, mass properties, material references and mission predicates. A preview should instantiate one selected part in isolation. Keep localization keys separate from IDs and provide fallbacks. Treat native extensions as separately installed trusted code. No save or shared blueprint may load code automatically.

## ARCH-04 · Determinism boundary

Target repeatable command and receipt ordering on the pinned build. Store numerical tolerances per observable across hardware. Compare continuous trajectories with tolerances, and compare inventory, tick, identity and receipts exactly. Measure the first divergence before changing thresholds. Parallelize read-only sampling and per-vessel predictions. Merge by stable ID on a single commit thread. A job completing early cannot change event order.
