extends RefCounted

# Target-fixed frame, SI units. Axial position/velocity point outward.
# Positive pilot acceleration closes toward the port from the approach side.
const DT := 1.0 / 120.0
const MAX_ACCEL := 0.1
const PLANE_EPS_M := 1e-8
const CLEARANCE_M := 0.25


static func step(state: Dictionary, input: Dictionary, ticks := 1) -> Dictionary:
	# The caller can batch a constant acceleration only if no contact or
	# command can occur before the end of the interval.
	var dt := DT * ticks
	var next := state.duplicate(true)
	next.tick = int(state.tick) + ticks
	if state.locked or state.dwell_ticks > 0:
		# The capture joint owns translation until release.
		return next

	# Use scalar doubles even in single-precision builds. The polar fixture
	# describes the outward half-space. Keep signed coordinates after crossing.
	var x: float = state.lateral_m[0]
	var y: float = state.lateral_m[1]
	var vx: float = state.lateral_mps[0]
	var vy: float = state.lateral_mps[1]
	var z: float
	var vz: float
	if state.has("axial_m") and state.has("axial_mps"):
		z = state.axial_m
		vz = state.axial_mps
	else:
		var r: float = state.range_m
		z = sqrt(maxf(0.0, r * r - x * x - y * y))
		# At the port plane, closure alone cannot recover axial velocity.
		vz = (-state.closing_mps * r - x * vx - y * vy) / z if z > PLANE_EPS_M else 0.0

	var lateral: Array = input.get("lateral_mps2", [0.0, 0.0])
	var az := -_limit(input.get("axial_mps2", 0.0))
	var vx1 := vx + _limit(lateral[0]) * dt
	var vy1 := vy + _limit(lateral[1]) * dt
	var vz1 := vz + az * dt
	var x1 := x + (vx + vx1) * (0.5 * dt)
	var y1 := y + (vy + vy1) * (0.5 * dt)
	var z1 := z + (vz + vz1) * (0.5 * dt)
	var distance := sqrt(x1 * x1 + y1 * y1 + z1 * z1)
	var closure := -(x1 * vx1 + y1 * vy1 + z1 * vz1) / distance if distance > 0 else 0.0

	# A turning point can cross the plane even when both endpoints are clear.
	var nearest := minf(z, z1)
	if vz < 0 and vz1 > 0:
		nearest = minf(nearest, z - vz * vz / (2.0 * az))
	next.missed = nearest <= PLANE_EPS_M or (state.get("missed", false) and z1 <= CLEARANCE_M)
	next.axial_m = z1
	next.axial_mps = vz1
	next.lateral_m = [x1, y1]
	next.lateral_mps = [vx1, vy1]
	next.range_m = distance
	next.closing_mps = closure
	return next


static func _limit(value: float) -> float:
	return clampf(value, -MAX_ACCEL, MAX_ACCEL) if is_finite(value) else 0.0
