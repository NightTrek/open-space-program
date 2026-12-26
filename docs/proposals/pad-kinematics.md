# Launching at a chosen point on a rotating sphere

**Pending human review.** This proposal describes initial conditions for the existing rigid vehicle. It adds no site catalogue, terrain, construction restrictions, hardware requirements or new fields to a save.

## Public interface

Use a resolved vehicle and a trusted environment from the same world as the gravity reference. All positions are in metres, all times in seconds and all angles in radians. A runway at 35° north, 124° west, with the aircraft pointing southeast can be prepared as follows.

```gdscript
var ok := craft.configure_on_surface(design, environment, epoch_s,
	deg_to_rad(35.0), deg_to_rad(-124.0), deg_to_rad(135.0))
```

[Craft.configure_on_surface](../../core/rigid/body.gd) accepts the existing three arguments plus optional `lat_rad`, `lon_rad` and `azimuth_rad`. Their defaults are zero latitude, zero longitude and π/2 heading. Omitting them preserves the original operation order and initial state. A failed request returns false, sets `craft.reason` and leaves the existing vehicle intact. A successful rollout starts at age zero and is free to move. The existing `secure` command remains a separate choice.

[Pad.frame](../../core/rigid/pad.gd) takes the same arguments after the design, with both coordinates supplied, and returns inertial unit vectors `up`, `north`, `east`, `forward`, `right` and two body-to-inertial quaternions in xyzw order. All components use scalar doubles. Failure returns an empty dictionary. This function can supply a map or camera with its local axes without constructing a vehicle.

| Bay | Quaternion | +X | +Y | +Z |
| --- | --- | --- | --- | --- |
| Vertical | `vertical_q` | right | up | −forward |
| Horizontal | `horizontal_q` | right | forward | up |

In a vertical stack the bearing sets the clocking about the long axis. It does not pitch the rocket or select a future trajectory.

## Position, bearing and spin

The geographic frame follows the [ground track](../../core/descent/ground.gd). At epoch zero, the equator at longitude zero lies along +Y, local north is −X and local east is −Z. For latitude φ and east longitude λ, start with these body-fixed axes.

- **u** = (−sin φ, cos φ cos λ, −cos φ sin λ)
- **e** = (0, −sin λ, −cos λ)
- **n** = **u** × **e**

The horizontal heading at azimuth α is **f** = **n** cos α + **e** sin α. Right is **f** × **u**. Rotate this entire frame by the world's constant angular velocity **Ω** through the launch epoch. The geographic pole and spin axis can differ. The solver composes rotations in double precision before projecting them into local contact geometry.

Latitude uses the geographic interval from −π/2 to +π/2. East longitude and bearing are periodic and accept any finite winding. At a pole all longitudes name the same point. Use the zero-meridian tangent there, following the ground track's 32 double-epsilon equatorial projection convention. A point one metre from either pole still resolves its own longitude. Invalid numerical values, unrepresentable spin phase and an environment without a physical surface cannot define a launch frame.

The loaded assembly establishes the signed lowest local hull or extended gear coordinate **b** relative to the centre of mass. A change of site rotates the same tangent plane and every support point together. For sphere radius **R**, the centre starts at **r** = (R − b)**u**. This projects the centre of mass over the chosen coordinates, including asymmetric fuel and hardware. Surface velocity is **Ω** × **r**. For attitude **Q**, the stored body rate is **Q**⁻¹**Ω**. Consequently every tip, wheel and engine initially shares its own local deck velocity. Wind can still produce airspeed. The free contact solver then resolves suspension compression, gravity and friction.

As in [the launch clock contract](site-time.md), the host binds the original gravity reference at `epoch_s`. Restored and custom poses already contain their inertial orientation. Never apply the site rotation a second time. For a held vehicle use the [existing restraint](secured-wind.md) and its elapsed interval. The ground observation corresponds to launch epoch plus solved whole ticks divided by tick frequency. The pending fraction has no solved pose yet.

## Evidence and bounds

Run `python3 tools/check.py --suite pad_kinematics --phase-timeout 0`. The [fixture](../../tests/rigid/pad.gd) uses an independent Rodrigues rotation, both pole meridians, a tilted axis at positive and negative epochs, multiple angular windings, a wet and dry off-axis store, vacuum, moving ground, crosswind and the installed gear of a complete Swift. A restraint saved at a partial tick reproduces the exact subsequent snapshot. The restored support reaction balances gravity and centripetal acceleration. The test also checks default launch operation order, explicit custom poses and unchanged state after a failed request.

These are smooth-sphere tangent-plane initial conditions. Ground slope, runway length, launch-site occupancy, terrain and obstacle clearance are outside the calculation. An unrestrained vehicle may roll, tip or lift if its geometry or forces require it. No motion is cancelled on the basis of its location.

## First contact at an arbitrary orientation

A perfectly axial impact on a flat centred base already shares load equally. Rotating both the vehicle and its world coordinates can introduce a tiny nonzero transverse component. That used to start a sequential contact iteration with the first foot carrying the load alone. On a stationary Spire at latitude 0.687 rad, longitude −1.754 rad, bearing 0.853 rad, the first 120 Hz step produced 0.00366771 m/s of slip and 0.00059907 rad/s of roll or pitch.

The [contact solver](../../core/rigid/contact.gd) now starts a closing rigid patch with a simultaneous estimate of its normal impulse. In craft axes let **n** be the upward normal, **v** and **ω** the centre velocity and angular velocity relative to the deck, and **a** the mean of the contact lever arms **rᵢ** × **n**. The common normal speed is **s** = **n** · **v** + **a** · **ω**. The effective inverse mass is **k** = 1/m + **a** · I⁻¹**a**. The first total impulse is **J** = max(0, −s/k), divided equally among the contacts. This is a physical impulse with linear change **Jn** and angular change **Ja**. Its kinetic energy change in the deck frame is Js + J²k/2, which cannot be positive. The existing per-foot iterations refine those same multipliers, preserve the original friction law and can unload any foot to zero. The procedure adds no damping, speed dead band or extra simulation time.

Single points, sprung gear and patches containing a separating point retain the individual solve. A further check screens for tipping. If cancelling the current twist would need a pressure centre beyond every foot in the direction of that offset, keep the individual solve. This one-direction test only selects an initial estimate. It does not assert static equilibrium or replace the unilateral constraints.

### Measured differences

| Fixture | Original | With shared initial impulse |
| --- | ---: | ---: |
| Stationary Spire, first-step speed | 0.00366771 m/s | 7.26 × 10⁻¹⁰ m/s |
| Same location on a tilted rotating sphere, deck-relative speed after 1 s | 0.00214444 m/s | 0.00007220 m/s |
| Spire with all four contacts closing, kinetic energy after impact from 114,611.72 J | 239.56 J | 16.57 J |
| Tipping Spire, kinetic energy after impact from 128,004.52 J | 4,115.62 J | 4,115.62 J |
| Swift suspension, kinetic energy after impact from 963,691.09 J | 960,136.03 J | 960,136.03 J |

The rotating fixture uses **Ω** = [−0.00016, 0.000007, −0.000008] rad/s at world epoch 3,295.75 s. The three oblique impact fixtures run at both the original pad and the chosen one. The supportable impact has local velocity [0.08, −2.75, 0.04] m/s and angular rate [0.001, −0.002, −0.003] rad/s. All four supports now carry compression. The measured impulse differs from the momentum change by 0.00224 N·s and 0.00266 N·m·s with the existing single-precision part traces.

A separate test applies either sign of 10⁻¹⁴ m/s lateral motion to a 100 kg box. The corresponding friction impulse opposes the motion. During tip-off the rising foot carries zero impulse and a fully departing base leaves the state unchanged. These tests cover the first contacts of a free vehicle. The iterative solution can still creep under sustained lateral load, and future rigid multi-point impacts replayed from older saves can change. A positive restraint request is still needed for an indefinitely fixed pose.
