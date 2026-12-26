# Attachment loads in the workshop and in flight

**Pending human review.** This optional inspector measures reactions in the
[rigid assembly](rigid.md). It assigns no joint strengths, failure thresholds or flight restrictions.

## Reading the graph

```gdscript
const Loads = preload("res://core/load_paths/loads.gd")
var layout := Loads.design(plan.resolved())
Loads.watch(craft)
# The range advances the vehicle through its normal controls.
var observation := Loads.view(craft)
var chain := Loads.path(observation, selected_id)
var share := Loads.contribution(observation, selected_id)
```

The projections are detached. IDs refer to installed parts on **one** article. A chain includes the
selected part and the root. The first joint carries the entire selected branch. A contribution
instead follows just the selected part at the observed acceleration. Summing contributions from
every part under a joint reproduces its force and moment vectors. Add signed axial and torsional
values directly. Sum shear and bending vectors before taking their magnitudes.

The craft frame is right-handed with +X starboard, +Y noseward and +Z dorsal. Positions are metres
from the construction origin. A cut reports the parent acting on the child at the child socket.
The normal points out of that socket toward its mate. Positive axial force is tension and negative
is compression. Positive torsion follows the right-hand rule about the normal. The opposite reaction
uses the parent socket when available, including the moment arm between displaced faces.

Named child mounts have priority. A parent-only connection uses the parent contact point and the
opposite normal. An unnamed connection between distinct centres uses their midpoint and centreline
with an `inferred` label. Unresolved sockets or a coincident unnamed pair leave the force vector
available and the unknown geometry, moment and projections null. A disconnected graph, cycle or
duplicate ID returns `ok = false` with a reason.

## When a number is meaningful

| Source | Interpretation |
|---|---|
| `design`, `off`, `waiting` | Geometry and masses only. No observation yet. |
| `step` | Final integrated substep, including a partial fuel-depletion interval. |
| `coast` | Instantaneous torque-free rigid dynamics. A spinning assembly can carry tension in free fall. |
| `last_step` | Historical observation. A restraint or an external pose change superseded it. |
| `secured` | Already restrained before sampling. The restraint's per-part force distribution is unknown. |

`available` distinguishes a reading from missing data. `live` and `measured` distinguish current
observations, historical samples and analytic coasts. Read after the range returns from advancing.
`sample_s` and `sample_tick` are the physical endpoint in the vehicle's launch clock. `elapsed_s`
can include a pending fraction. `dt_s` is the integration interval, zero for an analytic sample.
Current masses and centres are separate from the sampled midpoint values. The probe follows
guidance and separated pieces. Reattach after restoring a save. Use `Loads.watch(piece, false)`
on each observed piece to discard its transient records.

## Physical model

The existing force traces supply engine, air-breathing jet, attitude jet, aerodynamic and ground
channels. Contact impulses are averaged over their actual interval. Reaction wheels contribute
−Δ**h**/Δt − **ω** × **h**. Part moments refer to each part centre. Aggregate moments refer to the
sampled mass centre. The model uses mean tank masses, mean spin, the rotated inertia tensors and
parallel-axis terms. The Newton–Euler equations give **a** = Σ**F**/M and
**α** = I⁻¹(Σ**τ** − **ω** × I**ω**). Shared gravitational acceleration cancels.

For centre offset **r**, the supporting force demand of part i is
mᵢ(**a** + **α** × **r** + **ω** × (**ω** × **r**)) − **F**ᵢ. Its supporting moment is
Iᵢ**α** + **ω** × Iᵢ**ω** − **τ**ᵢ. Fold leaves toward the root, shifting each moment by
**arm** × **force**. Root residuals audit equilibrium. Native force samples use Godot vector
precision. The reductions use double precision. This is a rigid equilibrium estimate with
uniform gravity, co-moving expelled mass and step-averaged contact. It cannot resolve elastic
waves, local material stress, slosh, or joint impulses imposed by a separate docking controller.

The most recent separation preserves each side's actual kick at the solver's release point.
`separation.sample_s` is the command age and `pose_s` the integrated pose age. Apply the same
balance to instantaneous velocity jumps with zero elapsed rotational drift. Report these reactions
in N·s and N·m·s without assuming a pulse width.

The rigid-body reference is Goldstein, Poole and Safko, *Classical Mechanics*, 3rd ed., chapter 5.
For internal cuts see Hibbeler, *Engineering Mechanics: Statics*, 14th ed., chapter 7.

## Evidence

Run `python3 tools/check.py --suite load_paths --phase-timeout 0`. Cases cover both assembly bays,
off-axis thrust and actual angular momentum, free spin, reaction wheels, contact, transient jets,
separation, contribution sums and identical observed versus unobserved flight snapshots.

A local Godot 4.7.2 headless comparison flew the seven-part Spire for 1,500 ticks in 25 half-second
calls. After warm-up, eight trials alternated execution order. Median process CPU times were
0.280 s on the previous solver, 0.285 s with observation off, 0.295 s recording and 0.310 s with
25 projections. The shared machine's scheduling noise and 0.01 s CPU accounting resolution exceed
the smallest difference. Recording keeps only the last substep at return, with extra samples when
an automatic restraint can stop integration early. These measurements are illustrative.

## Display and observation boundary

**M14-01 and M14-02 are pending human review.** `Craft.load_observation()` detaches the installation,
sample clock, force trace, unit inertia and release receipt when a caller requests a reading.
Mutating a returned vector cannot edit the vehicle or the next reading. There is no new save record.
`Loads.view()` maps those values to part, connection and source records. The engine sample includes
rocket engines, air-breathing jets and control jets as separate channels. The presentation adds up
neither forces nor moments from formatted strings. The displayed force direction comes directly
from the chosen record.

The assembly and range share the same selection and orthographic view. Markers receive the
same optional separation offsets as the displayed meshes. The centre of mass and ruler are hidden
in the exploded view. Four visible rows are paged by connection, and the part picker can reach
every hardware ID. The 3-pixel pointer threshold distinguishes a drag from a click. A normalized
arrow projects to a maximum length of 63 screen pixels. For a projection shorter than 12 percent
of that length, a dot or cross distinguishes motion toward or away from the camera. The numerical
values retain their signs. Two-decimal rounding in the unscaled readout controls whether the label
says axial, tension or compression. None of those presentation choices enters the solver.

Run `python3 tools/check.py --rendered --suite load_day --phase-timeout 0` for two fresh processes
using the production workshop, picking, flight deck, recording and stage commands. The suite also
compares a projected air-force direction to the underlying aerodynamic channel. The production
self-test reopens the instrument during the same climb from a packaged build.
