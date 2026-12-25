extends RefCounted
## Active routes own the vehicle clock. The fleet calls advance_to instead of
## Vehicle.advance until control returns to a real, circular Vela orbit.

const Vehicle = preload("res://core/flight/vehicle.gd")
const Yard = preload("res://core/yard/yard.gd")
const Paths = preload("res://core/routes/paths.gd")
const Transfer = preload("res://core/routes/transfer.gd")
const Stages = preload("res://core/routes/stages.gd")
const Lander = preload("res://core/routes/lander.gd")
const Schema = preload("res://core/routes/schema.gd")
const SCHEMA := "patched-voyage/1"
const BODIES := Paths.BODIES
const BUSY := ["waiting", "transfer", "descent", "ascent"]
const LANDER_PHASES := ["descent", "ascent"]

var state := {"phase": "idle", "leg": "", "body": "vela", "clock_s": 0.0, "clock_offset_s": 0.0,
	"home_radius_m": 0.0, "plan": {}, "park": {}, "lander": {}, "surface_angle": 0.0}
var reason := ""
var _origin := {}
var _command := []
var _expected := []


static func carrier(cargo_id := "filters") -> Dictionary:
	if not Yard.CARGO.has(cargo_id):
		return {}
	var d := Yard.default_design()
	d.name = "Meridian"
	d.cargo_id = cargo_id
	d.payload_kg = Yard.POD_KG + Yard.CARGO[cargo_id].kg
	d.stages = [Yard.make_stage(1, "anchor", "cistern"), Yard.make_stage(2, "towline", "cask"),
		Yard.make_stage(3, "kite", "drum"), Yard.make_stage(4, "wren", "drum")]
	return d


static func ephemeris(body: String, epoch_s: float, frame := "star") -> Dictionary:
	return Paths.ephemeris(body, epoch_s, frame)


static func sample(plan: Dictionary, epoch_s: float, frame := "star") -> Dictionary:
	return Paths.sample(plan, epoch_s, frame)


func position(epoch_s: float, frame := "star") -> Dictionary:
	if not is_finite(epoch_s):
		return {}
	if state.phase == "surface":
		var p := Paths.polar(BODIES.skein.radius_m + Lander.HANDOFF_M, state.surface_angle, Lander.VERTICAL_MPS, 0.0)
		p.leg = "surface"
		return Paths.project(p, "skein", epoch_s, frame)
	if state.phase in BUSY:
		return sample(state.plan, epoch_s, frame)
	return Paths.parked(state.park, epoch_s, frame)


func carrier_position(epoch_s: float, frame := "star") -> Dictionary:
	if state.phase in ["waiting", "transfer"]:
		return sample(state.plan, epoch_s, frame)
	return Paths.parked(state.park, epoch_s, frame)


func active() -> bool:
	return state.phase != "idle"


func time_left() -> float:
	return maxf(0.0, state.plan.arrival_s - state.clock_s) if state.phase in BUSY else 0.0


func lander_kg() -> float:
	if state.lander.is_empty() or not state.lander.attached:
		return 0.0
	return state.lander.dry_kg + state.lander.fuel_kg


func detached_cargo_kg() -> float:
	if state.lander.is_empty() or state.lander.attached:
		return 0.0
	return state.lander.cargo_kg


func _reject(text: String) -> bool:
	reason = text
	return false


static func _payload(s: Dictionary, change: float) -> void:
	s.design.payload_kg += change
	s.mass_kg += change


func fit_lander(ship: Vehicle, dry_kg := 600.0, fuel_kg := 520.0) -> bool:
	reason = ""
	if not ship or ship.state.is_empty() or active() or not state.lander.is_empty():
		return _reject("Commission one detachable lander with the carrier.")
	if ship.state.phase not in ["pad", "landed"]:
		return _reject("Install lander hardware at the launch deck.")
	if not is_finite(dry_kg + fuel_kg) or dry_kg <= 0.0 or fuel_kg < 0.0:
		return _reject("Supply a finite dry mass and nonnegative lander fuel.")
	var physical := ship.state.duplicate(true)
	_payload(physical, dry_kg + fuel_kg)
	if not ship.restore(physical):
		return _reject("Vehicle cannot represent this payload.")
	state.lander = {"dry_kg": dry_kg, "fuel_kg": fuel_kg, "cargo_kg": 0.0, "attached": true,
		"start_fuel_kg": fuel_kg, "spent_kg": 0.0}
	return true


func preview(ship: Vehicle, destination: String, epoch_s: float, skip_windows := 0) -> Dictionary:
	if not ship or not Vehicle.new().restore(ship.state) or not _time(epoch_s):
		return Transfer.error("Supply a valid vehicle and campaign time.")
	if state.phase not in ["idle", "parking"]:
		return Transfer.error("Complete the active leg or cancel a waiting departure.")
	var s := ship.state
	var home: float = state.home_radius_m
	var trim := 0.0
	var park: Dictionary
	if active():
		if epoch_s < state.clock_s:
			return Transfer.error("Choose a departure after the current epoch.")
		var current := Paths.circular(state.park, epoch_s)
		park = Paths.orbit(state.body, current.radius_m, current.angle_rad, epoch_s)
	else:
		if s.phase != "orbit" or s.periapsis_m < Vehicle.ATMOSPHERE_M:
			return Transfer.error("First establish a bound orbit above Vela's atmosphere.")
		home = Vehicle.RADIUS + s.altitude_m
		park = Paths.orbit("vela", home, s.angle_rad, epoch_s)
		var change: float = sqrt(Vehicle.MU / home) - s.horizontal_mps
		trim = sqrt(s.vertical_mps * s.vertical_mps + change * change)
	return Transfer.make(s, park, destination, home, trim, skip_windows)


func begin(ship: Vehicle, destination: String, epoch_s: float, skip_windows := 0) -> bool:
	var plan := preview(ship, destination, epoch_s, skip_windows)
	if not plan.ok:
		return _reject(plan.reason)
	if active() and epoch_s != state.clock_s:
		return _reject("Advance the fleet to the requested epoch before committing.")
	return _start(ship, plan, "waiting", [destination, epoch_s, skip_windows])


# Stop before departure without undoing fuel already spent. Vela resumes
# orbital flight even mid-phasing. At another planet an unfinished phasing
# ellipse returns to its parking radius first, paying the pending brake.
func cancel(ship: Vehicle) -> bool:
	if not ship or state.phase != "waiting":
		return _reject("Departure has already occurred. Plan a return after capture.")
	if _signature(ship.state) != _expected:
		return _reject("The carrier no longer matches this route.")
	var plan: Dictionary = state.plan
	if state.body == "vela":
		state.phase = "idle"
		state.leg = ""
		state.park = {}
		state.home_radius_m = 0.0
	elif state.leg == "phasing":
		# A return to the same parking point is the first physically
		# reachable handoff with the agreed two-impulse parking geometry.
		if plan.get("cancelled", false):
			return true
		var end: float = plan.segments[0].end_s
		plan.destination = state.body
		plan.departure_s = end
		plan.arrival_s = end
		plan.travel_s = 0.0
		plan.wait_s = end - plan.start_s
		plan.depart_mps = 0.0
		plan.capture_mps = 0.0
		plan.end_orbit = plan.start_orbit.duplicate()
		plan.end_orbit.epoch_s = end
		plan.segments = [plan.segments.front()]
		plan.burns = plan.burns.filter(func(b): return b.kind in ["phase", "phase_end"])
		plan.cancelled = true
		Stages.quote(_origin.vehicle, plan)
		_command.append(state.clock_s)
		reason = ""
		return true
	else:
		state.phase = "parking"
		state.leg = "parking"
		state.park = plan.start_orbit.duplicate()
		for leg in plan.segments:
			if leg.kind == "wait":
				state.park.epoch_s = leg.start_s
				break
	_clear()
	reason = ""
	return true


func preview_descent(span_s := 300.0, cargo_kg := 0.0) -> Dictionary:
	if state.phase != "parking" or state.body != "skein":
		return Transfer.error("Capture into Skein parking orbit first.")
	if lander_kg() == 0.0:
		return Transfer.error("Launch a carrier with a detachable lander.")
	if not _time(cargo_kg):
		return Transfer.error("Use a nonnegative cargo mass.")
	var loaded: Dictionary = state.lander.duplicate()
	loaded.dry_kg += cargo_kg
	return Lander.plan_leg(state.park, state.clock_s, true, loaded,
		{"altitude_m": Lander.HANDOFF_M, "vertical_mps": Lander.VERTICAL_MPS}, span_s)


func descend(ship: Vehicle, span_s := 300.0, cargo_kg := 0.0) -> bool:
	var plan := preview_descent(span_s, cargo_kg)
	if not plan.ok:
		return _reject(plan.reason)
	if not ship or ship.state.is_empty() or ship.state.design.payload_kg + 1e-8 < Yard.POD_KG + plan.initial_mass_kg:
		return _reject("Carrier does not hold that cargo mass.")
	return _start(ship, plan, "descent", ["descent", span_s, cargo_kg])


func preview_ascent(dry_kg: float, fuel_kg: float, vertical_mps := 12.0, altitude_m := 90.0,
		horizontal_mps := 0.0, east_m := 0.0, span_s := 300.0, cargo_kg := 0.0) -> Dictionary:
	if state.phase != "surface":
		return Transfer.error("Begin ascent at the end of surface flight.")
	if not _time(cargo_kg) or dry_kg <= cargo_kg:
		return Transfer.error("Return freight must be included in the lander's dry mass.")
	if dry_kg <= 0.0 or not is_finite(dry_kg + fuel_kg) or fuel_kg < 0.0 or fuel_kg > state.lander.fuel_kg:
		return Transfer.error("Use actual remaining fuel and dry mass, including samples.")
	if not _time(altitude_m) or not is_finite(vertical_mps + horizontal_mps + east_m):
		return Transfer.error("Use a finite surface handoff state.")
	var surface := {"altitude_m": altitude_m, "vertical_mps": vertical_mps,
		"horizontal_mps": horizontal_mps, "angle_rad": state.surface_angle + east_m / BODIES.skein.radius_m}
	return Lander.plan_leg(state.park, state.clock_s, false, {"dry_kg": dry_kg, "fuel_kg": fuel_kg}, surface, span_s)


func ascend(ship: Vehicle, dry_kg: float, fuel_kg: float, vertical_mps := 12.0,
		altitude_m := 90.0, horizontal_mps := 0.0, east_m := 0.0, span_s := 300.0, cargo_kg := 0.0) -> bool:
	var plan := preview_ascent(dry_kg, fuel_kg, vertical_mps, altitude_m, horizontal_mps, east_m, span_s, cargo_kg)
	if not plan.ok:
		return _reject(plan.reason)
	return _start(ship, plan, "ascent", ["ascent", dry_kg, fuel_kg, vertical_mps, altitude_m, horizontal_mps, east_m, span_s, cargo_kg])


func _start(ship: Vehicle, plan: Dictionary, phase: String, intent: Array) -> bool:
	if not ship or not Vehicle.new().restore(ship.state):
		return _reject("Invalid carrier.")
	var previous := state
	var prior := state.duplicate(true)
	var initial := ship.state.duplicate(true)
	state = prior.duplicate(true)
	if not active():
		state.home_radius_m = plan.start_orbit.radius_m
		state.clock_offset_s = initial.tick * Vehicle.DT + initial.partial_tick * Vehicle.DT - plan.start_s
	state.phase = phase
	state.clock_s = plan.start_s
	state.plan = plan
	_origin = {"route": prior, "vehicle": initial}
	_command = intent
	if phase == "descent":
		state.lander.attached = false
		state.lander.dry_kg = plan.dry_kg
		state.lander.cargo_kg = intent[2]
	elif phase == "ascent":
		state.lander.dry_kg = intent[1]
		state.lander.fuel_kg = intent[2]
		state.lander.cargo_kg = intent[8]
	if not advance_to(ship, plan.start_s):
		state = previous
		_origin = {}
		_command = []
		return false
	return true


# Burn from an immutable entry snapshot, not per renderer frame. Evaluating
# the same epoch with any partition then gives the same mass ledger and pose.
func _physical(epoch: float) -> Dictionary:
	var physical: Dictionary = _origin.vehicle.duplicate(true)
	var plan: Dictionary = state.plan
	if state.phase == "descent":
		_payload(physical, -plan.initial_mass_kg)
	elif state.phase == "ascent":
		if Paths.reached(epoch, plan.arrival_s):
			_payload(physical, plan.dry_kg + plan.remaining_kg)
	else:
		for burn in plan.burns:
			if not Paths.reached(epoch, burn.at_s):
				continue
			var when: float = physical.fragment_epoch_s + (minf(epoch, burn.at_s) - plan.start_s)
			var marker := {"pose": Paths.sample(plan, burn.at_s, "vela"), "epoch": when, "kind": burn.kind}
			if Stages.spend(physical, burn.dv_mps, marker).is_empty():
				return {}
	return physical


static func _sync(physical: Dictionary, p: Dictionary, elapsed: float) -> bool:
	var ticks := elapsed * Vehicle.HZ
	if not _time(ticks) or ticks >= 9223372036854775808.0:
		return false
	physical.tick = floori(ticks)
	physical.partial_tick = ticks - physical.tick
	physical.throttle = 0.0
	physical.mode = "manual"
	physical.phase = "orbit"
	var radius := sqrt(p.x_m * p.x_m + p.y_m * p.y_m)
	if radius < Vehicle.RADIUS or not is_finite(radius):
		return false
	physical.altitude_m = radius - Vehicle.RADIUS
	physical.max_altitude_m = maxf(physical.max_altitude_m, physical.altitude_m)
	physical.angle_rad = atan2(p.y_m, p.x_m)
	physical.vertical_mps = (p.x_m * p.vx_mps + p.y_m * p.vy_mps) / radius
	physical.horizontal_mps = (p.x_m * p.vy_mps - p.y_m * p.vx_mps) / radius
	return true


static func _signature(s: Dictionary) -> Array:
	if s.is_empty():
		return []
	return [s.mass_kg, s.stage, s.design.payload_kg, s.stage_fuel_kg, s.burned_kg, s.dropped_kg,
		s.tick, s.partial_tick, s.angle_rad, s.altitude_m, s.horizontal_mps, s.vertical_mps]


func _clear() -> void:
	state.plan = {}
	_origin = {}
	_command = []
	_expected = []


# Check all committed carriers before letting any shared clock advance.
func can_advance(ship: Vehicle, epoch_s: float) -> bool:
	reason = ""
	if not active() or not ship or not _time(epoch_s) or epoch_s < state.clock_s:
		return _reject("Advance a live route to a nondecreasing campaign time.")
	var moving: bool = state.phase in BUSY
	if moving and not _expected.is_empty() and _expected != _signature(ship.state):
		return _reject("Carrier changed during a committed leg. Restore a matching branch.")
	var ticks: float = (epoch_s + state.clock_offset_s) * Vehicle.HZ
	if not _time(ticks) or ticks >= 9223372036854775808.0:
		return _reject("Carrier clock outside the tick representation.")
	return true


func advance_to(ship: Vehicle, epoch_s: float) -> bool:
	if not can_advance(ship, epoch_s):
		return false
	var moving: bool = state.phase in BUSY
	var physical := _physical(epoch_s) if moving else ship.state.duplicate(true)
	var p := carrier_position(epoch_s, "vela")
	if physical.is_empty() or p.is_empty() or not _sync(physical, p, epoch_s + state.clock_offset_s):
		return _reject("Unrepresentable carrier mass, clock or position.")
	# A leg is replayed from its entry revision for exact fuel and event
	# boundaries. Existing debris keeps its latest independent trajectory.
	var until: float = ship.fragment_time() + (epoch_s - state.clock_s)
	if moving:
		until = _origin.vehicle.fragment_epoch_s + (epoch_s - state.plan.start_s)
		for i in mini(physical.fragments.size(), ship.state.fragments.size()):
			var f: Dictionary = ship.state.fragments[i]
			if f.stage_index != physical.fragments[i].stage_index or f.kit_id != physical.fragments[i].kit_id:
				return _reject("The release history changed during the journey.")
			physical.fragments[i] = f.duplicate(true)
	ship.advance_fragments(physical, maxf(until, ship.fragment_time()))
	if not ship.restore(physical):
		return _reject("Vehicle rejected the route handoff.")
	state.clock_s = epoch_s
	if not moving:
		return true
	_expected = _signature(ship.state)
	var plan: Dictionary = state.plan
	if state.phase in LANDER_PHASES:
		state.lander.fuel_kg = Lander.fuel_at(plan, epoch_s)
		state.lander.spent_kg = state.lander.start_fuel_kg - state.lander.fuel_kg
	else:
		state.phase = "transfer" if Paths.reached(epoch_s, plan.departure_s) else "waiting"
	state.leg = position(epoch_s).leg
	if not Paths.reached(epoch_s, plan.arrival_s):
		return true
	if state.phase == "descent":
		state.surface_angle = Paths.powered(plan.segments[0], 1.0).angle_rad
		state.phase = "surface"
		state.leg = "surface"
	else:
		if state.phase == "ascent":
			state.lander.attached = true
			state.lander.dry_kg -= state.lander.cargo_kg
			state.lander.cargo_kg = 0.0
		state.body = plan.destination
		state.park = plan.end_orbit.duplicate()
		state.phase = "idle" if state.body == "vela" else "parking"
		state.leg = "parking"
	_clear()
	return true


static func _time(value: Variant) -> bool:
	return (value is float or value is int) and is_finite(value) and value >= 0.0


func snapshot() -> Dictionary:
	# Active legs keep a single pre-command anchor. No mutable trajectory,
	# burn list, display point or predicted fuel result is trusted on load.
	var data := {"schema": SCHEMA, "phase": state.phase, "clock_s": state.clock_s}
	if state.phase in BUSY:
		data.origin = _origin.duplicate(true)
		data.command = _command.duplicate()
	else:
		data.status = state.duplicate(true)
		data.status.erase("plan")
	return data


func _stable(status: Variant, ship: Vehicle, epoch: float) -> bool:
	if not Schema.stationary(status, ship, epoch):
		return false
	state = status.duplicate(true)
	state.plan = {}
	if active():
		state.clock_s = epoch
	return true


func _replay(data: Dictionary, ship: Vehicle, epoch: float) -> bool:
	if not Schema.valid_command(data.get("command")) or not data.get("origin") is Dictionary:
		return false
	var anchor: Dictionary = data.origin
	if not anchor.get("vehicle") is Dictionary or not anchor.get("route") is Dictionary:
		return false
	var initial := Vehicle.new()
	if not initial.restore(anchor.vehicle):
		return false
	var cmd: Array = data.command
	var local: bool = cmd[0] in LANDER_PHASES
	var start: Variant = anchor.route.get("clock_s") if local else cmd[1]
	if not _time(start) or not _stable(anchor.route, initial, start) or start > epoch:
		return false
	var accepted := false
	match cmd[0]:
		"descent": accepted = descend(initial, cmd[1], cmd[2])
		"ascent": accepted = ascend(initial, cmd[1], cmd[2], cmd[3], cmd[4], cmd[5], cmd[6], cmd[7], cmd[8])
		_:
			accepted = begin(initial, cmd[0], cmd[1], int(cmd[2]))
			if accepted and cmd.size() == 4:
				accepted = advance_to(initial, cmd[3]) and cancel(initial)
	if not accepted or not advance_to(initial, epoch) or state.phase != data.phase:
		return false
	return Schema.same_vehicle(initial.state, ship.state) and Schema.pose_matches(ship.state, carrier_position(epoch, "vela"))


func restore(data: Variant, ship: Vehicle, epoch_s: float) -> bool:
	if not ship or not Vehicle.new().restore(ship.state) or not _time(epoch_s):
		return false
	if not data is Dictionary or not data.get("schema") is String or data.schema != SCHEMA:
		return false
	if not data.get("phase") is String or not _time(data.get("clock_s")):
		return false
	var candidate = load("res://core/routes/route.gd").new()
	if data.phase in BUSY:
		if data.size() != 5 or not Schema.close(data.clock_s, epoch_s) or not candidate._replay(data, ship, epoch_s):
			return false
	else:
		if data.size() != 4 or not candidate._stable(data.get("status"), ship, epoch_s):
			return false
		if candidate.state.phase != data.phase or not Schema.close(candidate.state.clock_s, data.clock_s):
			return false
	state = candidate.state
	_origin = candidate._origin
	_command = candidate._command
	_expected = _signature(ship.state) if state.phase in BUSY else []
	reason = ""
	return true
