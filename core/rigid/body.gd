extends RefCounted
## Resolved SI craft and its independent, reloadable physical state.
const Catalog = preload("res://core/parts/catalog.gd")
const F = preload("res://core/rigid/frame.gd")
const O = preload("res://core/rigid/orbit.gd")
const Pad = preload("res://core/rigid/pad.gd")
const Assembly = preload("res://core/rigid/assembly.gd")
const Layout = preload("res://core/rigid/layout.gd")
const Budget := preload("res://core/propellants/budget.gd")
const Propulsion = preload("res://core/rigid/propulsion.gd")
const Airframe = preload("res://core/rigid/airframe.gd")
const Contact = preload("res://core/rigid/contact.gd")
const Support = preload("res://core/rigid/support.gd")
const Wheels = preload("res://core/rigid/wheels.gd")
const Analysis = preload("res://core/rigid/analysis.gd")
const SCHEMA := "vela-rigid/1"
const CONTROLS := {"pitch": 0.0, "roll": 0.0, "yaw": 0.0, "throttle": 0.0,
	"gear": 1.0, "flap": 0.0, "brake": 0.0, "parachute": false, "damping": 0.0}
const SAVED := ["schema", "name", "bay", "parts", "environment", "position_m", "velocity_mps",
	"attitude_q", "angular_rps", "tick", "partial_tick", "hz", "controls", "burned_kg",
	"impulse_ns", "impact_mps", "ground_n", "contact_count", "coast", "anchor", "secure_on_contact", "secured", "analysis"]
var state: Dictionary = {}
var reason := ""
var _library
var _rows := {}
var _mass := {}
var _layout: Layout
var _reach := 0.0


func _init(library = Catalog) -> void:
	_library = library


func _reject(message: String) -> bool:
	reason = message
	return false


## Resolve an absolute span in ticks using the same upper boundary as
## a relative advance. A negative result signals an invalid span.
static func absolute_tick(span: float) -> int:
	if not is_finite(span) or span < 0.0 or span >= 9223372036854775808.0:
		return -1
	var tick := floori(span)
	return tick + 1 if 1.0 - (span - tick) <= 1e-10 else tick


func can_advance_to_tick(tick: int, phase: float) -> bool:
	return not state.is_empty() and is_finite(phase) and phase >= 0.0 and phase < 1.0 \
		and (tick > state.tick or (tick == state.tick and phase >= state.partial_tick))


## Reconcile a requested absolute age after integrating all of its whole
## ticks. The phase represents time waiting for the next physical step.
## This cannot move the solver to another tick or change any forces.
func finish_interval(age_s: float) -> bool:
	if state.is_empty() or not is_finite(age_s) or age_s < 0.0:
		return _reject("Choose a finite nonnegative flight age.")
	var span: float = age_s * state.hz
	var tick := absolute_tick(span)
	if tick < 0:
		return _reject("This age exceeds the integer tick representation.")
	var phase := maxf(0.0, span - tick)
	if tick != state.tick:
		return _reject("The physical vehicle has not reached that tick.")
	state.partial_tick = phase
	state.elapsed_s = (tick + phase) / float(state.hz)
	reason = ""
	return true


# The stage estimate calls the live demand and debit code only on shadow
# rows, with fully open valves and no atmospheric or steering losses.
static func _vacuum_interval(rows: Dictionary, library) -> Dictionary:
	var air := {"pressure": 0.0, "rho": 0.0, "mach": 0.0}
	var groups := Propulsion.demand(rows, {"throttle": 1.0}, air, library)
	var seconds := Propulsion.Feed.first_cutoff(groups)
	if seconds <= 0.0:
		return {}
	var burn := Propulsion.fire(groups, {"at": Vector3.ZERO}, Vector3.ZERO, seconds)
	if burn.used <= 0.0:
		return {}
	burn.seconds = seconds
	return burn


static func vacuum_budget(rows: Dictionary, events: Array, library = Catalog) -> Dictionary:
	return Budget.project(rows, events, _vacuum_interval.bind(library))


# Derived only on request. The snapshot already contains authoritative mass,
# identity, ignition and throttle state for every store and outlet.
func propellants() -> Dictionary:
	if state.is_empty():
		return {}
	var out := Propulsion.Readings.project(_rows, _demand(O.sample(state)))
	out.vacuum = vacuum_budget(_rows, Budget.sequence(_rows, Assembly.projected_cuts()), _library)
	return out


## Lowest support point projected on local up, signed from the current
## centre of mass in metres. Add it to the centre altitude for deck gap.
func clearance(normal: Vector3) -> float:
	if not state or not normal.is_finite() or normal == Vector3.ZERO:
		return NAN
	return Contact.clearance(_rows, _mass, normal.normalized(), state.controls.gear)


func inspect(id: int, with_history := true) -> Dictionary:
	if state.is_empty() or not state.analysis.records.has(str(id)):
		return {}
	var t: Dictionary = state.analysis.records[str(id)]
	if not with_history:
		t = t.duplicate()
		t.erase("history")
	return t.duplicate(true)


## A positive normal is deck compression. A negative normal is tie-down
## tension. Free vehicles have no restraint and return an empty reading.
func support_reaction() -> Dictionary:
	return Support.reaction(state)


func transform_of(id: int) -> Transform3D:
	return Transform3D(_rows[id].b, _rows[id].p) if _rows.has(id) else Transform3D.IDENTITY


func _rebuild() -> bool:
	_rows = Assembly.bind(state.parts, _library)
	_layout = Layout.new(_rows)
	_mass = _layout.properties()
	if _mass.is_empty():
		return _reject("The craft needs a connected graph with positive mass and nonsingular inertia.")
	var span := 0.0
	for a in _rows.values():
		for p in a.contacts:
			span = maxf(span, p.length())
	_reach = 2.0 * span
	return true


func _adopt(craft) -> bool:
	state = craft.state
	_rows = craft._rows
	_mass = craft._mass
	_layout = craft._layout
	_reach = craft._reach
	reason = ""
	return true


func _stage_id() -> int:
	var found := false
	var next := -1
	for a in _layout.staged.values():
		if not a.r.enabled:
			continue
		var motor: bool = not a.d.engine.is_empty() and not a.r.lit
		var link: bool = a.d.specs.has("release_ns") and a.r.parent != 0 and not a.r.released
		if (motor or link) and (not found or a.r.stage < next):
			found = true
			next = a.r.stage
	return next


func _readouts() -> void:
	var s := state
	if s.analysis.enabled:
		Analysis.summary(s.analysis)
	s.elapsed_s = (s.tick + s.partial_tick) / float(s.hz)
	s.mass_kg = _mass.kg
	s.fuel_kg = _mass.fuel
	s.com_m = _mass.center
	s.inertia_kg_m2 = _mass.tensor
	s.stage = _stage_id()
	s.merge(O.elements(s.position_m, s.velocity_mps, s.environment), true)
	var air := O.sample(s)
	var axes := Airframe.axes(s.controls, s.angular_rps)
	var wheel := Wheels.drive(_layout.wheels, axes, 0.0)
	s.wheel_nms = wheel.before
	s.wheel_saturated = wheel.saturated
	var loads := Airframe.forces(_layout.members, _mass, s, air, axes, 0.0)
	var groups := _demand(air)
	var burn := Propulsion.fire(groups, _mass, axes, 0.0)
	s.airspeed_mps = air.speed
	s.pressure_pa = air.pressure
	s.density_kg_m3 = air.rho
	s.mach = air.mach
	s.dynamic_pressure_pa = air.dynamic
	s.thrust_n = burn.thrust
	s.thrust_body_n = burn.body
	s.flow_kg_s = burn.flow
	s.isp_s = burn.thrust / (burn.flow * 9.80665) if burn.flow > 0 else 0.0
	s.aero_body_n = F.array(loads.force)
	s.torque_nm = F.add(F.add(burn.torque, F.array(loads.torque)), wheel.torque)
	s.force_body_n = F.add(burn.body, s.aero_body_n)
	s.stall_ratio = loads.peak_ratio
	s.starved = burn.starved
	s.throttle = s.controls.throttle
	s.phase = "ascent" if s.vertical_mps > 0.0 else "descent"
	if s.secured:
		s.phase = "secured"
		if air.rho > 0.0 and air.speed > 0.0:
			s.ground_n = maxf(0.0, Support.reaction(s).normal_n)
	elif s.contact_count or (s.tick == 0 and Support.grounded(s, _rows, _mass)):
		s.phase = "runway" if s.bay == "horizontal" else "pad"
	elif s.periapsis_m != null and s.periapsis_m >= O.boundary(s.environment, _reach) and s.period_s != null:
		s.phase = "orbit"
	elif s.altitude_m >= O.boundary(s.environment, _reach) and s.thrust_n == 0:
		s.phase = "coast"


static func _controls_valid(raw: Variant) -> bool:
	if not raw is Dictionary or raw.size() != CONTROLS.size() or not raw.get("parachute") is bool:
		return false
	for key in CONTROLS:
		if key == "parachute":
			continue
		var v = raw.get(key)
		var lower := -1.0 if key in ["pitch", "roll", "yaw"] else 0.0
		if not F.number(v) or v < lower or v > 1:
			return false
	return true


func _valid() -> bool:
	var s := state
	if not s.get("schema") is String or s.get("schema") != SCHEMA or not s.get("name") is String or s.get("bay") not in ["horizontal", "vertical"]:
		return false
	if not s.get("parts") is Array or not _controls_valid(s.get("controls")):
		return false
	if not F.whole(s.get("hz")) or s.hz <= 0 or not F.whole(s.get("tick")) or s.tick < 0:
		return false
	if not F.whole(s.get("contact_count")) or s.contact_count < 0 or not s.get("coast") is Dictionary:
		return false
	for field in ["partial_tick", "impulse_ns", "impact_mps", "ground_n", "burned_kg"]:
		if not F.number(s.get(field)) or s[field] < 0:
			return false
	if s.partial_tick >= 1.0:
		return false
	if not F.valid(s.get("attitude_q"), 4) or absf(F.dot(s.attitude_q, s.attitude_q)
			+ s.attitude_q[3] * s.attitude_q[3] - 1.0) > 1e-8:
		return false
	for field in ["position_m", "velocity_mps", "angular_rps"]:
		if not F.valid(s.get(field)) or not F.vector(s[field]).is_finite():
			return false
	if F.norm(s.position_m) == 0.0:
		return false
	s.environment = O.environment(s.get("environment"))
	if s.environment.is_empty() or not _rebuild():
		return false
	s.tick = int(s.tick)
	s.hz = int(s.hz)
	s.contact_count = int(s.contact_count)
	if not Analysis.validate(_rows, s):
		return false
	if not Support.valid(s, _rows, _mass) or (s.secured and _can_burn()):
		return false
	var consumed := 0.0
	for a in _rows.values():
		consumed += a.d.fuel_kg * a.r.fill - a.r.fuel_kg
	if absf(consumed - s.burned_kg) > 1e-9 * maxf(1.0, consumed + _mass.fuel):
		return false
	if not s.coast.is_empty():
		var a: Dictionary = s.coast
		if not F.whole(a.get("tick")) or a.tick < 0 or a.tick > s.tick:
			return false
		if not F.valid(a.get("p")) or not F.valid(a.get("v")) or F.norm(a.p) == 0.0:
			return false
		var test := O.arc(a.p, a.v, s.environment, s.hz, s.tick - int(a.tick), _reach)
		if test.is_empty() or test[0] != s.tick - a.tick:
			return false
		if F.norm(F.add(test[1], s.position_m, -1.0)) > 1e-4 or F.norm(F.add(test[2], s.velocity_mps, -1.0)) > 1e-6:
			return false
		a.tick = int(a.tick)
		if a.has("q") or a.has("w"):
			if not F.valid(a.get("q"), 4) or not F.valid(a.get("w")):
				return false
			var h: Array = Wheels.drive(_layout.wheels, Vector3.ZERO, 0.0).before
			var pose := F.free_turn(a.q, a.w, _mass.tensor, h, test[0] / float(s.hz))
			if pose:
				for i in 4:
					if absf(pose[0][i] - s.attitude_q[i]) > 1e-8:
						return false
				if F.norm(F.add(pose[1], s.angular_rps, -1.0)) > 1e-9:
					return false
	_readouts()
	return is_finite(s.dynamic_pressure_pa) and is_finite(s.speed_mps) and is_finite(s.elapsed_s)


func _start(design: Dictionary, initial: Dictionary) -> bool:
	var bay = design.get("bay", "vertical")
	var q := [-sqrt(0.5), 0.0, 0.0, sqrt(0.5)] if bay == "horizontal" else F.IDENTITY
	state = {"schema": SCHEMA, "name": design.get("name", "Trial"), "bay": bay,
		"parts": Assembly.resolve(design, _library), "environment": initial.get("environment", {}),
		"position_m": initial.get("position_m", [0.0, O.Flight.RADIUS, 0.0]),
		"velocity_mps": initial.get("velocity_mps", F.ZERO), "angular_rps": initial.get("angular_rps", F.ZERO),
		"attitude_q": initial.get("attitude_q", q), "tick": 0, "partial_tick": 0.0,
		"hz": initial.get("hz", 120), "controls": CONTROLS.duplicate(), "burned_kg": 0.0,
		"impulse_ns": 0.0, "ground_n": 0.0, "impact_mps": 0.0, "contact_count": 0, "coast": {},
		"anchor": {}, "secure_on_contact": false, "secured": false, "analysis": Analysis.empty()}.duplicate(true)
	if not _valid():
		return _reject("Check part IDs, transforms, fuel and initial frame values.")
	var s := state
	if not initial.has("position_m"):
		var up := F.vector(F.rotate(F.conjugate(s.attitude_q), [0.0, 1.0, 0.0]))
		var bottom := clearance(up)
		s.position_m = [0.0, s.environment.radius_m - bottom, 0.0]
		if not initial.has("velocity_mps"):
			s.velocity_mps = F.cross(s.environment.rotation_rps, s.position_m)
		if not initial.has("angular_rps"):
			s.angular_rps = F.rotate(F.conjugate(s.attitude_q), s.environment.rotation_rps)
		_readouts()
	if not initial.get("analysis", false) is bool or not initial.get("temperatures_k", {}) is Dictionary:
		return _reject("Expected optional instrumentation and starting temperatures in kelvin.")
	if initial.get("analysis", false) and not Analysis.attach(_rows, s, initial.get("temperatures_k", {})):
		return _reject("Initial wall temperatures must be finite kelvin values.")
	return true


## Resolve the loaded vehicle on the reference pad to measure clearance.
## A rigid rotation to a different site preserves every local support gap.
## Explicit custom poses and restored states never go through this path.
func configure_on_surface(design: Dictionary, environment: Dictionary, epoch_s: float,
		lat_rad := 0.0, lon_rad := 0.0, azimuth_rad := PI / 2.0) -> bool:
	if not is_finite(epoch_s):
		return _reject("Expected a finite launch epoch.")
	var candidate = get_script().new(_library)
	if not candidate._start(design, {"environment": environment}):
		return _reject(candidate.reason)
	var s: Dictionary = candidate.state
	if not s.environment.surface:
		return _reject("This body has no launch surface.")
	var spin: Array = s.environment.rotation_rps
	var placed := lat_rad != 0.0 or lon_rad != 0.0 or azimuth_rad != PI / 2.0
	if not placed and (epoch_s == 0.0 or spin == F.ZERO):
		return _adopt(candidate)
	if placed:
		var axes := Pad.frame(s.environment, epoch_s, lat_rad, lon_rad, azimuth_rad)
		if axes.is_empty():
			return _reject("Expected a finite surface location, bearing and spin at this epoch.")
		s.position_m = F.scale(axes.up, s.position_m[1])
		s.attitude_q = axes.horizontal_q if s.bay == "horizontal" else axes.vertical_q
	else:
		# Preserve the original operation order for all default rollouts.
		if not is_finite(epoch_s * F.norm(spin)):
			return _reject("The rotation at this launch time cannot be represented.")
		s.position_m = F.rotate(F.spin(F.IDENTITY, spin, epoch_s), s.position_m)
		s.attitude_q = F.spin(s.attitude_q, s.angular_rps, epoch_s)
	s.velocity_mps = F.cross(spin, s.position_m)
	s.angular_rps = F.rotate(F.conjugate(s.attitude_q), spin)
	candidate._readouts()
	return _adopt(candidate)


func configure(design: Dictionary, initial := {}) -> bool:
	var candidate = get_script().new(_library)
	if not candidate._start(design, initial):
		return _reject(candidate.reason)
	return _adopt(candidate)


func snapshot() -> Dictionary:
	if state.is_empty():
		return {}
	var out := {}
	for key in SAVED:
		out[key] = state[key]
	return out.duplicate(true)


func restore(data: Variant) -> bool:
	if data is Dictionary and not data.has("analysis"):
		data = data.duplicate()
		data.analysis = Analysis.empty()
	if not data is Dictionary or data.size() != SAVED.size() or not data.has_all(SAVED):
		return _reject("This is not a complete rigid-body snapshot.")
	var candidate = get_script().new(_library)
	candidate.state = data.duplicate(true)
	if not candidate._valid():
		return _reject("Check the saved graph, frame, fuel balance, clock and installed parts.")
	return _adopt(candidate)


# One demand samples one air state at full rated setting. Only built-in,
# immutable definitions have a pure rating that can be reused here. The
# returned per-motor dictionaries remain detached and independently mutable.
class Ratings:
	var values := {}

	func performance(part: Dictionary, pressure: float, setting: float, mach: float, rho: float) -> Dictionary:
		var id: String = part.id
		if values.has(id):
			return values[id].duplicate()
		var result := Catalog.performance(part, pressure, setting, mach, rho)
		values[id] = result
		return result


func _demand(air: Dictionary) -> Dictionary:
	if not _layout.has_lit_motor():
		return {}
	if _layout.repeated_motors and is_same(_library, Catalog):
		return Propulsion.demand(_layout.feed, state.controls, air, Ratings.new())
	return Propulsion.demand(_layout.feed, state.controls, air, _library)


func _can_burn() -> bool:
	if not _layout.has_lit_motor():
		return false
	var groups := Propulsion.demand(_layout.feed, state.controls, O.sample(state), _library)
	for g in groups.values():
		if g.stock > 0.0 and not g.motors.is_empty():
			return true
	return false


func command(id: String, value: float = 0.0) -> bool:
	if state.is_empty() or not is_finite(value):
		return false
	var controls: Dictionary = state.controls.duplicate()
	match id:
		"analysis":
			if value > 0.0:
				Analysis.attach(_rows, state)
			else:
				state.analysis.enabled = false
				state.analysis.passive = {}
			reason = ""
			return true
		"secure":
			if not Support.grounded(state, _rows, _mass) or _can_burn():
				return _reject("Secure a grounded craft with propulsion off.")
			if not state.secured:
				Support.engage(state, _mass)
		"release":
			Support.release(state)
			state.secure_on_contact = false
		"secure_on_contact":
			state.secure_on_contact = value > 0.0
		"cut":
			controls.throttle = 0.0
			for r in state.parts:
				if _rows[r.id].d.propellant != "solid":
					r.spool = 0.0
		"parachute": controls.parachute = true
		"cut_chute":
			controls.parachute = false
			for r in state.parts:
				r.canopy = 0.0
		_:
			if not controls.has(id):
				return _reject("Unknown control.")
			controls[id] = value
	if not _controls_valid(controls):
		return _reject("Choose a normalized control value.")
	if id == "throttle" and value > 0.0:
		Support.release(state)
	state.controls = controls
	state.coast = {}
	_readouts()
	reason = ""
	return true
