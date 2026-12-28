# Human review of constraints

The project owner requested written records and human review for every new constraint. This applies to gameplay limits, eligibility and balance rules, test gates, contributor permissions and infrastructure policies. A contributor or an agent may suggest a constraint. Only a human reviewer can approve it. A green build or an agent's review is not approval.

## How to propose a change

Describe the proposed rule in a file under [proposals](proposals/) or here. Give the player or contributor impact, supporting evidence, alternatives including leaving the system unrestricted, and a way to undo the decision. Include the linked change and a test or observation that would distinguish the outcomes. Mark the decision pending. Keep the proposed restriction inactive until a human records approval. Link the review, name the human reviewer and state the agreed scope and decision. Retain the record if the decision is later reversed.

Physical measurements, illustrative example missions, adjustable starting values and observations are not blanket limits. Record provisional assumptions with their source and units. Do not silently turn a convenience preset or benchmark target into a rule for every player.

## Record at handoff

The original training examples use a 120 Hz clock, a 0.1 m/s² demonstration thruster and a two-second capture dwell with the alignment envelope described in NAV-04. First Freight is a fixed educational contract. These inherited values describe the examples. They do not establish restrictions on future vehicles, worlds or tasks.

The game previously stopped a training flight after 256 commands or 180,000 ticks and rejected files larger than 4,096 bytes. These limits were introduced to bound replay costs. They have been removed. The trainer batches uninterrupted travel in open space, checks contact at single-tick resolution and can restore long sessions without a prescribed flight length. File parsing still depends on available memory. Repeated entry and long coast commands remain available.

The performance numbers in ENG-02 are evaluation targets. The current benchmark is a rendering workload, not evidence for a new hardware requirement. Record physical machine results separately from software-renderer runs.

## Merge timing

On 27 December 2026 the project owner directed authorized integrators to merge pull requests as soon as CI and code review allow. [Coordination record](https://github.com/NightTrek/open-space-program/issues/29#issuecomment-8131359490) · [Workflow](agent-coordination.md#merge-ready-pull-requests-promptly)

The decision covers scheduling. The existing full end-to-end checks, review requirements, contributor permissions and human approval of new constraints remain in force. It grants no additional permission to a reviewer. The owner can revise this guidance here and in the contributor contract without changing CI.

## Open design records

Each record describes a working example or an optional aid. No proposed restriction in this table has human approval. Test results are evidence for discussion.

| Change | Record | Human decision |
| --- | --- | --- |
| Optional reviewer roles, work packets, fresh evidence, checks, claim rehearsal and CI cost experiments | [Review evidence and parallel work](proposals/review-practice.md) | Pending |
| Vehicle dynamics and contact diagnostics | [Flight](proposals/dynamics.md) | Pending |
| Editable hardware and reference designs | [Shipyard](proposals/hangar.md) | Pending |
| Camera and rendering assumptions | [Flight art](proposals/scenery.md) | Pending |
| Fleet clock, controls, archives and verification | [Program](proposals/program.md) | Pending |
| Optional local task claims | [Agent coordination](proposals/coordination.md) | Pending |
| Optional desktop builds and native checks | [Desktop](proposals/desktop.md) | Pending |
| Maneuver timing, prediction and guidance | [Navigation](proposals/navigation.md) | Pending |
| Port geometry, thrusters and soft capture | [Proximity](proposals/proximity.md) | Pending |
| Inventory, integer settlement and production examples | [Trade](proposals/trade.md) | Pending |
| Order entry and receipts | [Exchange](proposals/exchange-view.md) | Pending |
| Loom and the docking camera | [Station](proposals/station.md) | Pending |
| Fleet integration, commissioning and archive migration | [Operations](proposals/operations.md) | Pending |
| Interbody trajectories and descent guidance | [Routes](proposals/routes.md) | Pending |
| Landing, ground travel and sampling | [Surface](proposals/surface.md) | Pending |
| Exterior, cockpit and survey cameras | [Observation window](proposals/window.md) | Pending |
| Expedition inventory and shared time | [Campaign](proposals/campaign.md) | Pending |
| Escaping, near-parabolic and radial coasts | [Escape](proposals/escape.md) | Pending |
| Assembly hall, camera and structural estimates | [Assembly](proposals/bay.md) | Pending |
| Amphibious flight and physical contact | [Aircraft](proposals/aviation.md) | Pending |
| Aircraft, coast and deck rendering | [Airfield art](proposals/air-art.md) | Pending |
| Pilot controls, assistance and drills | [Flight deck](proposals/air-cockpit.md) | Pending |
| Energy, eclipse and packet delivery | [Radio](proposals/relay.md) | Pending |
| Mixed fleet, receipts and test scheduling | [Shared program](proposals/mission.md) | Pending |
| Personnel, rescue, personal supplies and equipment | [Crew](proposals/crew.md) | Pending |
| Instrument readings, publications and predictions | [Research](proposals/research.md) | Pending |
| Timetables, guidance and reservation accounting | [Supply services](proposals/service.md) | Pending |
| Shore power, crewed landing and save compatibility | [Integrated operations](proposals/services.md) | Pending |
| Radial hardware, sockets and symmetry | [Structures](proposals/structures.md) | Pending |
| Independent trajectories and separation impulses | [Recovery](proposals/separation.md) | Pending |
| Optional funding, offers and procurement | [Budget](proposals/funding.md) | Pending |
| Hardware costs and campaign evidence | [Flight accounts](proposals/agency.md) | Pending |
| Domain boundaries and measurement values | [Context map](proposals/domains.md) | Pending |
| Archive migration and application state | [Fleet restoration](proposals/restoration.md) | Pending |
| Independent verification and distributed evidence | [Journey declarations](proposals/suites.md) | Pending |
| Part data, ratings and propellant mixtures | [Catalogue](proposals/catalogue.md) | Pending |
| Rigid flight, reaction wheels, contact and thermal estimates | [Dynamics](proposals/rigid.md) | Pending |
| Responsive pattern placement, orientation and design history | [Workshop](proposals/workshop.md) | Pending |
| Assembly camera, fittings and editing guides | [Studios](proposals/studios.md) | Pending |
| Steering and cutoff examples | [Guidance](proposals/autopilot.md) | Pending |
| Atmosphere, cameras and control animation | [Exterior flight](proposals/sky.md) | Pending |
| Ballistic prediction, spatial and ground views | [Projection](proposals/projection.md) | Pending |
| Distinguishing failed reads from complete invalid saves during backup rotation | [Storage adapter](proposals/primary-read.md) | Pending |
| Independent test timeline, stage custody and saved records | [Range](proposals/flightline.md) | Pending |
| Built-in page registration and checkpoint ownership | [Workspaces](proposals/workspaces.md) | Pending |
| Sandbox entry, bay switching and checkpoints | [Sandbox](proposals/sandbox-start.md) | Pending |
| Desktop sandbox dependencies and pack inspection | [Sandbox exports](proposals/sandbox-package.md) | Pending |
| Rigid flight CPU measurements and caching | [Solver performance](proposals/solver-performance.md) | Pending |
| Three-axis maneuvers and finite transfer solutions | [Maneuvers](proposals/maneuvers.md) | Pending |
| Map gestures, vector handles and forecast display | [Burn planner](proposals/burn-desk.md) | Pending |
| Guidance handover, checkpoint compatibility and launch identity | [Guided burns](proposals/guided-burns.md) | Pending |
| Real-time playback and travel to scheduled burns | [Range controls](proposals/burn-day.md) | Pending |
| Hydrogen and methane stage examples | [Cryogenic stages](proposals/cryogenic-stages.md) | Pending |
| Separate propellants, engine response and tank routing | [Propulsion](proposals/propulsion.md) | Pending |
| Moving reference frames, launch epochs, transfer windows and orbital atlas | [Astrodynamics](proposals/astrodynamics.md) | Pending |
| Relative motion, contact, capture and release | [Berthing](proposals/berthing.md) | Pending |
| Close approach cameras, steering and instruments | [Docking controls](proposals/berthing-ui.md) | Pending |
| Coupled flights, clock and recovery | [Coupled flights](proposals/coupled-range.md) | Pending |
| Pairing and practice in the sandbox | [Docking journey](proposals/docking-day.md) | Pending |
| Body-relative tracks, clearance and optional landing rehearsals | [Surface guidance](proposals/descent.md) | Pending |
| Rehearsal of a rendezvous at an offset from a rotating collar | [Approach planning](proposals/standoff.md) | Pending |
| Optional load recording, spatial reactions and release impulses | [Attachment loads](proposals/load-paths.md) | Pending |
| Local launch bearings, finite ascent on airless bodies and the Courier test voyage | [Orbital departure](proposals/relaunch.md) | Pending |
| Gravity transitions inside a tick, ephemeris bounds and split epochs | [Moving encounters](proposals/moving-encounters.md) | Pending |
| Optional heading control, measured torque and simultaneous sightlines | [Attitude assistance](proposals/attitude.md) | Pending |
| Moving destinations, trial directions, search grids and cost ranking | [Transfer comparison](proposals/moving-transfers.md) | Pending |
| Aircraft performance estimates, runway coordinates and automatic flight tuning | [Airfield flight director](proposals/aeronautics.md) | Pending |
| Aircraft command authority, event history and active checkpoint fields | [Aircraft integration](proposals/aircraft-range.md) | Pending |
| Wind, restraint reactions and heating on a secured vehicle | [Support measurements](proposals/secured-wind.md) | Pending |
| Surface coordinates, launch epochs, landing trials and instrument time | [One rotating surface](proposals/site-time.md) | Pending |
| Assembly estimates at a chosen surface pressure and gravity | [Launch sites in the workshop](proposals/site-ui.md) | Pending |
| Launch history, catalog editions, compatibility and restoration | [Launch site and saved identity](proposals/launch-sites.md) | Pending |
| Parking escape, correction timing and independent arrival directions | [Physical interplanetary transfer](proposals/parking-transfer.md) | Pending |
| Three-burn search fields, direction labels and partial results | [Parking orbit comparison](proposals/parking-survey.md) | Pending |
| Optional measured residual corrections for the capture burn | [Rehearsed capture alternatives](proposals/capture-search.md) | Pending |
| Independent capture directories, completion diagnostics and optional timing hints | [Parallel game checks](proposals/runner-performance.md) | Pending |
| Physical launch frames, initial attitudes and resting contacts | [Pad kinematics](proposals/pad-kinematics.md) | Pending |
| Surface coordinates, compass input and polar convention | [Location editor](proposals/pad-editor.md) | Pending |
| Future placement, geographic launch history and default saves | [Geographic rollouts](proposals/pad-records.md) | Pending |
| Aircraft guidance and strip axes on the rotating body | [Runway bearing](proposals/runway-bearing.md) | Pending |
| Rocket bearing, local poles, coast plane and steering saturation | [Launch guidance](proposals/rocket-pad.md) | Pending |
| Launch facilities, visual frames and runway markings | [Launch hardware](proposals/pad-hardware.md) | Pending |
| Shared scene handoff and visual epoch for facilities | [Near-scene host](proposals/launch-scenery-bridge.md) | Pending |
| Reference epochs, system editions and translation providers | [Navigation frames](proposals/navigation-frames.md) | Pending |
| Display order, body labels and suggested destinations | [Body targets](proposals/destinations.md) | Pending |
| Current gravity source, release ancestry and fractional clock readings | [Flight frames](proposals/flight-frames.md) | Pending |
| Relative states, turn bracketing and motion envelopes | [Relative motion](proposals/relative-frames.md) | Pending |
| Physical events, resolved passes and uncertainty | [Pass reports](proposals/pass-report.md) | Pending |
| Interactive range analysis, precision suggestions and pin timing | [Pass chart](proposals/pass-view.md) | Pending |
| Archived branches, local coordinates, link identity and older saved designs | [Reusable assemblies](proposals/subassemblies.md) | Pending |
| Library selection, search, ports and removal review | [Assembly collection](proposals/assembly-shelf.md) | Pending |
| Mounting, stage retention, large previews, dialog input and cancellation | [Assembly fitting](proposals/assembly-fit.md) | Pending |
| Reusing body-frame inertia, contact reads and force calculations within a solved step | [Flight measurement](proposals/rigid-profile.md) | Pending |
| Planning projections, feed resolution and stage traversal in large designs | [Workshop measurement](proposals/planning-profile.md) | Pending |
| Differential gravity, moving spherical sources, surface events and numerical error estimates | [Restricted coast](proposals/restricted-coast.md) | Pending |
| Selection of starting states, source identity, frame translation and comparison with finite burns | [Forecast comparison](proposals/coast-comparison.md) | Pending |
| Study controls, numeric edits, plotted precision, cancellation and stated limits of the model | [Gravity instrument](proposals/perturbation.md) | Pending |
| Trial selection, first-pass measurement, contact handling and the uncertainty of an aimed coast | [Flyby search](proposals/coast-aim.md) | Pending |
| Velocity controls, trial plot, cancellation and preview of one measured flyby | [Flyby instrument](proposals/perturbation-aim.md) | Pending |
| Round-face exposure, preserved shielding arithmetic and child indexing during staging | [Flight geometry for saved assemblies](proposals/assembly-exposure.md) | Pending |
| Epoch of the recent trail, body-specific terrain rotation, transfer focus and isolated flights | [Atlas clocks and map frames](proposals/atlas-reference.md) | Pending |
| Ordered contact rows and reuse of identical motor performance during a single demand calculation | [Active flight measurements](proposals/live-solver.md) | Pending |
| Flight centre navigation, focus, pause behavior and preview lifetime | [Choosing a bay or a live vehicle](proposals/flight-centre.md) | Pending |
| Temporary surface marks, observation frame, pilot controls and the instrument display | [Oriel and the rotating surface](proposals/home-bearing.md) | Pending |
| Advisory conversation links, test timing estimates and optional model comparisons | [Whole journeys and evidence](proposals/journey-evidence.md) | Pending |
| Public coordination, trust boundaries, release priorities and optional proof experiments | [Message board and verification](proposals/board.md) | Pending for added policy |
| Recommendations for parallel work across local claims and public PRs | [Independent starts](proposals/parallel-starts.md) | Pending |
| Optional receipts for repeated task names and a compatible SQLite trigger update | [Guarded acquisitions](proposals/claim-generations.md) | Pending |
| Model assumptions, finite schedules and exact-real metering claims | [Verification catalogue](../verification/README.md) | Pending |
