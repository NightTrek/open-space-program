# 10 · Test strategy and release gates

## Sandbox entry and checkpoints

The player launch path begins with the configured project scene. Run `python3 tools/check.py --suite sandbox_day` with and without `--rendered`. Its four processes build from a blank bench, relaunch after saving a design, switch focus to discarded hardware, complete orbital insertion, put an aircraft in the air and recover a damaged checkpoint. The control journey verifies timing and measured apsides. The production `--self-test` clicks through the installed app using a disposable workshop.

Older program and trainer journeys explicitly boot their own source scenes. Their success is independent of the sandbox. The [desktop checker](desktop.md) also tests loading the sandbox scene directly from each packaged game without the source tree.


See [journey declarations](proposals/suites.md) for standalone tests, multi-session profiles, sharding, combining reports and image evidence. Use `python3 tools/check.py --list-suites` for current coverage. The historical totals below describe the named milestones. The small tool tests include independent-clone races, untrusted PR input, architecture examples, synthetic task graphs and failures in evidence handling. Run `python3 tools/bench_work.py` separately to measure planner and claim index costs. No timing threshold is enforced by that exercise.

**Start with the headless baseline.** Run `python3 tools/verify.py` from a clean checkout using standard Godot 4.7.2 stable on PATH or set GODOT to its full path. The Python harness requires only the standard library. The verified environment is Linux. Inspect the console for the task graph and selected tool tests, and `reports/checks.json` for the Godot results. A zero exit is required.

**Complete end-to-end verification** also includes rendered journeys, image evidence and the production self-test in a fresh program. The [hosted workflow](../.github/workflows/check.yml) specifies the commands. The optional [contributor guide](developer-experience.md) explains the Python sweep, focused reproductions, formal checks and a local full run with per-attempt receipts. A passing proof covers its model and assumptions. A focused check covers its selected journey. Record both alongside the integrated test results.

## Parallel local runs

On a machine with spare cores use `python3 tools/verify.py --jobs 2 --phase-timeout 0`. Keep the normal watchdog if it suits the machine. Each save journey remains in order. Other journeys can run alongside it. Add `--rendered` for screenshots on a display. Give concurrent invocations their own `--report` paths.

For a repeat run, `--timings reports/checks.json` can start longer journeys earlier. Match the report to the engine, registry and display mode. Only durations guide submission. Every selected phase runs again. See [parallel checks](proposals/runner-performance.md) for a measured example, fallback behavior, shader caching and the limits of process isolation.

## M1 integration gate

The original 227 M0 assertions still run. Added suites cover 52 motion, 66 capture, 36 instrument and one compound berth geometry check. Five integrated phases add 54 assertions, including a missed approach, a fresh process for lock and payment, reopening the receipt, a direct approach with invalid saves, and a guided flight with keyboard confirmation and a training reset. Each process boots the production scene for its UI journey. Only the test save slot is redirected. The rendered option adds three frame captures and independently recalculates the nearest-rank percentiles from the berth smoke test. These are viewport events in the Godot runtime. Platform input drivers, exported builds and actual gamepad hardware still require separate release tests.

## QA-01 · Original M0 baseline

The baseline has **202 algorithm and mission checks plus 25 headless UI checks**. These are assertions, including a sweep of 100 orbits. They are not 227 separate user stories. A fresh temporary user directory isolates each suite run. Five Godot processes execute the following phases.

1. **Unit.** Check two burns, time of flight, phase, bad orbits and angular momentum at both ends of a range of transfers. Try wrong commands at every phase, compare resource totals, replay every valid prefix and reject invalid journals.
2. **Depart.** Start the production scene. Click Restore without a save. Using viewport mouse events, load, launch and save. Verify the prompt and the checkpoint acknowledgement.
3. **Arrive.** In another process restore, coast, match, dock and deliver. Verify elapsed time, propellant, no early payment, delivered mass, revenue and a successful overwrite.
4. **Receipt.** Launch again, restore the receipt and begin a clean flight. Verify the stored payout and reset state.
5. **Corrupt.** Attempt to replace a live flight with malformed data, oversized data and a syntactically valid but illegal command order. Check that the warning appears and the active state survives each attempt.

The harness fails on bad exit status, engine errors, missing completion counts, missing minimum counts, duplicate IDs within a phase and failed assertions. Each case records phase, ID, actual, expected, tolerance and result. A test run also records a timing sample for 31 batches of 1,000 transfer calculations. This is diagnostic only. It cannot certify frame rate, graphics or performance at scale.

A local negative control changed a payment from 600 to 1,200 credits in a disposable copy. INV-02.money.6, UI.payment and the restored receipt failed. Preserve a reason to trust each important gate by periodically introducing a controlled fault in an isolated checkout and verifying the expected failure.

## QA-02 · Evidence required as the game grows

**Numerical tests.** Derive expected results separately from implementation. Use closed-form fixtures for constant acceleration, impulse, energy and momentum. For drag, heating or changing mass, compare against a smaller-step reference and measure convergence. Always check dimensions, sign, zero and nonfinite values. Never compare a function to itself via a second wrapper.

**Stateful tests.** Generate seeded sequences of build, split, rejoin, save, transfer, time jump, cancel and retry operations. After each event validate unique identities, nonnegative inventory, bounded capacity, single crew location and balanced accounting. On failure shrink to a short replay and retain the original seed. Compare focused, sleeping and accelerated execution.

**Integration tests.** Every producer and consumer shares one versioned fixture. Check both rejection and success. Run cross-version restores against committed prior saves. Simulate interrupted writes, invalid levels of detail, out-of-order jobs and two commands competing for the last unit. Each defect gets a regression test at the cheapest layer that exposes it and a journey test when player-visible state crosses modules.

**Rendered tests.** Launch a release build on a graphics runner. Replay timestamped keyboard, controller and pointer input through the platform window. Capture frames at fixed simulation ticks and inspect contrast, occlusion, focus, clipping and collision alignment. Keep approved baselines by renderer. Use masks only for documented nondeterministic regions. A human must approve visual changes and validate physical controller feel. Headless checks do not cover those risks.

## QA-03 · Required journeys beyond M0

- **E1 / M1.** Start 1 km away, close too fast, see a braking warning, retreat and retry. Hold the final approach inside tolerance, save on tick 239 of capture, reload and lock exactly once. Abort on the same tick in a second branch. Check that no money moves before delivery.
- **E2 / M2.** Build a mirrored carrier, undo an asymmetric change, close and reopen the yard, launch and separate in atmosphere. Switch to a returning booster and then back to the tug. Recover the booster, deliver and verify both branches of the original manifest.
- **E3 / M2.** Fly an aircraft off the deck, stall, recover, divert and land. Repeat with failed power and a water recovery. Verify lost hardware and recovered cargo separately.
- **E4 / M3.** Survey Skein, plan a transfer, cross the primary boundary, enter eclipse and restore a delayed command link. Land, walk, drive, sample, rescue and return. Verify that a second expedition sees the first expedition's equipment.
- **E5 / M4.** Run two competing orders, a missed departure, a partial delivery and expiry. Crash the process before and after each commit, redeliver the same command and compare balances. Repeat under high time acceleration for 30 days.
- **E6 / release.** Load a previous public campaign without a required content pack, recover without data loss, install the right pack, migrate a copy and continue the flight. Exercise keyboard-only input, large text, reduced movement and a long translated label.

## QA-04 · Merge and release policy

On every proposed change run the offline suite and relevant new cases. On the combined integration commit rerun the full suite from a fresh checkout. Record build ID, engine revision, content set, seed, scenario, input trace, platform and first divergence. Report a blocked hardware test as unrun. Do not retry until green or count a quarantined failure as a pass.

Before release, require an exported build, a clean-install smoke test, every applicable journey, compatibility evidence and the performance captures in ENG-02. Stop on lost saves, duplicated stock, invalid money, irrecoverable control loss, an unexplained simulation divergence or a reproducible crash. A waiver for a cosmetic issue needs impact, owner, expiry and a verified workaround. Publish unresolved limitations with the build.

## Current execution evidence

The engineering prototype exercises parts of E2, E4 and E5 plus the trainer. The journeys above describe intended coverage. They do not certify a whole milestone, release or hardware target.

| Path | Observable evidence | Beyond current coverage |
| --- | --- | --- |
| Funded flight | Five launches of the application edit and order hardware, collect and crew it, book two jobs, save an armed release, fire and follow the parts, return to the ocean and inspect a receipt | Revenue from resale or reuse of separate stages |
| Hardware release | Real ray selection, reversible placement, centre of mass, inertial loads, momentum, linked release, coast through a reload and distinct soft and hard touchdowns | Flexible joints and material fracture |
| Training | Real input in the production scene, restart, missed approach, retreat, tick 239 restore, capture and a single payment | Freely moving two-vessel contact |
| Shipyard | Live controls, switching parts, stage order, calculations, undo, redo frozen flight copies, 3D selection by ray cast and a saved custom build through launch and return | Mirror groups and arbitrary surface attachments |
| Flight | Two designs, mass and fuel, fractional depletion, pressure, elliptic, parabolic and hyperbolic coasts, radial entry, return, impact and canopy | Independent booster recovery and thermal damage |
| Airfield | Controlled stall and recovery, sea landing, diversion, deck restraint, fuel use, partial payments and rescue tender custody | Gust coupling to a moving ocean and service wear |
| Mixed fleet | Five fresh game processes, overlapping rocket and floatplane journeys, interruptible jumps, through-flight restore, later sale and relaunch from water | Long-running delegated services and independent weather forecasts |
| Power and radio | Eclipse charge, load order, link geometry, interrupted packets, actual survey origin, delayed delivery and save migration | Electrical hardware wiring and physical comms antennas |
| Program | Three processes sharing a test slot, map, stage log, clock, multi-ship focus, draft copies, malformed archives and backup preservation | Device loss during rename and long campaign migration |
| Maneuvers | Burn edits, coast and fuel prediction, manual override, restart during a sequence, arrival error and missed encounters | Out-of-plane transfers and multi-body flight |
| Approach | Rotating-frame guidance, two-body contact, manual recovery, last-tick abort, coupled motion, release and serialized joint poses | Multiple physical fixtures, free attitude control and hull contact away from the port |
| Freight | Five game processes from deck preparation through a partial payment and return, target mass, escrow, saved receipts and v1 import | Closed build economy and a full 30-day interruption matrix |
| Market | Competing orders, reservations, workshop production, expiry, replay and journal validation | Persistent factory construction |
| Operating shift | Five separate game processes reserve a seat, rescue a pilot, publish a prediction, start an air service, save midflight, get paid, recharge, fly, measure wind and restore the records in orbit | Timetable congestion across settlements |
| People and mass | Aircraft, carriers, an orbital tether, gear and landing parties with and without a pallet. Thrust prediction and cargo deliveries reflect actual load | Long-term health and station rotation |
| Research | Instrument readiness, radio queues, citations and returned samples. Forecast and trial retain their own measurements | Calibration against expanded atmospheric weather |
| Archived mission | A real v4 ascent and island crossing loaded from a committed fixture. New-format resave, receipt, delivery, backup, missing fields and cross-version forgery checks | Migration of third-party extensions |
| Routes | Powered descent and ascent, frame changes, forecast vs actual arrival, remote parking, cancellations and multi-flight mass | Inclined orbits, close traffic, planetary rotation and finite interbody burns |
| Expedition | Nine production processes transfer cargo, save and restore in transit and on foot, return 2 kg of samples, revisit abandoned gear and trade on Orra | Other landing sites, crew rescue and persistent bases |
| Shared site | Concurrent traverses, unique cores, interrupted pickup, deposited equipment, damaged archive rejection and preservation of the live program | Salvage and operation of another crew's equipment |
| Observation window | Thirteen rendered views, coverage, light, shade, terrain detail, restored camera target and live lander separation | Instrument calibration and hardware performance |
| Rendering | Procedural scenes and actual cockpit journey screenshots, paint on the hull and visible log fields | Reference hardware timing and physical controller feel |
| Packaged run | `-- --self-test` clicks through launch, maneuvers, a disk-backed restore into a fresh fleet, docking, delivery, recovery, remote transfer, EVA, a saved sample, queued radio traffic, a 500 kg island shipment, checkpoint recovery and training | Full campaign completion and cross-platform hardware trials |

The check runner records case IDs and measurements in JSON. The screenshot assertions detect specific missing content. Review the rendered frames for readability, overlap and motion. The wider journey backlog stays open even when every current test passes.
