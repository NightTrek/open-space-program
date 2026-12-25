# 02 · Shipyard, staging and launch readiness

**M2 outcome.** A player can build two vehicles that carry the same payload, explain their different handling and recover a useful section of one. The editor and flight must use the same mass, thrust, resource and attachment calculations.

## YARD-01 · Design records

A blueprint is a versioned design. A built craft is an instance with serial numbers, wear, remaining fuel and a manifest. Editing a saved blueprint creates a revision and never changes a vessel in flight. Record the content pack versions, local part IDs, transforms, attachment edges, routing rules, action sets, stage sequence, crew seats, cargo locations and a thumbnail recipe. Use stable IDs independent of list order.

Every part definition supplies its namespace and revision, dry mass in kg, inertia tensor in kg m² about its own centre, collision shape, attachment frames, temperature limits, cost, service tags and reference to art. Add capability records only when applicable. An engine includes a thrust curve, exhaust performance by pressure, allowed propellant ratios, throttle bounds, ignition count, spool time and gimbal limits. A tank has capacity by volume, compatible contents, insulation and ports.

Start the content set with a command unit, remote controller, pressure vessel, liquid engine, small attitude thruster, battery, solar wing, docking ring, load rack, separation collar, landing leg, flotation bag, canopy, heat shield, antenna and survey camera. Expand with aircraft controls, electric wheels, pump, drill, radiator, winch, hinge, habitat and service arm when their test scenarios exist. One new variant must introduce a decision about reliability, mass, power, cost or geometry.

## YARD-02 · Construction interactions

- Choose a launch deck, runway or orbital berth. Set a reference axis and payload envelope. Drag a part or select a compatible socket from a searchable list. Ghost geometry previews obstruction, permitted twist and proposed routing before confirmation.
- Toggle local or deck coordinates, rotation increments, mirror plane and radial count. A symmetry group is a set of independent instances with an edit link. Breaking the link preserves position, attachments and feed rules. A reflected control surface must reverse the correct control sign.
- Support subtree copy, a reusable assembly with exposed ports, numeric translation and rotation, search by function, isolation, cross-section view and keyboard traversal. Preserve open port identity when merging assemblies. Reject cyclic blueprint references.
- Store edits as reversible transactions. A grouped edit either applies everywhere or identifies the failing copy and leaves all copies unchanged. Undo a delete to restore routes, stage membership and custom names. Keep an autosaved draft separate from last launched and last manually saved revisions.
- Build a structural graph and separate directed networks for electric power, fluids, data, crew passage and cargo. A truss can carry load without passing fuel. A valve can restrict fuel without detaching a truss. Show where a selected resource can reach and why a blocked edge is closed.

## YARD-03 · Quantitative review

Compute total mass as dry structure plus every filled tank, installed item, crew member and assigned load. The centre of mass is the mass-weighted mean of component positions. Rotate each component inertia to the vehicle frame and apply the parallel-axis theorem. Show wet, selected-stage and depleted configurations. Visualize thrust force and torque about each centre, lift estimate at selected airspeed and angle, and the swept volume of moving parts.

For each stage, walk the actual feed graph until the first limiting resource runs out. Resolve changes in active engines, separation and retained dead mass as separate intervals. For constant exhaust velocity, ideal velocity gain is exhaust velocity times the natural log of starting mass divided by ending mass. Weight mixed engines by total thrust divided by total mass flow. Report thrust-to-weight against the selected local gravity and pressure. Label ideal figures separately from losses predicted by a test flight.

**Review example.** Two 100 kg racks sit at +2 m and −2 m on a 1,000 kg centred bus. Both loaded racks balance. Remove the negative rack and the centre moves +0.1818 m. A 22 kN axial force through the old centre now produces 4,000 N m of torque in magnitude. Recalculate before releasing the clamps.

## YARD-04 · Sequences and faults

A stage contains ordered actions and a preview of the resulting fragments. Prepare valves and control authority, release specified edges, rebuild connected components, then ignite designated engines on the correct new components. Preview irreversible actions and permit an explicit hazardous launch in rehearsal. Require a release and new input before accepting another stage. An abort command has priority over ordinary stage commands on the same tick.

Interlocks reject an unconnected payload, duplicate serial, negative mass, occupied unsealed seat, impossible geometry or a craft outside facility limits. Treat inadequate margin, plume impingement, poor stability, trapped crew access and missing return power as named warnings with affected parts and a suggested correction. Permit a deliberately uncontrolled drop test in a bounded range. Log the selected exception.

A separation uses equal and opposite impulses at the mounts. Child fragments inherit the parent's point velocity, including angular motion. Assign new vessel identities and parent history. Camera follows the selected control module. If it is gone, pause on a fragment chooser. Debris with salvage, crew, active assignments or predicted encounters remains persistent.

## YARD-05 · Acceptance evidence

1. Save a mirrored wing assembly, rotate the parent 90 degrees, reload and compare the sign of each commanded roll torque. Reversing roll reverses the response.
2. Detach the only cross-feed line during a burn. The isolated engine winds down, its tank is unchanged and the remaining engine drains only reachable tanks. Review and telemetry agree on the first failure.
3. Split an asymmetric spinning test article in vacuum. Check total mass, linear momentum and angular momentum about one inertial origin before and after the event, including ejected stores. Require relative error below one part in a million with a documented absolute floor near zero.
4. Save a booster revision, launch, then double the tank size in the yard. The flying booster and its recovery valuation retain their original revision. Two undo operations and a redo reproduce the corresponding saved editor states.
5. Load a missing module. Show its ID, keep the draft intact and block construction until repaired. Never substitute a different engine or discard stored cargo silently.
