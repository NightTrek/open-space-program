# Separation and return of hardware

Proposed for human review · YARD-04 and SIM-04 · all coefficients below are model or presentation choices. No limits on builds, action counts, advance times or crew eligibility are proposed. Recovery reports physical outcomes. There is no change to credits, inventory, damage rules or unlocks.

## Release path

The immutable yard plan supplies stable serials, socket locations, component masses and motor performance. A cargo transfer can still change payload mass. Flight records the pieces already released in `state.fragments`. Use `Vehicle.active_stage()` for the currently connected hardware and `release_targets()` for individually releasable kits. Navigation, terminal manoeuvres, route quotes and live burns use the same remaining motor and fuel model. The tank manifold keeps equal fill fractions while burning. The removed propellant and dry structure follow each new body. The ledger checks active mass plus burned and released mass against the plan, including any earlier drops in old saves that predate trackable hardware.

The program supplies the active vehicle to `client/separation/panel.gd` via `present(ship)` and handles the signals `command_requested(id, value)`, `advance(seconds)` and `flight()`. Camera drag, wheel zoom, double click reset, and tapping a fitting operate in the centre of the screen. A sequence reserves the selected identities. Each Fire next action executes exactly one entry. A manual release prunes incompatible entries. A stage in the queue allows planning the following stage while the active one still burns. The live preview describes an immediate release. Future stages use a full starting load, less their earlier scheduled releases.

| Vehicle command | Value and effect |
| --- | --- |
| `release`, `release_group` | Stable kit serial. Release one fitting or the remaining members of its edit link in one event. |
| `stage`, `abort` | Separate the entire active stage or release the capsule and arm its canopy. |
| `queue_kit`, `queue_group`, `queue_stage` | Plan releases by the same serials and stage order. |
| `next_release`, `clear_releases` | Commit one or discard the plan. |
| `eject_speed` | Nonnegative spring separation speed in m/s. Default 3 on assembled hardware, zero on legacy stacks. |
| `recovery`, `fragment_chute` | Set auto arming to 1 or 0 for future pieces, or toggle an individual released body's arming by one-based ID. |
| `spin` | Free planar angular velocity in rad/s. An explicit pitch or guidance command uses ideal attitude control. |

## Physical assumptions to review

- Local +Y points toward the nose. +X points across the stack. Positive spin is about +Z. The translational state uses Vela inertial polar coordinates and SI units. Cylinder axial locations follow the yard mesh. Each cylinder contributes its transverse inertia and parallel-axis term. The retained carrier includes all upper stages and current cargo. Propellant draw changes first and second moments with fill fraction and gives the instantaneous thrust torque in free flight.
- The ejector applies equal and opposite impulses at one mounting point. Its magnitude is the two-body reduced mass times the spring speed. For kit azimuth θ it points along `(sin θ, −|cos θ|)`, projecting side sockets outward and canting fore and aft sockets toward the tail. A whole stage ejects aft. For a linked group all impulses use the same initial centre and angular rate. A child receives the rigid point velocity plus impulse divided by mass and angular impulse divided by its own inertia. Conversion to each shifted polar basis preserves the total inertial linear and angular momentum. Ground support absorbs impulses on the pad. The planar model leaves transverse depth to the installation artwork and omits post-release contact and structural failure.
- The powered solver uses 120 Hz. Passive flight samples every 15 ticks using the same atmosphere, dissipative drag, progressive canopy inflation, and first-contact interpolation. The view projects the residual part of a sample without advancing either clock. Vacuum motion uses the existing analytic bound and escape branches with each primary's gravitational parameter. The carrier exposes `fragment_time()` and `sync_fragments(epoch_s)` so idle, docked and departed carriers can have independent moving fragments. The host should synchronize to the target epoch even when skipping the carrier's own flight steps.
- An impulsive route burn leaves a spent stage at its current primary and burn position, with the unperformed tangential velocity increment removed. Each released body remains in that primary's two-body field. Transitions into another body's gravity well and active guidance of discarded stages are outside this model.
- Each passive body's example packed canopy has 3.2 kg of dry hardware per square metre. Packed mass is assumed included in dry mass. Auto arming is initially enabled. In Vela air, descent below 2 km initiates deployment with the same pressure and speed response as the capsule. The representative tumbling drag coefficient is 1.0. The sample landing gear absorbs energy over 0.5 m at 12 g. The page reports the surviving mass including fuel and displays the contact speed. No automatic transfer or sale occurs.
- For legacy point-mass inputs without a resolved kit or physical stage, the detached body takes the parent point's velocity. Empty massless bookkeeping stages create no recovery body. Saved fragment times, identifiers, masses, origin stages and queued identities are checked before accepting a restore.

## Verification

Run the following on an integration tree containing the structures work and this change.

```sh
python3 tools/verify.py
godot --headless -s tests/separation.gd
godot --headless -s tests/separation_ui.gd
godot --audio-driver Dummy -s tests/separation_ui.gd
```

The `SPLIT.*` cases cover release conservation from a rotating asymmetric stack, single and linked actions, a year in orbit, save and replay, independent canopy choices, navigation fuel costs and leaving a stage at Skein while returning home. The `RELEASE.*` cases use actual viewport inputs and six rendered frames under `reports/separation_*.png`. They check the connected geometry, active nozzles, framing of both diverging boosters, tracking, parachute and splashdown. Flight retains its weather and vapour seeds of 368 and 42097.
