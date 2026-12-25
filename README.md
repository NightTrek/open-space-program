# Open Space Program

[![Flight checks](https://github.com/NightTrek/open-space-program/actions/workflows/check.yml/badge.svg)](https://github.com/NightTrek/open-space-program/actions/workflows/check.yml)

**Open Orbit** is an original space engineering and logistics game in Godot 4. Design a carrier, lift off from an ocean platform on Vela, take over guidance and bring a capsule home. Plan a rendezvous, fly the final approach and transfer cargo to Loom. Land on Skein, collect cores or ship goods to Orra. Assign a crew, test a forecast and schedule deliveries between the islands. Your aircraft, orbital lab and warehouses share a clock. The longer-term goal is to sustain settlements across planets.

![Kestrel in a 150 km orbit over Vela, captured from the running game](docs/assets/orbit.png)

## Design and test a vehicle

Choose **Vertical bay** to assemble a launcher or **Aircraft bay** to build a jet. Both offer 460 original parts across 19 categories. Drag a part onto a connector, change the fill or the firing order, then **Roll out**. Fly the design manually or ask the launch computer to guide a rocket to orbit.

![Swift in the aircraft bay, with searchable parts and a 3D assembly view](docs/assets/engineering_hangar.png)

The [workshop flight guide](docs/13-engineering.md) covers construction from a blank bench, a guided orbital flight, a jet takeoff and recovery of saved designs. The engineering range integrates six degrees of freedom. Its controls, clock and save are separate from the freight campaign below.

## First campaign flight

For a packaged game, see [desktop preview builds and downloads](docs/desktop.md). Linux and Windows use x86-64. The macOS app includes Intel and Apple Silicon binaries. The previews have no verified publisher signature.

To run the source, install the standard [Godot 4.7.2 stable](https://godotengine.org/download/archive/) build. Launch with `godot --path .` or open `project.godot` in the editor and run the main scene. The desktop sandbox starts with a two-stage Kestrel. No server, editor plugin or external data is needed.

1. Choose **Shipyard**. In the 3D assembly bay, click a stage to change its tank or engine. Choose **Full bay** to walk around it. Compare the **Mass** and **Loads** overlays. Compare thrust to weight and ideal velocity change. Undo any changes to try a proven design first. **Petrel** adds a third stage and a heavier payload.
2. Choose **Launch**. Guidance climbs and circularizes at 150 km by default. Change the target in kilometres or take manual control. Drag and scroll around the vehicle to inspect it. Double-click to reset the camera.
3. Choose **+ 500 seconds** to reach orbit with the example design. The simulator pauses after a jump. **Map** shows the two-body coast and other vessels. Choose **Save**, close the game and use **Restore** to resume from disk.
4. In **Flight**, choose **Return**, then **+ 4000 seconds**. Watch the descent at a slower rate by selecting **10×** instead. **Log** shows separation times, deployment, contact speed and the mass ledger. Copy any flight back into the yard without modifying the original.
5. Launch a second ship. Choose a vessel on the **Program** page to switch. **Load previous save** recovers the backup of the last valid checkpoint. Training has its own independent checkpoint.

| In campaign flight | Action |
| --- | --- |
| Space | Pause or resume |
| W / S | Raise or lower throttle |
| A / D | Adjust pitch from local vertical |
| X / G | Cut thrust or resume launch guidance |
| M | Open the orbit map |
| Mouse wheel | Adjust camera or map zoom |

This is a pre-production build. The campaign launch vehicle follows a planar trajectory with atmospheric drag, finite thrust, manual or automatic staging, vacuum coasts, guided return and progressive canopy inflation. Released hardware has its own mass, spin and trajectory. The exterior is rendered in 3D. The launch sandbox, funded program and exchange share a save. The First Freight trainer has a separate checkpoint. See [what is tested](docs/10-verification.md) for current evidence and longer-term goals.

## Inside the assembly hall

![Walking around an assembled rocket in Vela's sea-deck hangar](docs/assets/bay-walkaround.png)

Drag to orbit the vehicle, use the wheel to zoom, and right-drag to pan. **Separate** opens up the connections for inspection. Select a component directly on the model, use the lower arrows to change it, then choose **Fit** to see how the whole design changed. **Mass** locates the wet and dry centres. **Loads** estimates the axial force on the selected interface at ignition. See the [illustrated hardware assumptions](docs/proposals/bay.md).

## Fly a funded recovery

![Linked Sprit boosters ready to separate at 80 seconds](docs/assets/staging.png)

1. Select **Shipyard → Mounts**. Fit a mirrored pair of Sprit boosters to Kestrel. Inspect the preview, choose **Attach**, close the full bay and return to **Program**. Try changing the angle, spacing or the link between the two members.
2. Open **Campaign** and choose **Open service account**. In **Procurement**, reserve the new design. The quotation includes the outboard hardware and propellant. Select **To completion → Collect ship**. The account is optional. You can fly without opening it.
3. Under **Services**, accept the orbital proving flight. Cycle to capsule recovery and choose **No deadline → Accept service**. You can assign a pilot in **Program → Crew and rescue**.
4. Launch from **Flight**, choose **Staging and recovery** and advance about 80 seconds. Select a booster, then **Linked → + Queue**. Save, restore and reopen the same panel. Select **Fire next → Track part**. Watch the release from the detached booster's camera.
5. Advance 1,000 seconds and check recovered mass. Return to flight and bring the capsule home. Inspect it under **Campaign → Accounts** and open the timeline. Compare an early release with the 80-second flight. Fuel left in the detached boosters affects touchdown speed.

![Two boosters and the lower stage recovered while the capsule continues into orbit](docs/assets/parts-recovered.png)

See the [flight notes](docs/proposals/agency.md) for the example timings, pricing, accounting and independent trajectories.

## Fly a delivery between the islands

![A Petrel floatplane banking out from Cairn on the way to Shoal](docs/assets/island_run.png)

1. Choose **Program → Aircraft → Prepare new aircraft**. The first example puts a 500 kg survey shipment on the Cairn deck. Choose **Book shipment**. Shoal reserves 1,500 credits. Use **Manage cargo** to set your own terms.
2. Select **Open cockpit → Guide**. Fly at normal speed with **Play** or enter 45 seconds and choose **Advance time**. Use **C** for the pilot's seat, chase view or exterior. Save in flight. Open **Program → Aircraft** after a restore to find the same plane.
3. Advance another 125 seconds in calm conditions. Check the deck name and stop before choosing **Deliver**. For a split payment, open **Trade** from the cockpit, enter 125 kg and deliver. The carrier earns 375 credits. Back in the cockpit, deliver the rest, choose **Return** and advance about 220 seconds.
4. To fly manually, choose **Manual**, use W/S for pitch, A/D for roll and Q/E for yaw. V diverts to the alternate deck. In **Drills**, try losing power over water and call for recovery after touchdown. The tender takes custody of the lot. The buyer's reservation is released without paying for a delivery. See [the full pilot controls](docs/proposals/air-cockpit.md).
5. Start another flight, then launch a rocket while the aircraft is still climbing. A long jump advances both and shows the active aircraft. **Pause here** or Escape leaves the fleet at an instant you can inspect and save. Guidance can tie down an aircraft at rest so it can coast with a long interplanetary flight.

## Work a shift at Cairn

![Nara holding a seat on the Petrel while still aboard Kestrel](docs/assets/transfer-ticket.png)

1. Prepare Kestrel on the deck with **Load cargo on deck**. Create a second, empty vessel in **Program → Aircraft** by selecting the empty hold before preparing the Petrel. Open **Crew and rescue**. Let Nara pick up the repair kit, board Kestrel and select Petrel as destination. **Hold seat** reserves a transfer. Save and restore, then choose **Complete**. The aircraft gains 112 kg without using any of its freight allowance.
2. Select **Start EVA** and **Call for help**. At the same port, have Elio board Kestrel and take the controls. Select Nara again and request rescue to Kestrel. Inspect both personal histories. Manual, remote and crewed flights are available throughout.
3. In **Supply services** choose **New**, select Petrel and guide both legs. Apply the route. Step to the next event and advance 45 seconds. The line holds a buyer's funds while 100 kg of filters are in transit. Save midflight, restore and advance 520 seconds. Check delivery at Shoal, the 300-credit payment and the return to Cairn. Pause the line to stop new departures.

## Test a wind forecast

![Cairn research lab comparing an airborne measurement with a prediction made on deck](docs/assets/wind-trial.png)

1. With Kestrel still on the deck, open **Program → Research lab**. Record wind twice at different times. Allow 60 seconds after each reading for the downlink. **Curate all** and publish the Cairn wind clock. Inspect its source readings and uncertainty.
2. **Jump to next lull**. If the battery is depleted, open **Relay → Shore power**. This draws real energy from the port workshop. Launch in **Flight**, return to the lab and measure wind shortly after liftoff. Allow time for transmission, curate the new reading, select **Flight through a lull** and publish the comparison.
3. Open **History** to follow a result back to its measurement. See the [lab notes](docs/proposals/research.md) for experiments in orbit, in shadow and on the surface. The [shift guide](docs/proposals/services.md) describes the shared clock, receipts, passenger mass and older saves.

## Send a measurement home

Select a spacecraft on **Program**, then open **Power and radio**. Turn its antenna off and record an observation. Advance 60 seconds. Check the queue, switch the antenna back on and follow the route as orbital motion changes visibility. A powered relay can bridge a gap. Solar input, battery storage, load order, radio settings and optional propagation delay are editable. A survey on Skein also creates a radio record. Transmitting data leaves the sample with the field team. See [power and relay assumptions](docs/proposals/relay.md).

## Deliver 200 kg to Loom

![The vehicle coupled to Loom, captured from the running game](docs/assets/docking.png)

1. Start with Kestrel. On **Program**, choose **Load cargo on deck**. On the Shipments tab, accept the 200 kg already aboard with **Accept aboard**. The buyer sets aside 600 credits. **Unload** and **Refill** let you change what the vehicle carries before flight.
2. Select **Flight → Launch**, then **+ 500 seconds**. In orbit, select **Map → Maneuvers → Plan rendezvous**. Inspect the predicted stand-off distance and propellant. You can also add your own burns using ignition delay, eastward velocity change and radial velocity change.
3. Choose **Arm sequence → Fly to last cutoff**. For a closer look, step to ignition, save and reopen the game during a burn. The live flight uses the same engine model as the preview. Neither a forecast nor a close pass completes delivery.
4. Choose **Start final approach**. Watch the closing rate and lateral drift. **+ 600 seconds** gives the example guidance time to stop and lock. You can switch to manual thrust, coast, brake and retreat instead.
5. Choose **Exchange → Deliver**. For a split delivery, enter 150 kg, deliver and look at the ledger. The buyer releases 450 credits and retains 150 in escrow. Leave the quantity blank and deliver the remaining 50 kg. Check **History** and **Log** for receipts and the net mass change.
6. In **Flight**, choose **Undock → Leave approach → Return**. Advance by 4,000 seconds and check the recovered mass. A paid delivery stays paid after saving and restoring.

The [operations notes](docs/proposals/operations.md) cover the starting inventories, the lab's mass, crash recovery and the scope of the market. The live pair solver includes rotating-frame drift and propellant use. This example models one port on the lab and coplanar motion.

## Land on Skein and bring samples home

![A survey team driving across Brine Cut on Skein with Vela above the horizon](docs/assets/brine_rover.png)

1. Select **Routes → Prepare with lander**. In **Trade**, choose **Skein** as the destination and accept the filters aboard. In **Flight**, launch, then use **+ 500 seconds** twice to reach orbit.
2. Open **Routes → Skein**. Compare the departure wait and fuel margin. Choose **Set course → Advance to midpoint**. In **Window**, drag to look around, zoom with the wheel or press **C** for the cockpit and survey scope. Return to **Routes** and advance to arrival.
3. Keep the freight on the lander. Choose **Start descent → Advance to arrival**. Guide the final 90 m or let the autopilot land using **+ 30 seconds**. In **Trade**, deliver 150 kg. The carrier earns 450 credits and the lander is 150 kg lighter.
4. Go to **Flight → Step outside**. Survey the ground, collect a core and deploy a beacon. Save while on foot. Drive the rover to the next site with **Next site → Collect core → + 30 seconds**. The first two samples weigh 2 kg together.
5. Leave the rover, then **Board lander → + 30 seconds**. Deliver the remaining 50 kg in **Trade**. In **Flight**, lift off and advance 30 seconds. On the **Routes** screen rendezvous with the carrier and advance to arrival.
6. Select **Vela → Set course → Advance to arrival**. In **Flight**, request a return and advance through splashdown. Review the log and send another ship to Brine Cut to find the equipment you left behind.

## Trade across planets

![Meridian over Orra, seen through the exterior camera](docs/assets/orra_window.png)

Select **Routes → Prepare freighter**, accept a shipment to Orra and launch as above. Pick **Orra** from Vela orbit. A crossing takes about 102 days plus the wait for alignment. The survey scope can track individual worlds while you coast. Use **Advance to arrival** to reach Orra's orbital market. Deliver there before setting a course home. Flight time advances for the entire program, including the other ships and contract deadlines.

The [campaign record](docs/proposals/campaign.md) explains the inventories, handoffs and save compatibility. The [route model](docs/proposals/routes.md) uses coplanar patched conics and impulsive interbody burns. The [surface](docs/proposals/surface.md) is a local field site. Orra currently has an abstract orbital port.

## First Freight training

Open **Training**. Load filters, burn, save and close. Reopen, enter Training, restore, coast, match, dock and hand over the cargo. A correct run delivers 200 kg, leaves 46.04 kg of propellant and earns 600 credits. Fly again starts a fresh mission. The schematic map assumes a pre-aligned, coplanar encounter.

## Fly the last kilometre

Choose **Fly final kilometre** at the start. This places a loaded tug 1,000 m out, aligned, cleared and closing at 2 m/s. Each control runs for a fixed duration, with motion paused between commands. Save and restore share a slot with First Freight.

1. Choose **Coast 465 s**, then **Brake 12 s**. Check that you reach 0.8 m/s before crossing 50 m.
2. **Coast 62.5 s** to the braking point, then **Brake 20 s**. A soft capture interrupts the pulse.
3. Choose **Hold 238 ticks**, save at 239/240 and restore. **Step 1 tick** locks the berth. Hand over the filters to get paid.
4. For a missed approach, start fresh, coast 490 s and coast another 10 s. Retreat, coast 10 s, accelerate inward for 40 s, then brake for 20 s to retry. Reset approach restarts the exercise without changing the saved checkpoint.

This is a fixed-axis training exercise with a relative-motion solver, lateral dynamics in the core and a constrained soft capture. Thruster fuel, attitude control and two-body momentum exchange during contact are outside this trainer. The trainer has no prescribed command count or flight duration.

## Work on the next milestone

Start with the [domain map](docs/12-domains.md). For example, `python3 tools/contexts.py impact core/relay/power.gd` shows which teams read power data and which tests exercise the handoff. Each feature can have a [separate assignment](docs/agent-coordination.md#plan-work-across-many-teams) and [test declaration](docs/proposals/suites.md). The game runs in one process. Its simulation, archived records and presentation can be developed and checked independently.

Read [AGENTS.md](AGENTS.md), [CONTRIBUTING.md](CONTRIBUTING.md) and [the human review record](docs/constraint-review.md). The [coordination guide](docs/agent-coordination.md) explains the task graph and optional atomic claims across linked Git worktrees. The graph exposes evidence for completed tasks and can be inspected without launching any workers.

```sh
python3 tools/tasks.py ready
python3 tools/tasks.py status --summary
python3 tools/contexts.py show flight
python3 tools/contexts.py audit
python3 tools/check.py --list-suites
python3 tools/tasks.py status --milestone M4
python3 tools/check.py --suite colonies
python3 tools/check.py --suite mission
python3 tools/verify.py
python3 tools/verify.py --rendered
godot --path . -- --self-test
```

Tests use Python 3.10+ and the standard library. If Godot is outside PATH, export GODOT as the absolute path for verification. The local baseline is Linux x86-64. Headless checks and rendered checks run in disposable user directories. The rendered variant needs a display. The self-test drives the production scene and uses a separate temporary checkpoint.

See `reports/checks.json`, `reports/rendered.json`, the [rendering workload](bench/README.md) and the [hosted checks](https://github.com/NightTrek/open-space-program/actions/workflows/check.yml). The software-rendered smoke test has no bearing on physical GPU performance.

## Design edition 0.1

- [01 · The game and its first playable mission](docs/01-vision.md)
- [02 · Shipyard, staging and launch readiness](docs/02-yard.md)
- [03 · Physics, propulsion and atmospheric flight](docs/03-flight.md)
- [04 · Orbital navigation, time and docking](docs/04-navigation.md)
- [05 · Worlds, crews and field operations](docs/05-expeditions.md)
- [06 · Campaign, research and mission control](docs/06-campaign.md)
- [07 · From cargo custody to planetary economies](docs/07-commerce.md)
- [08 · Engine decision, performance and visual quality](docs/08-engine.md)
- [09 · Simulation architecture, saves and modding](docs/09-architecture.md)
- [10 · Test strategy and release gates](docs/10-verification.md)
- [11 · Parallel development and project governance](docs/11-contributors.md)
- [12 · Domain ownership, public interfaces and change impact](docs/12-domains.md)
- [13 · Build a rocket, then fly a research jet](docs/13-engineering.md)

## License and provenance

[MIT + NO CLAUDE 1.0](LICENSE), SPDX identifier `LicenseRef-MITNC-1.0`, is a source-available license with exclusions broader than training. It is neither standard MIT nor OSI open source. The [frozen template](https://github.com/the-shop/mitnc/blob/main/versions/MITNC-1.0/LICENSE) has Git blob ID 52c7eee9b8e8f71d992f3824ba33809580a2261d before substitution of the project copyright holder.

This edition was generated with OpenAI Codex under user direction. The client builds its own geometry, terrain backdrops, effects and diagrams from code and uses the engine fallback font. The preview above is an in-game screenshot. No engine binary, external game content or third-party artwork is included. Distributors of exported builds must also include [Godot and third-party notices](https://godotengine.org/license/).
