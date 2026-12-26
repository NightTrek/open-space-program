# Seeing the launch point in flight

**Pending human review.** This is a presentation proposal for the original launch gantry and runway. Both remain visual landmarks. They add no collisions, steering, terrain changes, occupancy checks, or launch restrictions.

## Ownership and use

Give the [flight view](../../client/sky/view.gd) the same flight that owns the selected piece.

```gdscript
sky.present(line.active(), line.pieces(), line.current())
```

[LaunchFrame](../../client/sky/launch_frame.gd) copies the original body ID, launch epoch in seconds, bay and body-fixed pad from that flight. It reads the bounds of the original vertical assembly once when bound, using the [joint poses](../../core/drafting/joints.gd) and the displayed part meshes. A detached stage and a checkpoint reload therefore retain the tower scale even after the vehicle has shed its booster. Choosing another future launch point in the workshop has no effect on a vehicle already in flight. Changing the selected flight refreshes the projection, including when paused.

A ground launch opens with the range event `On pad` or `On runway`. An orbital rehearsal opening with `In formation` has no associated facility. Visibility requires the selected piece's current gravity body to match the original body and have a surface. This matters when an upper stage and its booster are in different frames. Passing only the craft and optional pieces preserves the original reference facility at the equator and zero longitude on Vela. The view and the [world observer](../../client/sky/world.gd) still accept their previous call signatures.

## Local geometry

The same [pad axes](pad-kinematics.md) drive the physical rollout and the view. True bearing runs clockwise from geographic north. In the hardware frame +X points right, +Y points up and −Z points along the bearing. The tower aligns with the initial clocking of a vertical stack. The runway points along the initial aircraft nose. Neither follows subsequent steering.

For launch epoch **t₀**, tick rate **f**, solved tick **k** and pending fraction **p**, display the fixed pad at **t₀ + k/f + p/f**. The centre of mass is displayed at **r + v p/f**, consistent with the existing short visual extrapolation. Subtract that origin from **R u(t)** in double precision before converting the resulting small displacement to a render vector. This keeps fractional steps on a rapidly rotating body aligned without advancing a simulation or modifying a saved state. Extrapolation between solver samples still omits acceleration during the pending fraction.

Transport the pad axes onto the local horizon with the shortest rotation between the two surface normals. The camera can cross a pole or longitude seam without picking a fresh geographic meridian. The pilot view follows the actual vehicle attitude. At the exact antipode of the pad there is no unique shortest rotation. A local half-turn around the right axis resolves that singularity when the transverse vector vanishes. The camera can still change its roll reference near the antipode, far from the facility.

[Strip](../../client/sky/strip.gd) retains the [flight instrument's](../../core/aeronautics/runway.gd) 2,100 m by 68 m dimensions with rollout 76 m inside the near threshold. Its [paint](../../client/sky/runway.gdshader) rounds the true bearing to the nearest ten degrees and uses 36 for north. The opposite end reads the reciprocal from the opposite direction. A 68.18° departure reads 07 and the return reads 25. This display assumes no magnetic variation. The fittings and masts follow the existing quadratic approximation to spherical drop. The windsock points downwind in the tangent plane after converting the ambient inertial wind to the deck frame. It hangs in calm air or vacuum. Its deflection remains illustrative. The mast radar uses the displayed world clock.

[Facility](../../client/sky/facility.gd) retains the existing near-scenery distance of 29,800 m for rendering. The launch platform uses the existing scale based on hull height and width. Its local steam effect uses the current gravity and atmospheric presence. Coastline landmarks stay on their original meridian. Placement assumes a smooth sphere and has no terrain survey or obstacle model. Only the focused flight's original facility appears, independent of other flights nearby.

## Focused evidence

```sh
python3 tools/check.py --suite pad_hardware --phase-timeout 0
python3 tools/check.py --rendered --suite pad_hardware --phase-timeout 0
python3 tools/check.py --suite sky --phase-timeout 0
python3 tools/check.py --rendered --suite sky --phase-timeout 0
```

The [fixture](../../tests/sky/pad_hardware.gd) exercises an actual Spire launch and separation, a reload focused on a separated body, an airless launch, historical and unbound calls, and a Swift rollout. Two additional powered rolls cross the date line and north pole. At each sample the displayed runway agrees with instrument distances within 0.1 mm. Independent tilted-spin fixtures use an epoch of 2,198.125 s, both poles and both sides of the date line, crosswind and a partial-tick hold followed by restore. The fixture checks that observation preserves flight and workshop snapshots.

The rendered test records the tower, ascent, runway, both threshold markings and pilot perspective. It reads all seven painted and unpainted segment positions in each of four digits from the actual frames. This detects exchanged thresholds, mirrored labels and wrong bearings even if shader parameters look correct.

At a geographic pole the direction from a launch point to the moving camera can have an extremely small horizontal component. Squaring that component in the renderer's single-precision vector can underflow and produce an invalid rotation axis. The adapter computes the norm and divides in double precision before building the camera basis. The regression covers a zero displacement, subnormal squared offsets, ordinary small angles and the opposite side of the sphere.
