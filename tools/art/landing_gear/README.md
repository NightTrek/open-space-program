# Swift nose gear · M57-16

An isolated working model of the gear at Swift’s forward mount. **The folded wheel intersects the stock cockpit.** The dashed box in view 4 shows the open bay this concept would need. The viewer changes no aircraft, controls, saves or catalogue entries.

![Unloaded nose gear with trunnion, wiper seal, orange torque links and removable axle labelled](views/deployed.png)

## Try it

Run from the repository root with Godot 4.7.2 stable. The viewer opens at 1280 × 800. The second command writes seven native PNGs to a fresh directory outside the project, then exits. Both need a display.

```sh
godot --path . -s tools/art/landing_gear/viewer.gd
out=$(mktemp -d)
godot --path . -s tools/art/landing_gear/viewer.gd -- --dump "$out"
```

| Key | Still | What to look for |
| --- | --- | --- |
| 1 | [Deployed](views/deployed.png) | Trace the seal, torque links and removable axle cartridge to the trunnion. |
| 2 | [Loaded](views/loaded.png) | At 80 mm compression and +12° steering, follow the gold reaction path up one fork rib. The scissors spread as the polished tube slides in. |
| 3 | [Sweep](views/sweep.png) | Halfway through the aft fold, the wheel centre follows the dashed 790 mm arc. The paired jacks shorten. |
| 4 | [Stowed](views/stowed.png) | Compare the tucked tyre and projecting links against the proposed bay. |
| 5, 6 | [Port](views/port.png), [starboard](views/starboard.png) | Viewed from aft, the gold rolling vector swings left at −24° and right at +24°. The dashed line points ahead. |
| 7 | [Close](views/close.png) | Inspect the neutral axle keeper, brake pack and hinge heads without labels. |

**Space** runs or stops a 12 s demonstration. It unloads and centres the wheel before folding. **↑ ↓** change compression by 10 mm and **← →** change steering by 2°. Drag to orbit, scroll to zoom, double-click to reset the view. **H** toggles labels. **Esc** exits.

## Interface and mechanism

The [Swift example](../../../core/drafting/library.gd) uses [Swift main gear](../../../core/parts/reference.gd) at all three stations. The [stock skin](../../../client/studios/airframe.gd) measures 360 × 550 × 1100 mm in body order, starboard, forward, up. The wheel radius is 250 mm. Each part is 38 kg with a single local contact at (0, 0, −0.55) m. On the resolved aircraft, #15 sits at (0, −0.45, −1.35) m on the cockpit. Its contact is (0, −0.45, −1.90) m. The two mains contact at (±1.40, −3.67, −1.90) m.

Here one Godot unit is one metre. The proposed pivot lies 490 mm above the gear origin. A point (x, y, z) relative to this pivot maps to local body (x, −z, y + 0.490). The axle drops 790 mm at full extension. Positive steering rotates the rolling direction toward +X. Two 150 mm torque links share a moving knee and keep the sliding fork aligned with the steering collar. The ground reaction runs through tyre, axle, fork, piston and barrel to the trunnion. The links carry steering torque.

The contrasting keeper slots and hex heads give a service robot visible tool targets. In the concept a supported, depressurised leg allows the brake line to be disconnected, the orange caliper removed and the axle drawn sideways. Short crank pins leave the piston bore open. The viewer shows the assembled state. Hose flex, steering drive internals, locks, door clearance, structural reinforcement and service tool reach remain unresolved.

### What the simulation supplies

The [undercarriage factory](../../../core/parts/factory.gd) supplies 160 mm travel, rating 1175 kg, spring stiffness 137695.3125 N/m and damping about 17299 N·s/m. The readout multiplies compression by stiffness. Half stroke gives 11.02 kN. This is a static estimate for one leg. [Support](../../../core/rigid/support.gd) handles the entire secured aircraft.

In flight, [contact](../../../core/rigid/contact.gd) omits gear points only at gear zero. A half command still gives the deployed clearance. [Contact rows](../../../core/rigid/contact_rows.gd) use the fitted forward axis, solve a unilateral sprung normal and apply rolling-to-braked friction (0.018 to 0.68) and lateral friction (0.93). Excess penetration beyond travel is corrected geometrically. The hinge, steering throw, linkage proportions, bay, unloaded fold sequence, timing and finishes are study choices. No new flight limits are proposed.

## Repeat the checks

```sh
python3 tools/verify.py --suite aeronautics --phase-timeout 0
godot --headless --path . -s tools/art/landing_gear/check.gd
godot --headless --path . -s tools/art/landing_gear/viewer.gd -- --smoke
```

The same 103 aeronautics cases gave identical readings before and after this study on base `9aa3feb`. The viewer smoke check sends key and mouse events for the seven views, stroke, steering, captions, orbit, zoom and motion. It prints `VIEWER ok` on success.

The 470 geometry checks include the stock fit and measurements of the actual meshes. They sample 17 stroke positions at each of −24°, 0° and +24°, then 46 centred, unloaded folds at 2° intervals. The unmodified Swift contact points agree with the deployed sole. Dimensions below use viewer order, width × height × fore-aft.

| Sample | Observation |
| --- | --- |
| Travel and steering | 360 × 1098 × 510 mm. Minimum tyre side and crown gaps are 18 and 19 mm. The seal clears the collar by 15.5 mm and the piston clears the pivot by 15 mm. |
| Retraction | 360 × 1290 × 1290 mm swept. Folded size 360 × 500 × 1141 mm fits the separate 380 × 560 × 1360 mm pocket, open below during rotation. |
| Jack | Pin span contracts from 262.37 to 159.81 mm. Minimum rod engagement is 11.63 mm. The smaller end clearance is 2.81 mm. |

These are sampled bounds and specific joint checks. They cannot certify continuous clearance, load capacity or manufacturability. Three independent challenges deliberately exit **1** on this revision.

```sh
godot --headless --path . -s tools/art/landing_gear/check.gd -- --reverse
godot --headless --path . -s tools/art/landing_gear/check.gd -- --jam
godot --headless --path . -s tools/art/landing_gear/check.gd -- --uncut
```

* **First failure** · `steer.signed` expected +24° and observed −24° when the steering input was reversed. The check derives rolling direction from the transformed axle.
* **Obstructed bay** · `fold.crossbar` first finds a tyre vertex inside a temporary transverse rib at 54°. Both endpoints clear. A vertex sample can miss a thin obstruction between samples.
* **Original skin** · `fold.uncut` requires the stock cockpit to clear the wheel. A stowed sidewall edge crosses an actual cockpit triangle near (0.087, −1.06343, −0.77054) m in body coordinates. The normal run reports that conflict separately from the open-bay checks.

![Folded assembly at 90 degrees with the dashed outline of the proposed clear bay, 380 by 560 by 1360 mm](views/stowed.png)

All seven stills are unedited native captures from this viewer using Godot 4.7.2 stable and the Compatibility renderer.

The [FAA airframe handbook](https://www.faa.gov/regulations_policies/handbooks_manuals/aviation), chapter 13, provides background on shock struts, torque links and retraction. The procedural geometry, markings, materials and diagrams here are original work under the [repository licence](../../../LICENSE). Text uses Godot’s fallback font. No external artwork is bundled.
