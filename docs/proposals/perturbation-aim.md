# Aiming a first flyby in the Gravity study

**Pending human review.** This optional [Atlas panel](../../client/atlas/perturbation_aim.gd) searches one signed component of an experimental departure velocity. The [scalar search](coast-aim.md) owns the trajectory, event classification, numerical uncertainty and choice of match. The [Gravity study](perturbation.md) owns the original detached forecast. Neither the panel nor its worker receives a live vehicle, map pin, burn queue or save slot.

## A reproducible search

1. Guide Spire to 150 km around Vela. At 420 s request the 120 km Skein transfer with both planned burns. Compare its gravity models. The unchanged departure reaches the ideal Skein sphere about 5,003.243 s after departure.
2. Select **Aim a flyby**. The first suggestion is a 120 km goal, varying **Forward** between −14 and 0 m/s in two initial intervals. A candidate replaces that one signed component. It leaves the other components, coast timing, bodies and integration settings unchanged. The interval is editable in either direction of any axis.
3. Select **Search**. At −14 and −7 m/s the measured first minima are about 196.925 km and 56.890 km. The zero adjustment contacts Skein. The solver refines the interval between the measured passes. Inspect the dots or rows to see each trial.
4. This forecast gives approximately −10.3826436865 m/s, a first altitude of 119,999.9485 m and a pass at +5,491.393 s. The signed miss is about −51.49 mm. Its estimated uncertainty is about 8.35 mm. The sum of the miss magnitude and the estimate is below the requested 0.1 m.
5. **Preview in Gravity** explicitly replaces the selected component in the private study and starts a fresh comparison. The displayed entry is rounded. Recomputing from that entry preserves the exact solved component. The scheduled maneuvers remain untouched. Returning with **Gravity** discards the search, and **Reset** on the comparison restores its initial suggestions.

For a contrasting case, keep the same target and try −14 through −12 m/s. All three sampled passes are higher than requested. The panel reports that those observations did not bracket the desired altitude and leaves Preview unavailable.

## Interpreting the evidence

- The measured quantity is height above the selected spherical target at the first interior distance minimum within the coast. Positive miss means above the request. An endpoint alone cannot establish a flyby. Contacts and unresolved cases have their own row below the altitude scale. The table keeps each actual evaluation, including nearby trials that coincide at pixel resolution.
- The panel reports the candidate nearest the current component among the verified matches. **Go to match** returns to that trial. Inspecting a different trial leaves the proposal unchanged. A later impact or a deeper minimum is still possible. The Gravity comparison highlights its limiting contact or deepest measured pass. It can therefore highlight a different instant from the aiming result.
- The altitude uncertainty combines the trajectory estimate, ephemeris allowance, motion over the approach time bracket and numerical roundoff. The model omits thrust, drag and terrain. It cannot certify actual flight clearance or prove that a given burn can be executed. The solver counts unresolved gaps separately from individual unresolved trials. Unexamined or narrow solution regions can remain between sampled points.
- The speed stopping width is the resolution of interval refinement. It gives no absolute guarantee on the inferred speed. An altitude match still requires the measured miss and its uncertainty to fit the altitude tolerance. Trial density, the chart's regular sample count and the integrator's adaptive step size are independent. The solver rechecks a selected match at the chart's requested density.

## Controls and review

The pilot can select Forward, Outward or Normal using the [comparison axes](coast-comparison.md). Low and High are signed values in metres per second. Intervals specifies a positive whole number of initial subdivisions. Equal endpoints test one component. Altitude is in kilometres and the miss limit is in metres. The suggested speed stopping width is 0.000001 m/s. These values are editable examples. Representation follows the Gravity panel's finite number and integer readers. No additional limit on attempts, speed, time or target bodies is proposed.

Click a marker or table row, use the arrows, Home, End, Page Up and Page Down, or scroll through the observations. Tab and Shift-Tab cycle the controls. Escape cancels an active search and keeps its completed trials for inspection. Escape again returns to Gravity. Editing a field or changing axis invalidates the search. Cancelled or superseded jobs cannot publish a proposal. Closing the study discards its draft, and removing the view joins its workers.

The [fixture](../../tests/astrodynamics/perturbation_aim.gd) exercises a physical departure, signed search, contact, convergence, interval failure, cancellation, exact preview and read-only range snapshots. Run `python3 tools/check.py --suite perturbation_aim --phase-timeout 0` and add `--rendered` for screenshots and pixel checks. The defaults, units, labels, first-pass interpretation and preview workflow await human review. The live flight and save format are unchanged.
