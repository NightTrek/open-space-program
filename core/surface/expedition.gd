extends RefCounted
## A terminal descent, boots and rover traverse, then the ascent handoff.
## The host owns the orbital arcs. All motion here uses Skein's local tangent frame.
const Terrain = preload("res://core/surface/terrain.gd")
const Schema = preload("res://core/surface/schema.gd")
const HZ := Schema.HZ
const DT := 1.0 / HZ
const RADIUS_M := 300000.0
const MU := 1.35e11
const THRUST_N := 4500.0
const EXHAUST_MPS := 3200.0
const HANDOFF_M := Schema.HANDOFF_M
const PILOT_KG := Schema.PILOT_KG
const ROVER_KG := Schema.ROVER_KG
const BEACON_KG := Schema.BEACON_KG
const HATCH := Vector2(2.0, 2.55)
const GARAGE := Vector2(3.35, 3.15)

var terrain := Terrain.new()
# A named operator brings a suit and any hand tools. Without one the
# standard 100 kg remote field unit leaves the lander for a survey.
var operator_kg := 0.0
var state: Dictionary
var _schema: Dictionary


func _init() -> void:
	configure()
	_schema = state.duplicate(true)


func configure(dry_kg := 600.0, fuel_kg := 300.0, site := {}, has_rover := true, has_beacon := true) -> bool:
	if not is_finite(dry_kg) or not is_finite(fuel_kg) or fuel_kg < 0:
		return false
	if dry_kg < Schema.kit_mass(has_rover, has_beacon) or not is_finite(dry_kg + fuel_kg):
		return false
	if site.is_empty():
		site = {"schema": Terrain.ID, "taken": {}, "surveys": [], "beacons": [], "rovers": []}
	if not Schema.valid_site(site):
		return false
	state = {
		"schema": "skein/1", "site": site.duplicate(true), "dry_kg": dry_kg,
		"start_fuel_kg": fuel_kg, "fuel_kg": fuel_kg, "spent_kg": 0.0,
		"phase": "descent", "elapsed_s": 0.0, "tick": 0, "remainder_s": 0.0,
		"x": 0.0, "z": 0.0, "y": HANDOFF_M, "vx": 0.0, "vz": 0.0, "vertical_mps": -5.0,
		"impact_mps": 0.0, "guided": true, "throttle": 0.0, "applied": 0.0,
		"px": 0.0, "pz": 0.0, "p_vx": 0.0, "p_vz": 0.0, "yaw": 0.0,
		"has_rover": has_rover, "has_beacon": has_beacon,
		"rover_deployed": false, "rx": 0.0, "rz": 0.0, "rover_yaw": 0.0,
		"walk_m": 0.0, "drive_m": 0.0, "route": "", "target": 0,
		"samples": {}, "sample_kg": 0.0, "stowed_kg": 0.0, "beacon": {},
	}
	return true


func snapshot() -> Dictionary:
	return state.duplicate(true)


func site_snapshot() -> Dictionary:
	var site: Dictionary = state.site.duplicate(true)
	if not state.beacon.is_empty():
		site.beacons.append(state.beacon.duplicate(true))
	if state.rover_deployed:
		site.rovers.append({"x": state.rx, "z": state.rz, "yaw": state.rover_yaw})
	return site


func restore(data: Variant) -> bool:
	if data is Dictionary and not data.has("has_rover") and not data.has("has_beacon"):
		# Standalone skein/1 field snapshots always began with both items.
		data = data.duplicate(true)
		data.has_rover = true
		data.has_beacon = true
	if not Schema.valid(data, _schema, terrain):
		return false
	state = data.duplicate(true)
	state.tick = int(state.tick)
	state.target = int(state.target)
	return true


# Mission total including an exterior pilot and field samples. Deployed hardware
# is in the site inventory until recovered. Only the aboard subset accelerates.
func mass_kg() -> float:
	return state.dry_kg + state.fuel_kg + state.sample_kg \
			- (BEACON_KG if not state.beacon.is_empty() else 0.0) \
			- (ROVER_KG if state.rover_deployed else 0.0)


func craft_mass_kg() -> float:
	var outside_kg := operator_kg if operator_kg > 0 else PILOT_KG
	return mass_kg() - (outside_kg + state.sample_kg - state.stowed_kg if outside() else 0.0)


func outside() -> bool:
	return state.phase in ["eva", "rover"]


func flying() -> bool:
	return state.phase in ["descent", "ascent"]


func radar_m() -> float:
	return maxf(0.0, state.y - terrain.height(state.x, state.z))


func gravity() -> float:
	return MU / pow(RADIUS_M + state.y, 2.0)


func position() -> Vector2:
	return Vector2(state.px, state.pz) if outside() else Vector2(state.x, state.z)


func hatch() -> Vector2:
	return Vector2(state.x, state.z) + HATCH


func target() -> Dictionary:
	return Terrain.OUTCROPS[state.target]


func target_position() -> Vector2:
	return Vector2(target().x, target().z)


func rover_position() -> Vector2:
	if state.rover_deployed:
		return Vector2(state.rx, state.rz)
	return Vector2(state.x, state.z) + GARAGE


func command(id: String, value := 0.0) -> bool:
	if not is_finite(value):
		return false
	if state.phase == "departed":
		if id != "reland":
			return false
		# Preserve velocity and fuel. Guidance will arrest the fall if it can.
		state.phase = "descent"
		state.guided = true
		return true
	match id:
		"guide", "manual", "throttle", "cut":
			if not flying():
				return false
			state.guided = id == "guide"
			if id == "throttle":
				state.throttle = clampf(value, 0.0, 1.0)
			elif id == "cut":
				state.throttle = 0.0
		"ascend":
			if state.phase != "landed" or state.fuel_kg <= 0.0:
				return false
			state.phase = "ascent"
			state.guided = true
		"eva":
			if state.phase not in ["landed", "rover"]:
				return false
			var door := hatch() if state.phase == "landed" else rover_position() + Vector2(1.25, 0)
			_swap("eva", door)
		"board", "rover", "sample", "go":
			if id == "rover" and not state.has_rover:
				return false
			if id == "rover" and state.phase == "landed":
				_swap("eva", hatch())
			if not outside() or (id == "rover" and state.phase == "rover"):
				return false
			if id == "sample" and target().id in state.site.taken:
				return false
			state.route = id
			_arrive()
		"stop":
			if not outside():
				return false
			state.route = ""
		"target":
			if int(value) != value or value < 0 or value >= Terrain.OUTCROPS.size():
				return false
			state.target = int(value)
			if state.route in ["go", "sample"]:
				state.route = ""
		"beacon":
			if not outside() or not state.has_beacon or not state.beacon.is_empty():
				return false
			state.beacon = {"x": state.px - 1.0, "z": state.pz, "tick": state.tick}
		"survey":
			var p := position()
			state.site.surveys.append({"x": p.x, "z": p.y, "tick": state.tick,
				"height_m": terrain.height(p.x, p.y), "slope_deg": terrain.slope_deg(p.x, p.y)})
		_:
			return false
	return true


func _swap(phase: String, pos: Vector2) -> void:
	state.phase = phase
	state.px = pos.x
	state.pz = pos.y
	state.p_vx = 0.0
	state.p_vz = 0.0
	state.route = ""


func _destination() -> Vector2:
	match state.route:
		"board":
			return hatch()
		"rover":
			return rover_position()
	return target_position()


func _arrive() -> bool:
	# Walking or driving closes the distance before using the arm or airlock.
	var reach := 1.6 if state.phase == "eva" else 2.15
	if position().distance_to(_destination()) > reach:
		return false
	match state.route:
		"board":
			if state.phase == "rover":
				state.rover_deployed = false
			state.stowed_kg = state.sample_kg
			_swap("landed", hatch())
		"rover":
			var car := rover_position()
			_swap("rover", car)
			state.yaw = state.rover_yaw
			state.rover_deployed = true
			state.rx = car.x
			state.rz = car.y
		"sample":
			var deposit := target()
			# Another expedition may have reached the same outcrop in transit.
			if not state.site.taken.has(deposit.id):
				state.samples[deposit.id] = deposit.kg
				state.site.taken[deposit.id] = deposit.kg
				state.sample_kg += deposit.kg
	state.route = ""
	state.p_vx = 0.0
	state.p_vz = 0.0
	return true


# Returns elapsed simulation time for the host's fleet clock. Fractional tick
# credit is saved. An idle traverse can coast for any number of ticks in O(1).
func advance(seconds: float, axes := Vector2.ZERO, trim := 0.0) -> float:
	if not is_finite(seconds) or seconds <= 0 or not axes.is_finite() or not is_finite(trim):
		return 0.0
	if state.phase == "departed":
		return 0.0
	var pending: float = state.remainder_s + seconds
	var ticks := floori(pending * HZ + 1e-9)
	var start: float = state.elapsed_s
	state.remainder_s = maxf(0.0, pending - ticks * DT)
	axes = axes.limit_length()
	while ticks > 0:
		if flying():
			_fly(axes, trim)
		elif outside() and (not axes.is_zero_approx() or state.route or state.p_vx or state.p_vz):
			_traverse(axes)
		else:
			state.tick += ticks
			break
		state.tick += 1
		ticks -= 1
		if state.phase == "departed":
			state.remainder_s = 0.0
			break
	state.elapsed_s = state.tick * DT + state.remainder_s
	return state.elapsed_s - start


func _fly(axes: Vector2, trim: float) -> void:
	var g := gravity()
	var mass := craft_mass_kg()
	var upward: float
	if not is_zero_approx(trim):
		state.guided = false
		state.throttle = clampf(state.throttle + trim * DT * 0.55, 0, 1)
	if state.guided:
		# Follow a constant-braking speed curve. Near the deck target a slow settling speed.
		var desired := -sqrt(0.25 + 0.55 * radar_m()) if state.phase == "descent" else 12.0
		upward = clampf(mass * (g + 1.7 * (desired - state.vertical_mps)), 0.0, THRUST_N)
		state.throttle = minf(upward / THRUST_N, 1.0)
		if axes.is_zero_approx():
			axes = -Vector2(state.vx, state.vz).limit_length() * 0.7
	else:
		upward = state.throttle * THRUST_N
	var thrust := Vector3(axes.x * THRUST_N * 0.55, upward, axes.y * THRUST_N * 0.55)
	thrust = thrust.limit_length(minf(THRUST_N, state.fuel_kg * EXHAUST_MPS / DT))
	var burn := minf(state.fuel_kg, thrust.length() * DT / EXHAUST_MPS)
	state.fuel_kg -= burn
	state.spent_kg = state.start_fuel_kg - state.fuel_kg
	state.applied = thrust.length() / THRUST_N
	var a := thrust / (mass - 0.5 * burn)
	a.y -= g
	state.x += (state.vx + 0.5 * a.x * DT) * DT
	state.z += (state.vz + 0.5 * a.z * DT) * DT
	var prior_y: float = state.y
	state.y += (state.vertical_mps + 0.5 * a.y * DT) * DT
	state.vx += a.x * DT
	state.vz += a.z * DT
	state.vertical_mps += a.y * DT
	var ground := terrain.height(state.x, state.z)
	if state.y <= ground:
		# Dissipative point contact. Report actual speed, without a damage rule.
		state.impact_mps = Vector3(state.vx, state.vertical_mps, state.vz).length()
		state.y = ground
		state.vx = 0.0
		state.vz = 0.0
		state.vertical_mps = 0.0
		state.phase = "landed"
		state.applied = 0.0
		state.throttle = 0.0
	elif state.y >= HANDOFF_M and state.vertical_mps > 0.0 and (prior_y < HANDOFF_M or state.phase == "ascent"):
		state.phase = "departed"
		state.applied = 0.0


func _traverse(axes: Vector2) -> void:
	var p := position()
	var driving: bool = state.phase == "rover"
	var speed := 9.0 if driving else 2.25
	if not axes.is_zero_approx():
		state.route = ""
	elif state.route:
		if _arrive():
			return
		var distance := p.distance_to(_destination())
		speed = minf(speed, sqrt(2.0 * 1.2 * maxf(0, distance - 1.0)))
		axes = p.direction_to(_destination())
	var v := Vector2(state.p_vx, state.p_vz)
	var slope := terrain.gradient(p.x, p.y)
	var direction := axes if axes.length_squared() > 0 else v.normalized()
	var grade := sqrt(1.0 + pow(slope.dot(direction), 2))
	# Horizontal projection shortens at constant surface speed. Motor and boots
	# use a friction-limited acceleration with a lower normal force on slopes.
	var traction := (1.7 if driving else 2.9) * gravity() / grade
	var next := v.move_toward(axes * speed / grade, traction * DT)
	var delta := (v + next) * (0.5 * DT)
	state.px += delta.x
	state.pz += delta.y
	state.p_vx = next.x
	state.p_vz = next.y
	if not next.is_zero_approx():
		state.yaw = atan2(next.x, next.y)
	if driving:
		state.drive_m += delta.length() * grade
		state.rx = state.px
		state.rz = state.pz
		state.rover_yaw = state.yaw
	else:
		state.walk_m += delta.length() * grade
	if state.route:
		_arrive()
