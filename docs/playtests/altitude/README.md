# What does 6.0 m mean on Vela’s launch pad?

[M57-14 · #79](https://github.com/NightTrek/open-space-program/issues/79) · [Tested revision 9f8f1e6](https://github.com/NightTrek/open-space-program/commit/9f8f1e6410b0fd7a1b753a4c8a1bfad2bdb1c771)

**The first ambiguity appears before ignition.** [Spire on the pad](pad-flight.png) shows **Altitude 6.0 m** at **0.0 m/s**. Press **L** without moving the clock. [Descent](pad-descent.png) distinguishes **Centre altitude 6.03 m** from **HULL CLEARANCE 0.00 m**. The game [places the lowest support point on the pad](../../../core/rigid/body.gd#L296-L305). The craft’s centre of mass is 1,600,006.034858 m from Vela’s centre. Subtract the 1,600,000 m reference radius to get 6.034858 m of centre altitude.

**Support points 0** is the initial contact count. At tick zero the [pad check](../../../core/rigid/body.gd#L196-L201) can already identify ground support from the vehicle’s geometry.

## Compare the same instant

In the default Vela environment both rotation and wind were zero. Full surface-relative speed therefore equalled inertial speed in this run. **GS** measures only the horizontal component. At 60 seconds that distinction accounts for the difference between **482.9** and **281.7 m/s**. Combining the [Departure](ascent-departure.png) readings **Vertical +392.22** and **Horizontal 281.72** gives `sqrt(392.22² + 281.72²) ≈ 482.91 m/s`.

| Vehicle and elapsed time | Flight · Altitude | Inertial speed (m/s) | Climb (m/s) | Surface horizontal (m/s) | Map · NOW |
| --- | ---: | ---: | ---: | ---: | --- |
| [Spire · pad, 0 s](pad-flight.png) | 6.0 m | 0.0 | +0.0 | 0.00 | — |
| Spire · ascent, 60 s | 11.12 km | 482.9 | +392.2 | 281.72 | [11.12 km · 482.9 m/s](ascent-map.png) |
| Spire · orbit, 367 s | 150.00 km | 3703.3 | +0.0 | 3703.27 | [150.00 km · 3703.3 m/s](orbit-ground.png) |
| Swift · final, 280 s | 101.8 m | 48.0 | −2.7 | 47.92 | [101.76 m · 48.0 m/s](final-map.png) |
| Swift · rollout, 322 s | 1.8 m | 30.1 | +0.0 | 30.08 | — |

Horizontal speeds here are calculated from the saved velocities and rounded to two decimals as in Departure. On that screen, [Spin 0.701°/s](../../../client/relaunch/presentation.gd#L35-L40) at 60 s refers to Spire’s own rotation. The [reference orbit](../../../core/autopilot/readings.gd#L47-L62) shows a **Circular speed** of 3703.28 m/s at the requested 150 km. It is a target, well above the current speed.

Spire’s log records **Orbit established** at 360.12 s. At 367 s (tick 44,040) the [Inertial map](orbit-map.png) and [Ground track](orbit-ground.png) both report **INERTIAL SPEED**. Changing the [map camera](../../../client/projection/chart.gd#L273-L278) switches the plot to longitude and latitude. The underlying altitude is 149,998.749 m and an outward speed of 0.033 m/s rounds to +0.0 on Flight.

## Read Swift’s approach

At 280 s the [Runway horizon](final-runway.png) shows three different heights. The editable **Altitude 150 m** is the [cruise setting](../../../client/aeronautics/view.gd#L16-L23). The **ALT m** tape shows the current centre height of **101.8 m**. The **Clearance 99.9 m** cue measures the lowest wheel. Using the unrounded readings, the wheel is about 1.87 m below the centre.

**TAS m/s** is **48.0**, **GS** is **47.9** and the unlabelled rate under ALT is **−2.7 m/s**. The [Final speed](../../../client/aeronautics/view.gd#L16-L23) field of 48 m/s sets a target for the pilot. At this instant the observed airspeed of 47.9987 m/s rounds to the same value. Use the map’s **NOW** row to cross-check. Its **Ground crossing +4.4 s** comes from a coast forecast assuming immediate engine cutoff and no drag.

At 322 s Swift had three wheel contacts. [Descent](rollout-descent.png) showed **Centre altitude 1.80 m** and **HULL CLEARANCE −65.7 mm**. The signed gap includes [suspension compression](../../../core/rigid/contact_rows.gd#L61-L82) at the lowest support. The [display](../../../client/descent/instruments.gd#L17-L22) uses millimetres for small gaps.

## Where the units break

On [Spire’s runway display at 60 s](ascent-runway.png), **ALT m** sits above **11.1 km**. The centre value switched to kilometres while the heading and scale stayed in metres. The speed side reads **TAS 482.9** and **GS 281.7** without a unit beside GS. The same [formatting branch](../../../client/aeronautics/director.gd#L178-L182) also sends **TAS** to a [distance formatter](../../../client/program/palette.gd#L76-L79).

At 367 s, press **R** from Flight. [Runway in orbit](orbit-runway.png) displays **3.7 km** under **TAS m/s**, between scale marks 3690 and 3710. The UI warns “No air for aerodynamic control.” In vacuum the solver still returns 3703.272 m/s for `airspeed_mps`. Treat this as a check of the displayed units only.

A separate headless check called the existing tape drawing routine with two synthetic airspeeds and recorded the strings passed to the text renderer. Under **TAS m/s**, 999.9 m/s produced **999.9**. At 1,000.0 m/s the check failed because the readout became **1.0 km**. [Issue #92](https://github.com/NightTrek/open-space-program/issues/92) tracks the two tape formatting errors.

## Repeat on the desktop

Use Godot 4.7.2 stable at the linked revision. On Linux, launch `XDG_DATA_HOME="$(mktemp -d)" godot --path .` separately for each vehicle. This starts each flight in its own disposable profile. **Advance** adds seconds to the current time. Wait until it finishes. Close each instrument with the same key before opening the next one.

1. **Spire** · Roll out the default rocket on Vela. Compare the flight gauges with **L** for Descent. Press **H** for Departure and leave 150 km and 90° set. Choose **Guide to orbit**, then **H** to return paused. Advance 60 s. Check **H**, **M** for Map and **R** for Runway. Leave the runway controls alone. Advance another 307 s. On Map, press **C** for Ground track. Leave the pointer off the plot and time ruler so the readout says **NOW**. Return to Flight and press **R** again.
2. **Swift** · Open Aircraft bay, roll out and press **R**. Choose **Circuit** with 150 m, 65 m/s, 32° bank, 48 m/s final speed and 3.2° descent. Activate the stage and engage the circuit. Advance 280 s. Compare the horizon with **R** for Flight and **M** for Map. Return to Runway and advance 42 s. Press **R**, then **L**, to compare the wheels with the centre altitude.

An automated replay sent mouse and key events to the sandbox scene with the 120 Hz solver. It clicked Guide to orbit and Pause in one frame on Flight. The Departure procedure above gave the same snapshot at tick zero. The original PNGs show paused checkpoints restored on Linux with Mesa llvmpipe software rendering at 1180 × 737. Switching views preserved the flight snapshot. No human pilots participated.

The capture run passed 167 of 168 checks. After all screenshots, an extra restore check found **Guide to orbit** unavailable on Departure. A focused rendered replay passed 23 of 23 checks on a fresh rollout, a restored pad and a return from Swift to Spire. The original cause remains unknown. These counts are separate from the failing speed-format check above.

## Where the numbers come from

Let `p` and `v` be the vehicle’s centre-of-mass position and velocity in Vela’s inertial frame. Let `up = p / norm(p)` and `u = v − ω × p`, where `ω` is the world’s rotation vector. The simulation stores distances in metres and speeds in metres per second.

| On screen | Quantity and source |
| --- | --- |
| Flight **Altitude**, Departure **ALTITUDE**, Descent **Centre altitude**, Runway **ALT m** | `altitude_m = norm(p) − radius_m` above the reference sphere. [Orbit elements](../../../core/rigid/orbit.gd#L50-L60) feed the [body](../../../core/rigid/body.gd#L158-L177), [gauges](../../../client/flightline/instruments.gd#L42-L54) and [runway readings](../../../core/aeronautics/readings.gd#L88-L92). |
| Flight **Inertial speed**, **Climb** | [Three-dimensional speed](../../../core/rigid/orbit.gd#L50-L60) `norm(v)` and signed radial velocity `v · up`. The [horizon marker](../../../core/flightline/readings.gd#L19-L22) uses the direction of `u` in vehicle axes. |
| Departure and Descent **Vertical m/s**, **Horizontal m/s** | [Surface-frame components](../../../core/descent/ground.gd#L28-L54) of `u`. Vertical is signed outward, horizontal is the magnitude in the tangent plane. [Departure](../../../client/relaunch/presentation.gd#L31-L36) prints two decimals. |
| Map **ALTITUDE**, **INERTIAL SPEED** | [Coast sample](../../../core/projection/coast.gd#L250-L253) with the same altitude and speed definitions as Flight. [NOW](../../../client/projection/legend.gd#L55-L95) uses the initial sample. **PREVIEW** and **PINNED** can show a different time. [Map](../../../client/projection/legend.gd#L28-L39) switches to km at 1,000 m, while [Flight](../../../client/flightline/instruments.gd#L48-L50) does so above 9,999 m. |
| Runway **TAS m/s**, **GS**, signed m/s below ALT | [True airspeed](../../../core/rigid/orbit.gd#L37-L47) is `norm(u − wind)`. [GS and climb](../../../core/aeronautics/runway.gd#L78-L103) use the horizontal and vertical surface components. [The tape](../../../client/aeronautics/director.gd#L154-L182) rounds to tenths and zeroes climb through ±0.05 m/s. |
| Runway **Wing support speed**, **Rotate at** | On final these are estimated airspeeds of 28.7 and 43.1 m/s. [Wing support](../../../core/aeronautics/air_data.gd#L67-L85) uses weight, air density and peak wing lift. [Rotation speed](../../../core/aeronautics/readings.gd#L83-L87) is 1.5 times that estimate. |
| Descent **HULL CLEARANCE**, Runway **Clearance** | [Hull gap](../../../core/descent/footprint.gd#L19-L23) includes the lowest [support point](../../../core/rigid/contact.gd#L14-L21) relative to the centre of mass. On final and in flare, [Clearance](../../../client/aeronautics/view.gd#L280-L289) uses the lowest [wheel gap](../../../core/aeronautics/air_data.gd#L67-L85) when available, otherwise the hull gap. |

## Wording for review

Reuse Descent’s **Centre altitude** on Flight and Map. On Vela the help text could say “Height of the centre of mass above Vela’s reference sphere.” On Runway, distinguish **Target altitude** from the live **ALT** tape, call the final cue **Wheel clearance** when wheel data is present and expand **GS** to **Ground speed (horizontal, m/s)** in help. Keep the tape readout and scale in the units printed on each heading. These suggestions leave controls, limits and flight rules unchanged.
