extends RefCounted
## Surface-relative racetrack. Transitions depend on the measured track,
## runway distance, climb and actual contact, never a prerecorded timer.
const F = preload("res://core/rigid/frame.gd")
const Runway = preload("res://core/aeronautics/runway.gd")
const MODES := ["circuit", "cruise", "approach"]
const DEFAULT := {"altitude_m": 150.0, "airspeed_mps": 65.0, "heading_deg": 90.0,
	"bank_deg": 32.0, "approach_mps": 48.0, "slope_deg": 3.2, "runway": {}}
const ROUTE := ["Launch roll", "Rotate", "Climb", "Cruise", "Crosswind", "Downwind", "Base",
	"Final", "Flare", "Rollout", "Parked"]


static func settings(options: Dictionary, environment := {}, pad := {}) -> Dictionary:
	var chosen := DEFAULT.duplicate(true)
	chosen.merge(options, true)
	if chosen.size() != DEFAULT.size() or not chosen.runway is Dictionary:
		return {}
	if pad:
		var strip := Runway.from_pad(environment, pad)
		if not strip:
			return {}
		strip.merge(chosen.runway, true)
		chosen.runway = strip
	chosen.runway = Runway.resolve(chosen.runway)
	if not chosen.runway:
		return {}
	if pad and not options.has("heading_deg"):
		chosen.heading_deg = Runway.bearing_deg(chosen.runway)
	for field in DEFAULT:
		if field != "runway" and not F.number(chosen[field]):
			return {}
	if chosen.airspeed_mps <= 0.0 or chosen.approach_mps <= 0.0:
		return {}
	if chosen.slope_deg <= 0.0 or chosen.slope_deg >= 90.0:
		return {}
	return chosen


static func radius(speed: float, bank: float, gravity: float) -> float:
	var lateral := gravity * tan(bank)
	return speed * speed / lateral if lateral > 0.0 and bank < PI * 0.5 else INF


static func _angle(turn: float) -> float:
	return wrapf(turn, -PI, PI)


static func _bank(error: float, speed: float, g: float, maximum: float) -> float:
	return clampf(atan2(0.42 * speed * _angle(error), g), -maximum, maximum)


static func first(mode: String, data: Dictionary) -> String:
	if mode == "approach":
		return "Rollout" if data.on_ground else "Final"
	return "Launch roll" if data.on_ground else "Climb"


static func guide(s: Dictionary, data: Dictionary, run: Dictionary) -> Dictionary:
	var p: Dictionary = run.options
	var phase: String = run.phase
	var side := -1.0 if p.bank_deg < 0.0 else 1.0
	var limit := absf(deg_to_rad(p.bank_deg))
	var height: float = p.altitude_m
	var speed: float = p.airspeed_mps
	var slope := tan(deg_to_rad(p.slope_deg))
	var rotation: float = 1.5 * data.wing_speed_mps
	var turn_speed: float = 0.5 * (speed + p.approach_mps)
	var distance := radius(speed, limit, data.g)
	var final_radius := radius(turn_speed, limit, data.g)
	var base_gate: float = p.runway.aim_m - height / slope - 1.4 * distance
	var across: float = side * data.cross_m
	var track := fposmod(data.track * side, TAU)
	var gap: float = data.wheel_gap_m if data.wheel_gap_m != null else data.clearance_m
	var rel_height: float = height - s.altitude_m
	var acquire: bool = absf(rel_height) <= maxf(1.0, speed * 0.05)
	if phase == "Launch roll" and rotation > 0.0 and data.airspeed_mps >= rotation:
		phase = "Rotate"
	if phase == "Rotate" and not data.on_ground and gap > 0.0 and data.climb_mps > 0:
		phase = "Climb"
	if phase == "Climb" and acquire:
		phase = "Cruise"
	if run.mode == "circuit":
		if phase == "Cruise" and data.along_m >= p.runway.length_m + distance:
			phase = "Crosswind"
		if phase == "Crosswind" and track >= PI * 0.65 and track < PI:
			phase = "Downwind"
		if phase == "Downwind" and data.along_m <= base_gate:
			phase = "Base"
		if phase == "Base" and across <= final_radius + 1.2 * turn_speed:
			phase = "Final"
	var sink: float = slope * data.ground_mps
	if phase == "Final" and gap <= 2.4 * sink and data.climb_mps < 0.0:
		phase = "Flare"
	if phase in ["Final", "Flare"] and data.on_ground:
		phase = "Rollout"
	if phase == "Rollout" and data.on_ground and data.ground_mps < 0.05:
		phase = "Parked"
	var course: float = 0.0
	var bank := 0.0
	var flap := 0.0
	var gear := 1.0 if phase in ["Launch roll", "Rotate"] or gap < 6.0 else 0.0
	var climb: float = clampf(0.26 * rel_height, -0.07 * speed, 0.14 * speed)
	match phase:
		"Climb", "Cruise":
			if run.mode == "cruise" and data.course_deg != null:
				course = data.track + deg_to_rad(p.heading_deg - data.course_deg)
			else:
				course = -atan2(data.cross_m, 5.0 * speed)
			bank = _bank(course - data.track, data.ground_mps, data.g, limit)
		"Crosswind":
			bank = side * limit
			course = side * PI * 0.5
		"Downwind":
			var width := 2.7 * distance
			course = side * (PI + atan2(across - width, 5.0 * speed))
			bank = _bank(course - data.track, data.ground_mps, data.g, limit)
			if data.along_m - base_gate < 2.0 * distance:
				speed = turn_speed
		"Base":
			course = -side * PI * 0.5
			bank = _bank(course - data.track, data.ground_mps, data.g, limit)
			speed = turn_speed
		"Final", "Flare":
			gear = 1.0
			speed = p.approach_mps
			flap = 0.18
			course = -atan2(data.cross_m, 4.0 * speed)
			bank = _bank(course - data.track, data.ground_mps, data.g, limit)
			var path: float = slope * data.to_aim_m
			if path < height:
				climb = -slope * data.along_mps + 0.35 * (path - gap)
				climb = clampf(climb, -0.12 * speed, 0.12 * speed)
			if phase == "Flare":
				climb = -0.6 - 0.3 * maxf(0.0, gap)
		"Rollout", "Parked":
			gear = 1.0
			climb = 0.0
			speed = 0.0
	return {"phase": phase, "bank": bank, "climb": climb, "speed": speed, "rotation": rotation,
		"flap": flap, "gear": gear, "course": _angle(course), "radius": distance, "base_gate": base_gate}
