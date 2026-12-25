# Power and telemetry

**Pending human review.** This optional inspector demonstrates [SYS-01 and the telemetry part of FIELD-01](../05-expeditions.md). A dead battery interrupts the modeled radio. The player can still fly, log a reading, trade and visit the surface. Recorded science power states describe the circumstances of acquisition. There is no life support penalty, progression requirement, score, price, limit on observations or maximum elapsed time. Leave these aids optional or remove the inspector and its own save section to return to unrestricted flight. A later proposal could connect served power to actual hardware and crew. Compare an eclipse journey with and without those consequences before considering that change.

## Try it

In the Systems view turn off the antenna and record an observation. Advance a minute. The reading stays aboard. Turn the antenna back on and inspect the path. On a powered pass above Cairn, the sent fraction rises and a receipt appears after transmission and any selected propagation delay. Leave Loom on to extend coverage past the direct horizon. Another vessel with its relay switch on can also bridge the gap. A science switch command expires if its validity interval elapses before reception. Local switches act immediately.

| Example | Value and rationale |
| --- | --- |
| Battery and generation | The SYS-01 example starts with 36 kJ. An illustrative 180 W array can recharge it in sunlight. Increasing capacity adds no charge. Removing a charged section records its energy separately. |
| Loads | Command and life support draw 20 W and 25 W at rank 0. Radio draws 35 W at rank 1 and science draws 20 W at rank 2. These sum to the SYS-01 example of 100 W. Lower ranks draw first and equal ranks share by demand. Edit any of these defaults. |
| Link | Illustrative X band, 128 kbit/s and 60 billion m of reach per endpoint. The distance covers the nominal Orra route. A path needs a common band, pointed antennas, range at both ends, line of sight and supplied radio power. Cairn and Loom model externally powered installations. |
| Data | The editable example survey is 65,536 bytes. A science switch uplink uses a 1,024-bit control packet. Its suggested 120 s validity window can be changed. Light delay uses the SI speed of light, 299,792,458 m/s. |
| Time | The two advance buttons request 60 or 600 campaign seconds for inspecting eclipse events. The fleet owns time and can choose any interval. All numeric defaults except the physical constant are illustrative design choices. |

## Integration

Create one `Network` from `core/relay/network.gd` per fleet. It starts at second zero. Advance an empty network to the campaign epoch when initializing an older save. Register vessels at the current epoch using a stable pod tag. Refresh each track after changing courses, after changing the local flight state and at campaign boundaries. Schedule a route before advancing over its future legs so that its ephemeris is available throughout the interval.

```gdscript
network.register(tag, ship, route, clock_s)
network.track_loom(loom, clock_s)
network.track(tag, ship, route, clock_s)
network.advance_to(next_epoch_s)
var report := network.inspect(tag)
network.observe("expedition/7/salt/2", tag, "Spectrum", {
    "site": "Brine Cut", "calibration": "lamp 3", "method": "Reflectance",
    "sample_kg": 0.8, "provenance": "field case 2", "size_bytes": 32000})
```

The observation identifier is the idempotency key. A repeat with identical details returns the original record. Conflicting data are rejected. The record carries instrument, vessel, acquisition epoch, local body, altitude, angle, illumination, science power and caller-supplied field metadata. A landing party can forward a field measurement through its carrier. The carrier remains the radio location while the lander is detached. A mass mentioned in the data does not move a specimen. Physical custody and discovery rewards belong to the surface and campaign ledgers.

Call `snapshot()` and `restore(data, epoch_s)` with full-precision JSON. Restore checks tracks, equipment, the joule balance, queue ownership, identities, paths and timestamps before replacing live state. The fleet must separately match the registered tags to live ships and update tracks from verified vehicle and route states. This consistency check cannot authenticate a fabricated history.

The Control at `client/relay/dashboard.gd` accepts `present(world)` with `selected`, `pod_tag(index)`, `network` and synchronous `telemetry(kind, args)`. The host forwards telemetry to `network.submit(tag, kind, args)`, returning a dictionary with `ok`, `reason` and an ID for new observations and commands. The view emits `navigate(page)`, `jump(seconds)` and `message(text)`.

| Kind | Arguments |
| --- | --- |
| power | Solar W, capacity J, dictionary of loads keyed by command, life, radio and science. All fields are applied together. |
| load | Key, watts, whole priority, enabled |
| array or battery | Solar W or capacity J |
| radio | Enabled, repeater, pointed, range m, bit/s, band |
| loom or delay | Fleet-wide enabled flag |
| observe | Instrument and whole bytes |
| remote | Science enabled and absolute expiry in campaign seconds |

## Model and boundaries

The orbital data come from [Meridian voyages](routes.md). Nonrotating Cairn is on Vela at longitude zero. The initial Loom track uses the station's 200 km altitude and 0.75 radian longitude. The flight projection extrapolates the current local angular rate at fixed radius between updates, so refresh it during powered flight and maneuvers. Transfer positions follow the committed conics. The schematic expands the orbit to separate the markers.

Parallel stellar rays behind the current primary define a cylindrical umbra. A circular eclipse spans twice the arcsine of the body-to-orbit radius ratio. Divide that angle by the relative angular speed to get night duration. The model uses Vela's stellar direction at Skein, continuous sunlight on the stellar cruise and mean longitude on repetitive phasing ellipses. It omits secondary eclipses, penumbra, solar distance losses and panel orientation. Nonrepeating local conics bracket lighting changes at intervals derived from peak angular speed and refine by bisection. The power solver integrates partial light intervals and evaluates whole dawn-to-dawn cycles with a clipped affine map. Generated energy plus initial charge equals charge, consumption, removed energy and curtailed surplus. Unsatisfied demand is tracked independently.

Paths minimize the estimated sum of hop airtime and optional light delay, with stable IDs for ties. Each hop uses its slower endpoint. Repeated links share serial airtime within one observation. Different senders have independent channels. A switch uplink commits its packet on dispatch and applies at reception if still valid. Disabling an antenna before a downlink finishes leaves its remaining bits queued. Once the final bit has departed, propagation uses the predicted moving endpoints. There is no contention model or separate onboard relay storage.

Circular same-body contact events use analytic horizon and range angles. Other edges use angular sampling and refine detected transitions to numerical precision. Very short grazing contacts between samples may be missed. The scheduler skips impossible periods using range bounds, the sum of available repeater horizon angles and a conservative relative speed bound. It can skip quiet coasts without iterating once per orbit. A busy link can still entail work proportional to the number of contact events. Idle uplinks never issue steering commands or modify balances.

Run `godot --headless -s tests/relay.gd` and `godot --headless -s tests/relay_ui.gd`. The latter also accepts `-- --preview` on a graphical display to save example screens under `user://`. Tests exercise the exact 360 s depletion, tied loads, relay geometry, interrupted transmissions, expiry, corrupt archives and a multi-pass interplanetary delivery across save and time partitions.
