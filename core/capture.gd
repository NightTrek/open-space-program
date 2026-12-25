extends RefCounted

# NAV-04. All limits are inclusive. Velocities are relative to the port.
const RANGE_M := 0.25
const OFFSET_M := 0.08
const AXIS_DEG := 3.0
const SPEED_MPS := 0.20
const RATE_DEG_S := 1.0
const DWELL_TICKS := 240  # Two seconds at 120 Hz.


static func _finite(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value)


static func _pair(value: Variant) -> bool:
	return value is Array and value.size() == 2 and _finite(value[0]) and _finite(value[1])


static func eligible(state: Dictionary) -> bool:
	return reason(state).is_empty()


# Return the first failed condition for a pilot or replay diagnostic.
static func reason(state: Dictionary) -> String:
	if state.get("missed", false):
		return "missed"
	if not state.get("clearance") is bool or not state.clearance:
		return "clearance"
	if not _finite(state.get("range_m")) or state.range_m < 0 or state.range_m > RANGE_M:
		return "range"
	if not _finite(state.get("axis_error_deg")) or absf(state.axis_error_deg) > AXIS_DEG:
		return "axis"
	if not _finite(state.get("angular_rate_deg_s")) or absf(state.angular_rate_deg_s) > RATE_DEG_S:
		return "rate"
	if not _finite(state.get("closing_mps")) or state.closing_mps < 0:
		return "receding"
	if not _pair(state.get("lateral_m")) or not _pair(state.get("lateral_mps")):
		return "geometry"
	var p: Array = state.lateral_m
	var v: Array = state.lateral_mps
	var offset_sq: float = float(p[0]) * p[0] + float(p[1]) * p[1]
	if offset_sq > OFFSET_M * OFFSET_M:
		return "offset"
	var r: float = state.range_m
	var axial_sq := r * r - offset_sq
	if axial_sq < 0:
		return "geometry"

	# Closure is -dot(position, velocity) / range, not axial speed.
	# At the port plane closure alone cannot recover normal velocity.
	var axial_speed: float
	if state.has("axial_mps"):
		if not _finite(state.axial_mps):
			return "geometry"
		axial_speed = state.axial_mps
	elif offset_sq == 0.0:
		axial_speed = -state.closing_mps
	elif axial_sq > 0.0:
		var dot_pv: float = float(p[0]) * v[0] + float(p[1]) * v[1]
		axial_speed = -(r * state.closing_mps + dot_pv) / sqrt(axial_sq)
	else:
		return "geometry"
	var speed_sq: float = axial_speed * axial_speed + float(v[0]) * v[0] + float(v[1]) * v[1]
	if not is_finite(speed_sq) or speed_sq > SPEED_MPS * SPEED_MPS or state.closing_mps > SPEED_MPS:
		return "speed"
	return ""


# Call after Approach.step. The motion solver advances the clock and holds the
# joint pose while latched. Preserve the completed tick and any extension data.
static func step(state: Dictionary, abort_requested: bool) -> Dictionary:
	var next := state.duplicate(true)
	if state.locked:
		return next  # Only an undock command can release a hard lock.
	var tick := int(state.tick)
	var previous := int(state.get("capture_tick", tick - 1))
	next.capture_tick = tick
	if abort_requested or not eligible(state) or tick <= 0:
		next.dwell_ticks = 0
		return next
	if tick == previous:
		return next
	var dwell := int(state.dwell_ticks)
	if previous != tick - 1 or dwell < 0 or dwell >= DWELL_TICKS:
		dwell = 0
	next.dwell_ticks = dwell + 1
	next.locked = next.dwell_ticks == DWELL_TICKS

	# The constrained coupler removes a constant fraction of the original
	# relative velocity each tick, reaching zero exactly at hard lock.
	var scale := float(DWELL_TICKS - next.dwell_ticks) / (DWELL_TICKS - dwell)
	next.closing_mps *= scale
	next.angular_rate_deg_s *= scale
	for i in 2:
		next.lateral_mps[i] *= scale
	if next.has("axial_mps"):
		next.axial_mps *= scale
	return next
