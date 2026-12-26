# Navigation frames for human review

**Decision pending.** This optional [navigation context](../../core/astrodynamics/navigation_frames.gd) lets separate system editions plan trajectories at the same time. It leaves the range, saved flight schema, world catalogue and desktop entry unchanged. The example uses the existing launch key and ephemeris.

```gdscript
const Frames = preload("res://core/astrodynamics/navigation_frames.gd")
const Origins = preload("res://core/astrodynamics/origins.gd")

var frames := Frames.vela()
var primary := Origins.HOME
var child := frames.key("skein")
var point := frames.convert(p, v, primary, child, epoch_s, offset_s)
var report := frames.scan(coast, primary, child, epoch_s, first_s, last_s)
if report.ok and report.event:
    var next_primary: Dictionary = report.event.destination_key
```

## Edition and time

Construct a snapshot with `Frames.create(system_id, version, date_origin, definitions)`. Inspect `ok` and `reason` before using it. A key contains exactly `system_id`, integral `version` and `body_id`. JSON's integral floats are accepted on input. Returned keys use an integer edition. Missing bodies, wrong editions and extra fields cannot select a frame, even when physical constants match. The owner of a catalogue associates each edition with a single set of data and provider functions. There is no global selection.

`date_origin` holds strings `scale` and `epoch` describing simulation second zero. Vela uses the simulation clock and range zero. No real date has been assigned to it. An external edition would supply its own date and time scale. Converting between scales, handling leap seconds and migrating saved editions remain outside this adapter. A live consumer needs the **current** primary at the solved world epoch. Its launch key only identifies the starting primary. See [site identity](launch-sites.md) and [time at a site](site-time.md).

`root()`, `parent(key)` and `children(key)` return detached keys, with children ordered by ID. The root has an empty parent. `body(key)` returns its key, parent key, gravitational parameter in m³/s², radius and sphere radius in metres. `has(key)` distinguishes missing identities. Unknown queries yield empty records or arrays, an unavailable sphere yields NaN, and the root's sphere extends to infinity.

## Definition and sampling

Definitions are indexed by local body ID. Each supplies a parent ID, `mu` and `radius_m`. Use the empty parent ID for the single stationary root. The adapter checks for missing parents and cycles. Each child also supplies at least one of these samplers.

| Callback | Input in SI seconds |
| --- | --- |
| `local(epoch_s)` | Absolute simulation time, rounded to one scalar |
| `split_local(epoch_s, offset_s)` | Separate epoch and elapsed seconds, used whenever supplied |

Return a dictionary with `position_m` and `velocity_mps` as three finite scalar doubles each in the parent's inertial axes. For split time, reduce the two parts independently before combining phases. Absolute-only sampling cannot recover elapsed time below the resolution of the epoch. The [ephemeris adapter](../../core/astrodynamics/navigation_ephemeris.gd) copies sample vectors and retains bound reference-counted providers. Providers own the accuracy, lifetime of any other dependencies, determinism and thread safety of their callbacks. Use immutable data for a detached solve.

`local(key, epoch_s, offset_s)` reads a parent-relative sample. `state(source, destination, epoch_s, offset_s)` expresses the source origin in the destination frame. `convert` also translates the supplied position and velocity. All terms refer to the same instant. The axes remain parallel and inertial. No spin or light-time delay is applied. Common ancestors cancel before sampling. Compensated summation includes the spacecraft itself so coincident distant frames can retain a small local displacement. Absolute Vela conversions use the existing System operation order for compatibility. Split Vela samples use the existing circular ephemeris with each body's own period.

## Encounter bounds

For encounter work add a fixed `sphere_m`, radial limits `near_m` and `far_m`, an upper bound `acceleration_mps2` on parent-relative acceleration magnitude, and position uncertainty `uncertainty_m`. The provider certifies these over the query interval. For a Kepler ellipse `Frames.kepler_bounds(a_m, e, parent_mu, uncertainty_m)` supplies a(1−e), a(1+e) and μ/[a(1−e)]². Inclination and sense leave those bounds unchanged. Perturbed tracks require their own conservative limits. Observing individual samples within an envelope cannot certify unseen motion.

The radial shortcut subtracts each child's sphere and its uncertainty from its **nearest** possible distance. The triangle inequality then excludes entry for a craft strictly below that threshold. Take the smaller of all child thresholds and the current frame's outer sphere less its own uncertainty. Each uncertainty includes 32 binary64 epsilons times the outer orbital radius, matching [moving encounters](moving-encounters.md). A missing bound on the current orbit or any immediate child, an overlapping interior or an unknown key returns zero from `inside_m`. This disables skipping the search. An incomplete track can still supply coordinates.

`track(key)` returns a fresh MovingTransfer body or null when the encounter envelope is unavailable. Its bounds keep `source_key` and `destination_key` alongside the local strings consumed by Encounter. For a checked call use `scan` with a parent-centred coast solved using the declared parent's μ. The context checks the two identities and parent relationship. It cannot infer the origin of an unlabelled coast. An unsuccessful report includes a reason. A successful miss has an empty event. A hit includes both complete keys, position and velocity relative to the arriving body, and elapsed `time_s` from the supplied epoch. Keep the epoch and elapsed time separate for precise subsequent samples.

## Evidence and open choices

- [Frame regressions](../../tests/astrodynamics/navigation_frames.gd) compare a workshop rollout with Origins.HOME and all 16 Vela frame pairs at five epochs. States, transformed rollout vectors, sphere radii and interior distances match the existing implementation.
- [Precision regressions](../../tests/astrodynamics/navigation_ephemeris.gd) exercise identical mass and radius with opposite orbital senses, near-coincident remote origins and an inclined eccentric ellipse. At 2⁵³ seconds a 125 µs increment moved the test body 0.265708 m. A single binary64 time rounds away the increment.
- [Track regressions](../../tests/astrodynamics/navigation_tracks.gd) run three contexts concurrently, check expired builder references and provider errors, and detect a complete visit between exterior endpoints of a 120 Hz tick. The 7.5 m sphere fixture measured 0.931 nm of entry-position error and about 9.55 × 10⁻¹⁵ s of timing error. Those measurements apply to the fixture.

Run `python3 tools/verify.py --phase-timeout 0 --suite navigation_frames` and `python3 tools/check.py --phase-timeout 0 --suite navigation_ephemeris`, then repeat the latter with `--suite navigation_tracks`.

Human review is pending for the edition contract, the time-scale metadata and the provider's guarantees. Alternatives include segment-specific bounds for finite ephemeris tables and explicit inertial-axis transforms when two data sources use different conventions. A time-varying influence radius would need bounds on its own motion. This adapter does not choose between overlapping encounters or replace a multi-body integrator. Integrating a new edition into range history, physics and saved flights needs independent review and replay evidence.
