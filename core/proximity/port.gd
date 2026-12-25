extends RefCounted
## Adjustable example port. The default contact envelope and approach
## thruster acceleration come from the original NAV-04 teaching fixture.
const Capture = preload("res://core/capture.gd")
const Approach = preload("res://core/approach.gd")
const Vehicle = preload("res://core/flight/vehicle.gd")
const DEFAULTS := {
	"range_m": Capture.RANGE_M, "offset_m": Capture.OFFSET_M, "speed_mps": Capture.SPEED_MPS,
	"axis_deg": Capture.AXIS_DEG, "rate_deg_s": Capture.RATE_DEG_S,
	"dwell_s": float(Capture.DWELL_TICKS) / Vehicle.HZ, "rcs_mps2": Approach.MAX_ACCEL,
	"reach_m": 6.0, "release_mps": Capture.SPEED_MPS, "clearance": true,
}


static func finite(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)


static func fixture(overrides: Dictionary) -> Dictionary:
	var f := DEFAULTS.duplicate()
	for key in overrides:
		if key not in DEFAULTS:
			return {}
		if key == "clearance":
			if not overrides[key] is bool:
				return {}
		elif not finite(overrides[key]) or overrides[key] < 0:
			return {}
		f[key] = overrides[key]
	if ceili(f.dwell_s * Vehicle.HZ) < 0:
		return {}
	return f


static func reason(q: Dictionary, run: Dictionary, f: Dictionary) -> String:
	if run.missed:
		return "missed"
	if run.inhibited:
		return "released"
	if not f.clearance:
		return "clearance"
	if q.range_m > f.range_m:
		return "range"
	if absf(run.axis_error_deg) > f.axis_deg:
		return "axis"
	if absf(run.angular_rate_deg_s) > f.rate_deg_s:
		return "rate"
	if q.closing_mps < 0:
		return "receding"
	if absf(q.lateral_m) > f.offset_m:
		return "offset"
	if q.relative_mps > f.speed_mps:
		return "speed"
	return ""


static func capacity(a, fixture_data: Dictionary) -> float:
	var s: Dictionary = a.state
	if s.stage_fuel_kg <= 0.0 or s.stage >= s.design.stages.size():
		return 0.0
	return minf(fixture_data.rcs_mps2, s.design.stages[s.stage].thrust_n / s.mass_kg)


static func advisory(state: Dictionary) -> String:
	if state.locked:
		return "Locked · Coasting together"
	if state.mode == "capture":
		return "Soft capture · Damping relative motion"
	if state.mode == "abort":
		return "Abort · Retreating with the capture latch disabled"
	if state.inhibited:
		return "Released · Move clear before another approach"
	if state.missed:
		return "Missed · Retreat past the port face to retry"
	if state.rcs_mps2 <= 0:
		return "No translation thrust · Check stage and propellant"
	if state.range_m < 50.0 and state.closing_mps >= 1.0:
		return "Fast approach · Brake before contact"
	if state.closing_mps > 0 and state.stop_m >= state.range_m:
		return "Stopping distance exceeds gap"
	if state.contact_reason not in ["", "range"]:
		return "Contact · " + state.contact_reason.capitalize()
	if state.mode == "guide":
		return "Guidance · Closing on the port"
	return "Manual · " + state.mode.capitalize()
