extends RefCounted
## Carrier aircraft in Vela's local tangent frame. Public data are plain
## JSON values, with SI units except explicitly labelled display degrees.
const Aero = preload("res://core/aviation/aero.gd")
const Axes = preload("res://core/aviation/axes.gd")
const Contact = preload("res://core/aviation/contact.gd")
const Pilot = preload("res://core/aviation/pilot.gd")
const Flight = preload("res://core/flight/vehicle.gd")
const HZ := Flight.HZ
const DT := Flight.DT
const VERSION := "vela-aviation/1"
const DECKS := [
	{"id": "cairn", "name": "Cairn", "center_m": [0.0, 0.0, 8.0],
		"length_m": 520.0, "width_m": 68.0, "heading_deg": 0.0},
	{"id": "shoal", "name": "Shoal", "center_m": [5600.0, -1800.0, 8.0],
		"length_m": 520.0, "width_m": 68.0, "heading_deg": 0.0},
	{"id": "alder", "name": "Alder", "center_m": [6900.0, 1300.0, 8.0],
		"length_m": 520.0, "width_m": 68.0, "heading_deg": 0.0}]
const DEFAULTS := {
	"dry_kg": 2080.0, "equipment_kg": 120.0, "payload_kg": 500.0, "fuel_kg": 300.0,
	"wing_m2": 36.0, "tail_m2": 7.2, "fin_m2": 4.6, "span_m": 16.0, "float_m2": 7.2,
	"drag_m2": 0.88, "thrust_n": 8500.0, "exhaust_mps": 46000.0,
	"inertia_kgm2": [9800.0, 12500.0, 19200.0], "wind_mps": [0.0, 0.0, 0.0],
	"cruise_m": 150.0, "cruise_mps": 56.0, "decks": DECKS,
}
var state := {}
var reason := ""


static func _finite(x: Variant) -> bool:
	return (x is int or x is float) and is_finite(x)


static func _vector(v: Variant, n := 3) -> bool:
	if not v is Array or v.size() != n:
		return false
	var magnitude_sq := 0.0
	for x in v:
		if not _finite(x):
			return false
		magnitude_sq += float(x) * x
	return is_finite(magnitude_sq)


static func _valid(design: Dictionary) -> bool:
	if not design.has_all(DEFAULTS.keys()) or design.size() != DEFAULTS.size():
		return false
	for key in DEFAULTS:
		if key in ["decks", "inertia_kgm2", "wind_mps"]:
			continue
		if not _finite(design[key]) or design[key] < 0:
			return false
	for key in ["dry_kg", "wing_m2", "exhaust_mps", "span_m"]:
		if design[key] <= 0.0:
			return false
	if not _vector(design.inertia_kgm2) or not _vector(design.wind_mps):
		return false
	for axis in design.inertia_kgm2:
		if axis <= 0.0:
			return false
	if not design.decks is Array or design.decks.is_empty():
		return false
	var seen := {}
	for deck in design.decks:
		if not deck is Dictionary or not deck.get("id") is String or deck.id.is_empty() or seen.has(deck.id):
			return false
		if not deck.get("name") is String or not _vector(deck.get("center_m")) or not _finite(deck.get("heading_deg")):
			return false
		for dim in ["length_m", "width_m"]:
			if not _finite(deck.get(dim)) or deck[dim] <= 0:
				return false
		seen[deck.id] = true
	return is_finite(design.dry_kg + design.fuel_kg + design.equipment_kg + design.payload_kg)


func _reject(message: String) -> bool:
	reason = message
	return false


func configure(options: Dictionary = {}) -> bool:
	var d := DEFAULTS.duplicate(true)
	d.merge(options.duplicate(true), true)
	if not _valid(d):
		return _reject("Invalid airframe, atmosphere or deck measurements.")
	var mass: float = d.dry_kg + d.equipment_kg + d.payload_kg + d.fuel_kg
	var home: Dictionary = d.decks[0]
	var start := Axes.add(home.center_m, Contact.along(home), -0.43 * home.length_m)
	start[2] += 1.9 - mass * 9.375 / 530000.0
	var heading := deg_to_rad(home.heading_deg)
	state = {
		"schema": VERSION, "frame": "vela-cairn-local", "design": d, "tick": 0,
		"elapsed_s": 0.0, "partial_tick": 0.0, "position_m": start,
		"attitude": [0.0, 0.0, -sin(heading * 0.5), cos(heading * 0.5)],
		"previous_position_m": start.duplicate(),
		"previous_attitude": [0.0, 0.0, -sin(heading * 0.5), cos(heading * 0.5)],
		"velocity_mps": [0.0, 0.0, 0.0], "rates_rad_s": [0.0, 0.0, 0.0],
		"wind_mps": d.wind_mps.duplicate(), "mass_kg": mass, "fuel_kg": d.fuel_kg,
		"equipment_kg": d.equipment_kg, "payload_kg": d.payload_kg,
		"burned_kg": 0.0, "delivered_kg": 0.0, "recovered_kg": 0.0, "lost_hardware_kg": 0.0,
		"delivery_deck": "", "decks": d.decks.duplicate(true), "departure": 0,
		"destination": mini(1, d.decks.size() - 1), "deck_id": home.id, "surface": "deck",
		"departure_sign": 1.0, "approach_sign": 1.0, "sea_departure": false,
		"mode": "manual", "leg": "parked", "guided": false, "engine_ok": true,
		"secured": false, "auto_secure": false,
		"anchor_impulse_ns": [0.0, 0.0, 0.0], "anchor_angular_impulse_nms": [0.0, 0.0, 0.0],
		"flight_active": false, "stopped": true, "stall_demo": false, "stalled": false,
		"stall_count": 0, "touchdown_mps": 0.0, "hold_height_m": start[2],
		"pitch_trim": 0.0, "hold_heading_deg": home.heading_deg, "hold_speed_mps": d.cruise_mps,
		"throttle": 0.0, "brake": 1.0, "gear": 1.0, "gear_setting": 1.0,
		"flaps": 0.0, "flap_setting": 0.0, "elevator": 0.0, "aileron": 0.0, "rudder": 0.0,
		"thrust_n": 0.0, "rpm": 0.0, "prop_angle_rad": 0.0,
		"lift_n": 0.0, "drag_n": 0.0, "normal_n": mass * 9.375, "displaced_m3": 0.0,
		"compression_m": mass * 9.375 / 530000.0, "load_g": 1.0, "peak_load_g": 1.0,
	}
	reason = ""
	_readouts()
	return true


func _secure(contact: Dictionary) -> void:
	# The deck rig or rescue tender absorbs momentum at the contact point.
	# Hold this exact pose under external support, including during unloading.
	var s := state
	for i in 3:
		s.anchor_impulse_ns[i] = -s.mass_kg * s.velocity_mps[i]
		s.anchor_angular_impulse_nms[i] = -s.design.inertia_kgm2[i] * s.rates_rad_s[i]
	s.velocity_mps = [0.0, 0.0, 0.0]
	s.rates_rad_s = [0.0, 0.0, 0.0]
	s.previous_position_m = s.position_m.duplicate()
	s.previous_attitude = s.attitude.duplicate()
	s.throttle = 0.0
	s.rpm = 0.0
	s.brake = 1.0
	s.gear_setting = s.gear
	s.flap_setting = s.flaps
	s.stalled = false
	s.stall_demo = false
	s.stopped = true
	s.surface = contact.surface
	s.deck_id = contact.deck_id
	s.leg = "parked"
	s.secured = true


func _manual() -> void:
	state.secured = false
	state.mode = "manual"
	state.leg = "manual"
	state.stall_demo = false


func _direction() -> void:
	var deck: Dictionary = state.decks[state.destination]
	var delta := Axes.subtract(deck.center_m, state.position_m)
	state.approach_sign = 1.0 if Axes.dot(Contact.along(deck), delta) >= 0.0 else -1.0
	var forward: Array = Axes.basis(state.attitude)[0]
	state.departure_sign = 1.0 if Axes.dot(Contact.along(state.decks[state.departure]), forward) >= 0.0 else -1.0


func _guide() -> void:
	state.secured = false
	state.mode = "guide"
	if state.surface == "air":
		if state.leg != "recover":
			state.leg = "crossing"
	else:
		state.leg = "departure"
		state.flight_active = false
		state.sea_departure = state.surface == "water"
		state.pitch_trim = 0.0
		for i in state.decks.size():
			if state.decks[i].id == state.deck_id:
				state.departure = i
	_direction()


func command(id: String, value := 0.0) -> bool:
	if state.is_empty() or not is_finite(value):
		return _reject("An initialized aircraft and finite control are required.")
	var s := state
	match id:
		"secure":
			if not s.secured:
				var present := Contact.loads(s, Axes.basis(s.attitude))
				if present.surface == "air":
					return _reject("Secure the aircraft in contact with a deck or the water.")
				_secure(present)
		"release":
			if s.secured:
				_manual()
		"auto_secure":
			s.auto_secure = value != 0.0
		"manual":
			_manual()
		"guide", "stall_demo":
			_guide()
			s.stall_demo = id == "stall_demo"
		"return":
			s.destination = 0
			_guide()
		"destination", "divert":
			var index := mini(2, s.decks.size() - 1) if id == "divert" else int(value)
			if index < 0 or index >= s.decks.size() or (id == "destination" and value != index):
				return _reject("Unknown receiving deck.")
			s.destination = index
			_direction()
			if id == "divert":
				_guide()
		"height", "heading", "speed":
			if id == "speed" and value < 0:
				return _reject("Airspeed is a magnitude.")
			if s.mode != "easy":
				command("easy")
			if id == "height":
				s.hold_height_m = value
			elif id == "heading":
				s.hold_heading_deg = fposmod(value, 360.0)
			else:
				s.hold_speed_mps = value
		"easy", "glide", "water":
			if s.surface != "air":
				_guide()
			s.mode = id
			if id == "glide":
				s.throttle = 0.0
			s.hold_heading_deg = s.heading_deg
			s.hold_height_m = s.position_m[2] + (s.design.cruise_m if s.surface != "air" else 0.0)
			s.hold_speed_mps = s.airspeed_mps if s.surface == "air" else s.design.cruise_mps
			s.leg = "hold" if s.surface == "air" else "departure"
			s.stall_demo = false
		"fail", "restart":
			s.engine_ok = id == "restart"
			s.throttle = 0.0
			s.thrust_n = 0.0
			if not s.engine_ok and s.mode != "manual" and s.surface == "air":
				s.mode = "glide"
				s.hold_heading_deg = s.heading_deg
		"throttle", "brake", "flaps", "gear", "elevator", "aileron", "rudder":
			var signed_axis := id in ["elevator", "aileron", "rudder"]
			if value < (-1 if signed_axis else 0) or value > 1:
				return _reject("Control is outside its normalized travel.")
			_manual()
			if id == "flaps":
				s.flap_setting = value
			elif id == "gear":
				s.gear_setting = value
			else:
				s[id] = value
		"wind_x", "wind_y", "wind_z":
			var wind: Array = s.wind_mps.duplicate()
			wind[["wind_x", "wind_y", "wind_z"].find(id)] = value
			if not _vector(wind) or not _vector(Axes.subtract(s.velocity_mps, wind)):
				return _reject("The wind vector exceeds the numerical range.")
			s.wind_mps = wind
		"deliver", "recover":
			var destination := "deck" if id == "deliver" else "water"
			var present := Contact.loads(s, Axes.basis(s.attitude))
			if present.surface != destination or s.payload_kg <= 0:
				return _reject("No onboard cargo at this handoff surface.")
			s.mass_kg -= s.payload_kg
			if id == "deliver":
				s.delivered_kg += s.payload_kg
				s.delivery_deck = present.deck_id
			else:
				s.recovered_kg += s.payload_kg
			s.payload_kg = 0.0
		"jettison":
			if s.equipment_kg <= 0.0:
				return _reject("The detachable module is already gone.")
			s.lost_hardware_kg += s.equipment_kg
			s.mass_kg -= s.equipment_kg
			s.equipment_kg = 0.0
		_:
			return _reject("Unknown flight control.")
	reason = ""
	_readouts()
	return true


func _readouts() -> void:
	var s := state
	var axes := Axes.basis(s.attitude)
	var relative := Axes.subtract(s.velocity_mps, s.wind_mps)
	var flow := Axes.body(axes, relative)
	_kinematics(axes, flow)
	s.elapsed_s = s.tick * DT
	s.guided = s.mode != "manual"
	s.altitude_m = s.position_m[2]
	s.phase = "secured" if s.secured else (s.leg if s.guided else s.surface)
	var dest: Dictionary = s.decks[s.destination]
	var delta := Axes.subtract(dest.center_m, s.position_m)
	s.distance_m = sqrt(delta[0] * delta[0] + delta[1] * delta[1])
	s.thrust_n = s.available_thrust_n * s.throttle
	s.mass_flow_kg_s = s.thrust_n / s.design.exhaust_mps
	var peak: float = Aero.wing(Aero.STALL, s.flaps, s.mach).cl
	var capacity: float = s.air_density * s.design.wing_m2 * peak
	s.stall_speed_mps = sqrt(2.0 * s.mass_kg * 9.375 / capacity) if capacity > 0 else 0.0
	s.advisory = _advisory()


func _advisory() -> String:
	var s := state
	if s.secured:
		return "Secured to the deck" if s.surface == "deck" else "Moored to a rescue tender"
	if s.stalled:
		return "Stall · Ease the elevator and lower the nose"
	if s.surface == "water" and s.mass_kg > s.design.float_m2 * Contact.FLOAT_DEPTH * Contact.RHO:
		return "Float displacement below current mass"
	if not s.engine_ok or s.fuel_kg <= 0:
		return "Engine out · Protect glide speed" if s.surface == "air" else "No engine power"
	if s.surface == "air" and s.airspeed_mps < s.stall_speed_mps:
		return "Below estimated level-flight stall speed"
	if s.surface == "deck" and s.gear < 1.0:
		return "Deck contact · Gear retracted or in transit"
	return "Guidance · " + s.leg.capitalize() if s.guided else "Manual · " + s.surface.capitalize()


func _kinematics(axes: Array, flow: Array) -> void:
	var s := state
	var v: Array = s.velocity_mps
	s.vertical_mps = v[2]
	s.ground_speed_mps = sqrt(v[0] * v[0] + v[1] * v[1])
	s.airspeed_mps = Axes.norm(flow)
	s.alpha_deg = rad_to_deg(atan2(-flow[2], flow[0])) if s.airspeed_mps > 1e-6 else 0.0
	s.beta_deg = rad_to_deg(asin(clampf(flow[1] / s.airspeed_mps, -1.0, 1.0))) if s.airspeed_mps > 1e-6 else 0.0
	s.merge(Axes.attitude(axes), true)
	var air := Aero.atmosphere(s.position_m[2])
	s.air_density = air.density
	s.temperature_k = air.temperature_k
	s.pressure_pa = air.pressure_pa
	s.sound_mps = air.sound_mps
	s.dynamic_pressure_pa = Aero.dynamic_pressure(s.air_density, s.airspeed_mps)
	s.mach = s.airspeed_mps / air.sound_mps
	var thrust: float = s.design.thrust_n * pow(air.density / 1.225, 0.75) / sqrt(1.0 + pow(s.airspeed_mps / 90.0, 2))
	s.available_thrust_n = thrust if s.engine_ok and s.fuel_kg > 0 else 0.0


func _event(observer: Callable, name: String, offset := 0.0) -> void:
	if observer.is_valid():
		observer.call(name, state.tick * DT + offset)


func _events(contact: Dictionary, aero: Dictionary, observer: Callable) -> void:
	var s := state
	if contact.surface == "air" and s.surface != "air":
		s.flight_active = true
		s.stopped = false
		_event(observer, "Takeoff")
	elif contact.surface != "air" and s.surface == "air":
		s.touchdown_mps = contact.sink_mps
		_event(observer, "Touchdown" if contact.surface == "deck" else "Water contact")
	s.surface = contact.surface
	s.deck_id = contact.deck_id
	if s.surface != "air" and not s.stopped and s.ground_speed_mps < 0.25:
		s.stopped = true
		_event(observer, "Stopped")
	var stalled: bool = s.surface == "air" and aero.stalled
	if stalled and not s.stalled:
		s.stall_count += 1
		_event(observer, "Stall")
	if not stalled and s.stalled:
		_event(observer, "Recovered")
	s.stalled = stalled


func _step(dt: float, observer: Callable) -> float:
	var s := state
	var axes := Axes.basis(s.attitude)
	var flow := Axes.body(axes, Axes.subtract(s.velocity_mps, s.wind_mps))
	_kinematics(axes, flow)
	if dt == DT:
		Pilot.control(s)
	var thrust: float = s.available_thrust_n * s.throttle
	var rate: float = thrust / s.design.exhaust_mps
	var spent := minf(s.fuel_kg, rate * dt)
	var span := spent / rate if spent < rate * dt else dt
	s.gear = move_toward(s.gear, s.gear_setting, span / 1.8)
	s.flaps = move_toward(s.flaps, s.flap_setting, span / 2.4)
	s.thrust_n = thrust
	s.rpm = 2050.0 * sqrt(s.throttle) if thrust > 0 else 6.0 * s.airspeed_mps
	s.prop_angle_rad = fposmod(s.prop_angle_rad + s.rpm * TAU / 60.0 * span, TAU)
	var aero := Aero.loads(s, flow, s.rates_rad_s, s.position_m[2])
	var contact := Contact.loads(s, axes)
	_events(contact, aero, observer)
	if s.auto_secure and s.mode != "manual" and s.leg == "parked" and contact.surface != "air":
		_secure(contact)
		_event(observer, "Secured")
		return 0.0
	s.lift_n = aero.lift_n
	s.drag_n = aero.drag_n
	s.normal_n = contact.normal_n
	s.displaced_m3 = contact.displaced_m3
	s.compression_m = contact.compression_m
	var mass: float = s.mass_kg - 0.5 * spent
	var force := Axes.add(aero.force, contact.force)
	var moment := Axes.add(aero.moment, contact.moment)
	s.load_g = force[2] / (mass * 9.375)
	s.peak_load_g = maxf(s.peak_load_g, absf(s.load_g))
	force[0] += thrust
	moment[1] += 0.15 * thrust
	var world := Axes.world(axes, force)
	world[2] -= mass * Flight.MU / pow(Flight.RADIUS + s.position_m[2], 2)
	# Body-frame Euler equation with the gyroscopic coupling term.
	var inertia: Array = s.design.inertia_kgm2
	var rates: Array = s.rates_rad_s
	var angular := [inertia[0] * rates[0], inertia[1] * rates[1], inertia[2] * rates[2]]
	var torque := Axes.subtract(moment, Axes.cross(rates, angular))
	var half := [0.0, 0.0, 0.0]
	for i in 3:
		var dv: float = world[i] / mass * span
		s.position_m[i] += (s.velocity_mps[i] + 0.5 * dv) * span
		s.velocity_mps[i] += dv
		var dw: float = torque[i] / inertia[i] * span
		half[i] = rates[i] + 0.5 * dw
		rates[i] += dw
	s.attitude = Axes.integrate(s.attitude, half, span)
	s.fuel_kg -= spent
	s.mass_kg -= spent
	s.burned_kg += spent
	if spent > 0 and s.fuel_kg == 0:
		s.thrust_n = 0.0
		_event(observer, "Fuel exhausted", span)
	return dt - span


func advance(seconds: float, on_event: Callable = Callable()) -> void:
	if state.is_empty() or not is_finite(seconds) or seconds <= 0:
		return
	# Keep fractional progress separate from the large integer part. In a
	# multi-year jump a single floating timestamp could lose the carry.
	var whole := floorf(seconds)
	var pending: float = state.partial_tick + (seconds - whole) * HZ
	var carried := floori(pending)
	if 1.0 - (pending - carried) <= 1e-10:
		carried += 1
	if whole * HZ >= float(0x7fffffffffffffff):
		reason = "Time jump exceeds the numerical clock."
		return
	var ticks := int(whole) * HZ + carried
	if ticks < 0 or state.tick + ticks < state.tick:
		reason = "Time jump exceeds the numerical clock."
		return
	state.partial_tick = maxf(0.0, pending - carried)
	var final_tick: int = state.tick + ticks
	while state.tick < final_tick and not state.secured:
		state.previous_position_m = state.position_m.duplicate()
		state.previous_attitude = state.attitude
		var dt := DT
		while dt > 0:
			dt = _step(dt, on_event)
		state.tick += 1
	# An externally supported pose has no free degrees of freedom left.
	state.tick = final_tick
	_readouts()


func snapshot() -> Dictionary:
	return state.duplicate(true)


func restore(data: Variant) -> bool:
	if not data is Dictionary or not data.get("schema") is String or data.schema != VERSION:
		return _reject("Unrecognized aircraft snapshot.")
	if not data.get("design") is Dictionary or not _valid(data.design):
		return _reject("Invalid saved aircraft design.")
	var d: Dictionary = data.design
	var reference = get_script().new()
	if not reference.configure(d):
		return _reject("Invalid reference aircraft.")
	# Original v1 snapshots predate the optional mooring equipment.
	var anchor_fields := ["secured", "auto_secure", "anchor_impulse_ns", "anchor_angular_impulse_nms"]
	if not anchor_fields.any(func(key): return data.has(key)):
		data = data.duplicate()
		for key in anchor_fields:
			data[key] = reference.state[key]
	for key in reference.state:
		var sample: Variant = reference.state[key]
		if sample is float or sample is int:
			if not _finite(data.get(key)):
				return _reject("Missing or non-finite saved measurement.")
		elif typeof(data.get(key)) != typeof(sample):
			return _reject("Invalid saved aircraft data.")
	if data.frame != reference.state.frame or data.decks != d.decks:
		return _reject("The saved deck frame has changed.")
	for key in ["position_m", "previous_position_m", "velocity_mps", "rates_rad_s", "wind_mps", "anchor_impulse_ns", "anchor_angular_impulse_nms"]:
		if not _vector(data[key]):
			return _reject("Invalid saved vector.")
	for key in ["attitude", "previous_attitude"]:
		if not _vector(data[key], 4) or absf(Axes.dot(data[key], data[key]) + data[key][3] * data[key][3] - 1.0) > 1e-8:
			return _reject("Aircraft orientation is not a unit quaternion.")
	if absf(data.approach_sign) != 1.0 or absf(data.departure_sign) != 1.0:
		return _reject("Invalid runway direction.")
	for key in ["tick", "stall_count", "departure", "destination"]:
		if data[key] < 0 or data[key] != int(data[key]):
			return _reject("Invalid saved counter.")
	if data.departure >= d.decks.size() or data.destination >= d.decks.size() or data.partial_tick < 0 or data.partial_tick >= 1:
		return _reject("Invalid deck reference or clock.")
	if data.mode not in Pilot.MODES or data.leg not in Pilot.LEGS or data.surface not in ["deck", "water", "air"]:
		return _reject("Invalid flight mode.")
	for key in ["fuel_kg", "equipment_kg", "payload_kg", "burned_kg", "delivered_kg", "recovered_kg", "lost_hardware_kg"]:
		if data[key] < 0:
			return _reject("Negative mass in the flight ledger.")
	if data.delivered_kg > 0.0:
		if not d.decks.any(func(deck): return deck.id == data.delivery_deck):
			return _reject("Missing receiving deck in the cargo receipt.")
	elif data.delivery_deck != "":
		return _reject("A deck receipt needs a cargo transfer.")
	if absf(data.fuel_kg + data.burned_kg - d.fuel_kg) > 1e-6 or absf(data.payload_kg + data.delivered_kg + data.recovered_kg - d.payload_kg) > 1e-6:
		return _reject("Fuel or cargo disagrees with the manifest.")
	if absf(data.equipment_kg + data.lost_hardware_kg - d.equipment_kg) > 1e-6 or absf(data.mass_kg - d.dry_kg - data.equipment_kg - data.payload_kg - data.fuel_kg) > 1e-6:
		return _reject("Aircraft mass disagrees with installed hardware.")
	for key in ["flaps", "gear", "throttle", "brake", "gear_setting", "flap_setting"]:
		if data[key] < 0 or data[key] > 1:
			return _reject("Invalid saved actuator travel.")
	for key in ["aileron", "elevator", "rudder"]:
		if absf(data[key]) > 1:
			return _reject("Invalid saved control travel.")
	var candidate: Dictionary = data.duplicate(true)
	for key in ["tick", "stall_count", "departure", "destination"]:
		candidate[key] = int(candidate[key])
	var previous := candidate.duplicate()
	previous.position_m = candidate.previous_position_m
	var contact := Contact.loads(previous, Axes.basis(candidate.previous_attitude))
	if data.surface != contact.surface or data.deck_id != contact.deck_id:
		return _reject("Saved surface differs from the contact geometry.")
	if candidate.secured:
		if contact.surface == "air" or candidate.position_m != previous.position_m or candidate.attitude != candidate.previous_attitude:
			return _reject("The mooring requires a fixed pose in contact with a deck or sea.")
		if candidate.velocity_mps != [0.0, 0.0, 0.0] or candidate.rates_rad_s != [0.0, 0.0, 0.0]:
			return _reject("A secured aircraft cannot drift or spin.")
		if not candidate.stopped or candidate.leg != "parked" or candidate.throttle != 0 or candidate.brake != 1 or candidate.rpm != 0:
			return _reject("A secured aircraft must be parked with propulsion off.")
	reference.state = candidate
	reference._readouts()
	for value in candidate.values():
		if value is float and not is_finite(value):
			return _reject("Saved telemetry exceeds numerical range.")
	state = candidate
	reason = ""
	return true
