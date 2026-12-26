# 08 · Engine decision, performance and visual quality

**Use Godot 4.7.2 stable for the first prototype. Keep the production decision open until a rendered stress test passes.** The current repository proves the local test loop and a small orbital calculation. No representative GPU benchmark or comparison with another engine has been run.

## ENG-01 · How to choose

Godot gives the project a headless command line, an inspectable engine and a route to native modules through GDExtension. Its availability here allowed the prototype to run immediately. Use ordinary GDScript for presentation and early mechanics. Prefer a small native simulation library behind a batch interface if profiling shows work per entity or allocation pressure dominates. Keep engine patches exceptional, documented and reproducible.

Unreal is the alternative to test if high-detail terrain, shadows or large scene rendering prove too costly to build in Godot. Recreate the same camera path, meshes, lighting, target hardware and state stream. Include shader build time, binary size, source access terms and contributor setup time. Unity is another candidate if a C# and data-oriented implementation materially reduces simulation or authoring cost. Check current distribution and automation terms before choosing either. Engine licensing is only a constraint where it affects the ability to share and build the game.

Retain Godot if the representative scene meets the budgets with maintainable code. If a target fails twice after profiler-guided fixes, isolate whether the bottleneck is game code, data layout, driver, art or renderer. Compare alternatives on the failing workload before committing to a port. A faster isolated orbit function does not settle a graphics decision.

References for evaluation include [Godot large world coordinates](https://docs.godotengine.org/en/stable/tutorials/physics/large_world_coordinates.html), [GDExtension](https://docs.godotengine.org/en/stable/tutorials/scripting/gdextension/what_is_gdextension.html), [Godot licensing](https://godotengine.org/license/), [Unreal licensing](https://www.unrealengine.com/license) and [Unity terms](https://unity.com/legal). Preserve engine notices when distributing builds.

## ENG-02 · Proposed measurement contract

Choose a physical reference PC and freeze its CPU, GPU, RAM, driver, operating system, display mode and power profile with the first baseline. Start with a six-core desktop, 16 GB RAM and a discrete 8 GB GPU. Record actual model numbers in results. Measure a release export at native 1920 × 1080 with vertical sync and dynamic resolution off. Log resolution scaling separately. Test cold launch and a warm 30-second pass followed by three 180-second captures. Keep frame samples, percentiles and worst spikes.

- Target 60 frames/s on high quality. Require 95th percentile frame time ≤16.67 ms and 99th ≤25 ms. Investigate every steady-state frame above 50 ms. Declare loading screens separately.
- Aim for GPU ≤13 ms and CPU main thread ≤10 ms at the 95th percentile when overlapped. Within that CPU budget, target ≤4 ms total simulation per displayed frame at normal speed and two active physics ticks. Measure job waits and synchronization explicitly.
- Target peak process memory below 8 GiB and graphics allocations below 6 GiB. Cycle between map and flight 100 times after warmup. Investigate retained growth above 2% and any monotonic resource leak.
- Aim for a response to control input within two displayed frames at normal speed. When quality must fall, reduce reflections, distant clutter, volumetric samples and shadow reach before losing instruments, contact prediction or simulation ticks.

## ENG-03 · Workloads

**Deck.** Rise through low clouds from a reflective ocean with a 250-part launcher, four visible plumes and two separating boosters. Track particle overdraw, streaming latency and structural solve cost. Cut the camera back to the deck as a stage returns.

**Berth.** Approach a 750-part station with a 100-part tug, eight nearby vehicles, lit interiors behind windows, solar arrays and rotating equipment. Rebase coordinates during the approach. Require less than 1 mm artificial relative displacement and no false contacts. Log draw calls, active joints and physics island time.

**System.** Jump 30 simulated days with 10,000 quiet vessels, 100 ports and a fixed ledger workload. First target is under 10 seconds on the reference CPU without skipping decisions. Compare against an independently computed small-world schedule. Report event counts and time by subsystem.

**Failure.** Separate 200 pieces in one frame beside a station. Keep crew and high-risk debris interactive. Pool effects, group distant static geometry and move safe fragments to analytic paths. Publish a distinct overload result. Never hide a missed collision by deleting authoritative entities.

## ART-01 · An industrial ocean civilization

For [the sandbox](roadmap.md), the cooperative consists of robots. Give each pilot a real job, a distinct silhouette and a working instrument. Show where a sensor points, how its mount moves and what it measures. Shape the controls around the player's next operation. Use original menus, type, icons, geometry and markings. Cite engineering references and document the rights to each shipped asset.

Design vehicles like serviceable marine equipment. Use broad ceramic heat panels, dark folding trusses, replaceable clamp rails and bright woven cargo straps. A ship's loaded form should visibly differ from its empty one. The architecture of Loom uses a long open spine and offset radiator sails. Reserve warm work lights for pressurized access and cool edge lights for structure. Let a player identify a hatch, a fluid coupling and a lifting point from silhouette and marking.

Use physically based materials with roughness, normal detail and consistent real-world scale. Build texture atlases for repeated fittings. Author silhouettes for distant levels of detail. Fade from local lighting to scaled planetary geometry with a shared sun direction and atmosphere profile. Test terminator crossings, eclipses, glints, bright exhaust against night terrain and the transition from sea-level haze to black sky. Lock instrument exposure separately from scene exposure.

Inside a cabin, transmit engine vibration through the hull and change pitch with load. Outside in vacuum, default to quiet with optional instrument sonification. Represent urgent sounds with captions and directional markers. Offer reduced flash, shake, motion blur and camera inertia. Preserve a clear horizon and readable docking lights at the lowest setting.

## UI-01 · Operating under pressure

The primary flight view prioritizes reference frame, speed, altitude or range, commanded versus delivered thrust, attitude error and the next critical time. On approach switch to port-relative closure and lateral drift with an explicit frame change. Separate planned, predicted and measured values by label and line style. Use shapes as well as color for safe, warning and blocked states.

Allow full rebinding, dead zones, hold or toggle alternatives, numeric manoeuvre entry and adjustable text. Verify 1280 × 720, ultrawide and 200% UI scale with long localized strings. Require keyboard access to launch, pause, abort, save and recovery. Capture approved views at fixed times with deterministic exposure. Pair image comparisons with semantic checks for clipped labels, focus order and instrument values. The M0 schematic is a functional test client and does not establish the final art standard.
