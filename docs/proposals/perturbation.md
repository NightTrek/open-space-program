# Atlas gravity comparison

**Pending human review.** This proposed Atlas page lets a pilot compare the current forecast with two hypothetical coasts. The [comparison adapter](coast-comparison.md) owns the trajectory samples, reference frames, event classification and numerical estimates. The [overlay](../../client/atlas/perturbation.gd) presents those results. It has no access to the command queue, propulsion, controls or live craft.

## Reproduce a close approach

1. Roll out Spire and establish a 150 km orbit. At flight time 420 s plan the 120 km Skein transfer, including its capture burn.
2. Open the comparison for the solved Atlas forecast. Its suggested interval starts immediately after the departure impulse and ends at the next burn. The displayed start is rounded. Running the displayed default retains the solved timestamp.
3. With Vela and Skein selected, the combined model reaches the ideal Skein sphere after about 5,003.243 s. The primary-only and Atlas readings are taken at that same instant. The combined trace ends at contact.
4. Type `-10` in **Forward** and select **Compare**. The closest altitude becomes approximately 112.417 km at +5,482.741 s. The original Atlas commands stay intact. This is a hypothetical velocity change with no fuel, thrust or feasibility check.
5. Use **Full path** to see the entire sampled interval, **Altitude** to check height over time, and **Close pass** to frame the target and the simultaneous predictions at the nearest reading. **Go to event** restores the contact or nearest approach after inspecting another sample.

The [control regression](../../tests/astrodynamics/perturbation.gd) launches this vehicle in memory and compares the complete range snapshot before and after the exercise. The [separate numerical regression](../../tests/astrodynamics/comparison_spire.gd) also checks an independent integration.

## Time, forces and reading the plot

- Start is an offset in seconds from the forecast epoch. Duration can extend beyond the forecast. All plus times and the horizontal axis of the altitude chart measure seconds from the chosen start. The slider indexes actual observations, so event samples can make time intervals uneven.
- Forward follows the initial velocity. Outward lies in the same orbital plane, perpendicular to velocity. Normal follows the angular momentum. Blank velocity fields mean zero. Enter values in metres per second. Only the two hypothetical coasts receive the adjustment.
- **Bodies** includes the primary at the chosen start and the measured target. After a transition the primary can change. Optional bodies contribute both gravity and spherical collision surfaces. The observed target is chosen by Atlas. The page uses edition-qualified keys throughout. Menu order never identifies a body.
- The solid line and circle show the selected gravity sources. The dashed line and diamond show the starting primary alone. The dotted line and square show the original forecast, including later burns and changes of primary. A missing forecast reading appears as a dash. Lines join observations for display. A coarse sample count can hide curvature between points.
- The plan views project spacecraft-minus-target positions onto one plane through the nearest measured state. Up points along its radius and across follows transverse motion. Radial motion uses a perpendicular fallback. A projected line can appear to cross the disc while passing above or below the plane. The readouts and the altitude chart use three-dimensional values. The difference button switches the reference for the magnitudes of the position and velocity vector differences.
- The headline identifies the body that stops the calculation, even when it differs from the observed target. The table continues to describe the target. An unresolved surface event, an endpoint and an interior minimum have distinct labels. A bracketed contact sample can be slightly below the ideal surface. No chart guarantees a safe flight. The model omits thrust, drag and terrain.

## Proposed defaults and numerical representation

The adapter suggests 129 regular observations, a 0.01 m local position tolerance, a 0.00001 m/s local velocity tolerance and a 0.00001 s approach bracket. All are editable under **Accuracy**. The solver adds boundaries and event observations independently of the requested density. The numerical panel reports accumulated error estimates from two meshes. Local residuals appear in its tooltips. A small bracket describes the event search only. The [restricted model](restricted-coast.md) details the remaining uncertainties.

The first impulse and next burn are suggestions. With no impulse the suggested interval is the forecast. **Reset** reapplies these suggestions and the initial body choice. A changed input clears the previous result. A settings dialog keeps changes local until applied. Escape cancels a dialog, releases a focused entry or leaves the comparison. Tab and Shift-Tab cycle the current controls. On the chart, left, right, Home and End inspect observations. A click chooses the nearest visible observation across all three tracks.

Counts use Godot's nonnegative signed 64-bit integer representation. Seconds, tolerances and adjustments use finite double precision. The entry reader checks the base-ten order of a normalized coefficient before conversion, including the subnormal range. A nonzero value that would underflow to zero or overflow the representation is rejected. Unfinished exponents are invalid even where the engine would parse the preceding digits. These checks address numerical representation. No separate gameplay cap on time, speed, bodies or samples is proposed. Dense plots and tight requests can use substantial memory and time.

## Integration and verification

The host supplies the navigation edition, solved path, initial primary key, target key and vessel label to `present`. It owns any pause behavior, visibility of the underlying Atlas controls and the response to `closed`. It calls `dismiss` when the prediction becomes stale. Each run gets a detached timeline, explicit keys and a private copy of the input settings. The background worker never calls into the scene. The view cancels previous work, publishes only the current job with matching input and joins retired workers. Leaving the tree joins all workers, including a job cancelled during shutdown.

Run `python3 tools/check.py --suite perturbation --phase-timeout 0` and add `--rendered` on a display for the six visual checks. These cover contact, the edited pass, the altitude plot, the full path and both settings dialogs. The proposed defaults, wording, controls, numerical conventions and projections await human review. There is no save format change or change to the live flight model.

## Typed values and the flight clock

The atlas, pass search, route comparison, gravity study and main flight clock share
[one decimal reader](../../client/controls/decimal.gd). It checks an exponent for
digits before conversion. A partial edit such as `1e-` cannot start a scan or advance
a live vehicle. Finite representable signed values remain available to the views,
which apply their existing physical checks. The time strip gives long intervals more
room, shows their exact text on hover and returns the view to the start on focus loss.
The [control journey](../../tests/flightline/interval.gd) checks that malformed edits
leave a paused range intact and a fractional jump reaches the typed epoch.
