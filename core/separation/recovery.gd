extends RefCounted
## Detached hardware shares the parent solver for drag, atmosphere, canopy
## inflation, touchdown and Kepler coasts. Recovery time continues even if
## the parent is stationary, docked, or following an interbody route.

const Conic = preload("res://core/flight/conic.gd")
const Bodies = preload("res://core/flight/bodies.gd")
const Assembly = preload("res://core/structures/assembly.gd")
const Split = preload("res://core/separation/split.gd")
const TERMINAL := ["landed", "crashed"]
const AREAL_KG := 3.2
const SAMPLE_TICKS := 15


static func body(s: Dictionary, unit: Dictionary, epoch: float, pose: Dictionary) -> Dictionary:
	var f := {"primary": "vela", "id": s.fragments.size() + 1, "stage_index": s.stage, "kit_id": unit.id,
		"name": unit.name, "dry_kg": unit.dry_kg, "fuel_kg": unit.fuel_kg,
		"mass_kg": unit.dry_kg + unit.fuel_kg, "area_m2": unit.area_m2,
		"release_s": epoch, "tick": 0, "impact_mps": 0.0, "max_altitude_m": 0.0,
		"chute_area_m2": float(unit.dry_kg) / AREAL_KG, "parachute": false,
		"chute_fraction": 0.0, "armed": s.recovery_armed, "peak_pressure_pa": 0.0,
		"j_x_ns": pose.get("jx", 0.0), "j_y_ns": pose.get("jy", 0.0),
		"izz_kgm2": pose.get("izz", 0.0), "centre_x_m": pose.get("x", 0.0),
		"centre_y_m": pose.get("y", 0.0), "couple_nms": pose.get("couple", 0.0),
		"stage": 0, "stage_fuel_kg": 0.0, "throttle": 0.0, "burned_kg": 0.0}
	Split.apply(f, pose if not pose.is_empty() else s)
	f.phase = "landed" if f.altitude_m == 0.0 else "coast"
	if f.phase == "landed":
		f.horizontal_mps = 0.0
		f.vertical_mps = 0.0
	return f


static func valid(f: Variant, until: float, hz: int) -> bool:
	if not f is Dictionary or not f.get("name") is String or not f.get("parachute") is bool or not f.get("armed") is bool:
		return false
	if not Bodies.ALL.has(f.get("primary")):
		return false
	if f.get("phase") not in ["landed", "crashed", "coast", "descent", "orbit", "reentry"]:
		return false
	for key in ["id", "kit_id", "stage_index", "tick"]:
		if not Assembly.whole(f.get(key)) or f[key] < 0:
			return false
	for key in ["mass_kg", "dry_kg", "fuel_kg", "area_m2", "chute_area_m2", "release_s", "impact_mps",
			"altitude_m", "max_altitude_m", "peak_pressure_pa", "chute_fraction", "izz_kgm2"]:
		if not Assembly.number(f.get(key)) or f[key] < 0:
			return false
	for key in ["j_x_ns", "j_y_ns", "centre_x_m", "centre_y_m", "couple_nms", "angle_rad",
			"vertical_mps", "horizontal_mps", "spin_rad_s", "pitch_deg"]:
		if not Assembly.number(f.get(key)):
			return false
	for key in ["stage", "stage_fuel_kg", "throttle", "burned_kg"]:
		if not Assembly.number(f.get(key)) or f[key] != 0:
			return false
	if f.has("touch_s"):
		if not Assembly.number(f.touch_s) or f.phase not in TERMINAL or f.touch_s < f.release_s or f.touch_s > until:
			return false
	if f.release_s > until or f.max_altitude_m < f.altitude_m or f.chute_fraction > 1:
		return false
	var slack := maxf(1.0e-8, until * hz * 1.0e-15)
	if f.tick > (until - f.release_s) * hz + slack:
		return false
	if f.phase in TERMINAL and (f.altitude_m or f.vertical_mps or f.horizontal_mps):
		return false
	if f.phase not in TERMINAL and f.altitude_m <= 0:
		return false
	return absf(f.mass_kg - (f.dry_kg + f.fuel_kg)) <= 1e-6 and f.mass_kg > 0.0


static func advance(f: Dictionary, epoch: float, solver) -> void:
	if f.phase in TERMINAL:
		return
	var ticks := floori(maxf(0.0, epoch - f.release_s) * solver.HZ + 1e-9)
	var goal := ticks - ticks % SAMPLE_TICKS
	if goal <= f.tick:
		return
	if f.primary != "vela":
		_vacuum(f, goal, solver.HZ)
		return
	# A passive part has no active tanks or thrusters. Keep inert fuel as
	# cargo and scale the capsule's 1.15 Cd to an effective tumbling area.
	f.design = {"stages": [], "capsule_area_m2": f.area_m2 / 1.15, "parachute_area_m2": f.chute_area_m2}
	f.mode = "recover" if f.armed else "manual"
	solver.state = f
	while f.tick < goal and f.phase not in TERMINAL:
		var step := 0
		var angle: float = f.angle_rad
		if f.altitude_m >= solver.ATMOSPHERE_M:
			step = solver._vacuum_coast(goal - f.tick)
		if step == 0:
			step = mini(goal - f.tick, SAMPLE_TICKS - int(f.tick) % SAMPLE_TICKS)
			var remaining: float = solver._step(step * solver.DT)
			f.tick += step
			if f.phase in TERMINAL:
				f.touch_s = f.release_s + f.tick * solver.DT - remaining
			elif f.vertical_mps < 0.0:
				f.phase = "descent" if f.parachute else "reentry"
			else:
				f.phase = "coast"
		else:
			f.tick += step
			f.phase = "orbit" if solver._elements().peri >= solver.ATMOSPHERE_M else "coast"
		f.pitch_deg -= rad_to_deg(f.angle_rad - angle + f.spin_rad_s * step * solver.DT)
	f.erase("design")
	f.erase("mode")
	solver.state = {}


# Remote bodies have no atmospheric model. Follow the local Kepler arc until
# the first contact. The analytic coast leaves the last ticks for contact.
static func _vacuum(f: Dictionary, goal: int, hz: int) -> void:
	var primary: Dictionary = Bodies.ALL[f.primary]
	var mu: float = primary.mu
	var surface: float = primary.radius_m
	var angle: float = f.angle_rad
	var start: float = f.tick
	while f.tick < goal:
		var step := Conic.coast(f, goal - f.tick, mu, surface, 0.0, hz)
		if step > 0:
			f.tick += step
			f.phase = "orbit" if Conic.elements(f, mu, surface).peri >= 0.0 else "coast"
			continue
		var r: float = surface + f.altitude_m
		var u: float = f.vertical_mps
		var v: float = f.horizontal_mps
		var dt := 1.0 / hz
		var acc := v * v / r - mu / (r * r)
		var dy := dt * (u + 0.5 * dt * acc)
		var touch: bool = dy <= -f.altitude_m
		if touch:
			dt *= -f.altitude_m / dy
			dy = -f.altitude_m
		f.angle_rad += dt * v / (r + 0.5 * dy)
		f.altitude_m += dy
		f.vertical_mps += dt * acc
		f.horizontal_mps = r * v / (r + dy)
		f.max_altitude_m = maxf(f.max_altitude_m, f.altitude_m)
		f.tick += 1
		if touch:
			f.touch_s = f.release_s + (f.tick - 1.0) / hz + dt
			f.impact_mps = sqrt(f.vertical_mps ** 2 + f.horizontal_mps ** 2)
			f.phase = "landed" if 0.5 * f.impact_mps * f.impact_mps <= 0.5 * 9.80665 * 12.0 else "crashed"
			f.vertical_mps = 0.0
			f.horizontal_mps = 0.0
			break
	f.pitch_deg -= rad_to_deg(f.angle_rad - angle + f.spin_rad_s * (f.tick - start) / hz)
