# Aircraft control on the sandbox range

**Pending human review.** Review the handover behavior, the active save schema, compatibility and event timing below. This change introduces no vehicle eligibility rules, time limits, fuel grants or automatic stage changes. The [airfield proposal](aeronautics.md) describes the optional director's tuning, physical assumptions and limits.

## Pilot controls

`Runway.aircraft()` returns the [aircraft pilot](../../core/aeronautics/pilot.gd) for the selected primary. An empty range or a detached stage returns `null`. The selection chooses the display. Other flights continue to run on the shared range clock.

With Swift rolled out from the horizontal bay, the following commands deliberately stage its jet before requesting the circuit.

```gdscript
line.fly_aircraft("stage")
line.fly_aircraft("engage", {"mode": "circuit"})
```

The other modes are `cruise` and `approach`. Optional settings belong to a nested dictionary. For example, this request asks for a westbound course at 150 metres and a true airspeed of 65 metres per second.

```gdscript
line.fly_aircraft("engage", {"mode": "cruise",
	"options": {"heading_deg": 270.0, "altitude_m": 150.0, "airspeed_mps": 65.0}})
```

- A valid engagement transfers steering from an active owner. A free berthing approach first releases both primaries. A locked joint keeps control until the player explicitly releases it.
- `line.control_owner()` reports `"aircraft"` during the flight path. A request to steer, fly an ascent, arm a maneuver or form a new berthing pair validates before taking over. Changing the owner's flight path also invalidates a pending close-approach calculation.
- `line.fly_aircraft("cancel")` releases steering and angular damping. Throttle, gear, brakes and flaps stay at their current positions. Accepted manual controls take over before applying the player's input. A stage request uses the normal stage command, including ignition and separation. Stage requests with no remaining action preserve the pilot. Enabling or disabling flight analysis leaves the pilot active.
- Engagement records the current path without moving the craft. The [range](../../core/flightline/runway.gd) checks active pilot samples and controller ownership across all flights before moving any vehicle. An out-of-band change to a sampled control, clock or hardware requires a fresh command. Taking manual control releases the outdated pilot.

## Clock and checkpoints

[Flight](../../core/flightline/flight.gd) records the first phase, transitions and releases on the primary's solved sample clock, in seconds since launch. For example, `Aircraft  /  Parked` records the release tick even when a time jump continues past that sample. The remaining interval integrates with the existing brakes and throttle. The aircraft stays on its actual wheels without a ground anchor. A manual takeover records `Aircraft  /  Released`. If a command arrives during a fractional tick, the first phase and a transition on its first controller sample can share the same timestamp. Source order is retained.

The checkpoint uses `vela-workshop/5` and `flightline/5` while at least one aircraft controller is active. Only that controller's flight carries its live `aircraft` record. Other launches can still have an attitude target, ascent pilot, maneuver queue or coupled session. When the last aircraft pilot releases, existing schema selection resumes. Active attitude uses version 4, berthing history uses version 3 and ordinary flights use version 2. Version 1 remains readable.

[Records](../../core/flightline/records.gd) validates each pilot against the restored body, starting sample, latest phase and active owner. The outer schema and the presence of live records must agree. A failed load preserves the existing workshop. A completed path retains its event history, including the release time. Its transient display status returns to manual after loading.

## Reproduction

Run `python3 tools/check.py --suite aircraft_range --phase-timeout 0` for the [range tests](../../tests/aeronautics/range.gd). The four processes exercise rejected and manual inputs, pilot transfers during a firing maneuver, locked joints, stale calculations, mixed saves, fractional clocks and a full production Swift flight. They use deterministic commands without random seeds.

The reference circuit starts at range time 623.125 s. It saves and reloads through the normal file adapter in the first bank, final approach, flare and braking rollout. At flight age 60.03125 s the vehicle is three quarters of the way through a solver tick. A separate continuation with uneven durations reaches the identical flight record at 67 s.

The 120 Hz flight lifted off at age 8.358333 s, touched down at 318.108333 s, then returned control at 328.95 s during a jump to 331.125 s. Peak inward contact speed was 1.605 m/s. At the end Swift sat 565.135 m down the runway with 23.313 kg of jet fuel spent. These measurements describe this example. They set no landing or player limits.
