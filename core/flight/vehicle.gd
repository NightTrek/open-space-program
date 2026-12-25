extends RefCounted
## Planar flight around Vela. Public state contains only JSON values. Coordinates
## are inertial polar, with positive pitch measured from up towards east.

const Escape = preload("res://core/flight/escape.gd")
const MU := 2.4e13
const RADIUS := 1600000.0
const ATMOSPHERE_M := 80000.0
const HZ := 120
const DT := 1.0 / HZ
const SCHEMA := "vela-flight/1"
const TERMINAL := ["landed", "crashed"]
const PHASES := ["pad", "ascent", "coast", "insertion", "orbit", "deorbit",
	"reentry", "descent", "landed", "crashed"]
const MODES := ["manual", "retrograde", "launch", "return", "recover"]

var state: Dictionary = {}


static func _number(x: Variant) -> bool:
	return (x is int or x is float) and is_finite(x)


static func _valid_design(design: Dictionary) -> bool:
	if not design.get("stages") is Array or not _number(design.get("payload_kg")):
		return false
	if design.payload_kg <= 0.0:
		return false
	for key in ["parachute_area_m2", "capsule_area_m2", "deploy_altitude_m",
			"recovery_stroke_m", "recovery_g", "target_altitude_m"]:
		if key in design and (not _number(design[key]) or design[key] < 0):
			return false
	for stage in design.stages:
		if not stage is Dictionary:
			return false
		for key in ["dry_kg", "fuel_kg", "thrust_n", "exhaust_mps", "area_m2"]:
			if not _number(stage.get(key)) or stage[key] < 0:
				return false
		if stage.thrust_n > 0 and stage.exhaust_mps <= 0:
			return false
	return true


func configure(design: Dictionary) -> bool:
	if not _valid_design(design):
		return false
	var mass: float = design.payload_kg
	var fuel := 0.0
	for part in design.stages:
		mass += part.dry_kg + part.fuel_kg
		fuel += part.fuel_kg
	if not is_finite(mass):
		return false
	state = {
		"schema": SCHEMA, "design": design.duplicate(true), "stage": 0,
		"stage_fuel_kg": float(design.stages[0].fuel_kg) if design.stages else 0.0,
		"mass_kg": mass, "fuel_kg": fuel, "burned_kg": 0.0, "dropped_kg": 0.0,
		"tick": 0, "partial_tick": 0.0, "elapsed_s": 0.0, "angle_rad": 0.0,
		"altitude_m": 0.0, "vertical_mps": 0.0, "horizontal_mps": 0.0,
		"pitch_deg": 0.0, "throttle": 0.0, "phase": "pad", "mode": "manual",
		"guided": false, "target_altitude_m": float(design.get("target_altitude_m", 150000.0)),
		"max_altitude_m": 0.0, "peak_pressure_pa": 0.0, "impact_mps": 0.0,
		"parachute": false, "chute_fraction": 0.0, "advisory": "",
	}
	_readouts()
	return true


func restore(data: Dictionary) -> bool:
	if not data.get("schema") is String or data.schema != SCHEMA:
		return false
	if not data.get("design") is Dictionary or not _valid_design(data.design):
		return false
	for key in ["stage", "stage_fuel_kg", "mass_kg", "fuel_kg", "burned_kg", "dropped_kg",
			"tick", "partial_tick", "altitude_m", "throttle", "target_altitude_m",
			"max_altitude_m", "peak_pressure_pa", "impact_mps", "chute_fraction"]:
		if not _number(data.get(key)) or data[key] < 0:
			return false
	for key in ["angle_rad", "vertical_mps", "horizontal_mps", "pitch_deg"]:
		if not _number(data.get(key)):
			return false
	if data.stage != floor(data.stage) or data.stage > data.design.stages.size():
		return false
	# JSON decodes numbers as doubles. Verify conversion to the native clock
	# round-trips before conversion can turn a positive tick into a negative one.
	if data.tick != int(data.tick) or data.partial_tick >= 1 or data.throttle > 1:
		return false
	if data.get("phase") not in PHASES or data.get("mode") not in MODES:
		return false
	if not data.get("parachute") is bool or data.chute_fraction > 1:
		return false
	if data.mass_kg <= 0 or data.max_altitude_m < data.altitude_m:
		return false
	if data.phase == "pad" or data.phase in TERMINAL:
		if data.altitude_m != 0 or data.vertical_mps != 0 or data.horizontal_mps != 0:
			return false
	var active_mass: float = data.design.payload_kg
	var fuel := 0.0
	var launch_mass := active_mass
	for i in data.design.stages.size():
		var part: Dictionary = data.design.stages[i]
		launch_mass += part.dry_kg + part.fuel_kg
		if i >= data.stage:
			if i == data.stage and data.stage_fuel_kg > part.fuel_kg:
				return false
			fuel += data.stage_fuel_kg if i == data.stage else part.fuel_kg
			active_mass += part.dry_kg
	if data.stage == data.design.stages.size() and data.stage_fuel_kg != 0:
		return false
	if absf(fuel - data.fuel_kg) > 1e-6 or absf(active_mass + fuel - data.mass_kg) > 1e-6:
		return false
	if absf(data.mass_kg + data.burned_kg + data.dropped_kg - launch_mass) > 1e-6:
		return false
	# Finite inputs can still overflow when deriving velocity, orbital elements
	# or pressure. Validate the rebuilt telemetry without losing the live object.
	var previous := state
	state = data.duplicate(true)
	state.stage = int(state.stage)
	state.tick = int(state.tick)
	if not is_finite(_elements().e):
		state = previous
		return false
	_readouts()
	for value in state.values():
		if value is float and not is_finite(value):
			state = previous
			return false
	return true


func command(id: String, value: float = 0.0) -> bool:
	if state.is_empty() or not is_finite(value):
		return false
	match id:
		"launch", "guide":
			state.mode = "launch"
			state.phase = "ascent"
			state.throttle = 1.0
		"target":
			if value < 0:
				return false
			state.target_altitude_m = value
		"manual":
			state.mode = "manual"
		"throttle":
			if value < 0 or value > 1:
				return false
			if state.mode != "retrograde":
				state.mode = "manual"
			state.throttle = value
			if value > 0 and state.phase in TERMINAL:
				# Touchdown is an observation, not an irreversible sandbox lock.
				state.phase = "pad"
		"pitch":
			state.mode = "manual"
			state.pitch_deg = value
		"stage":
			if state.stage == state.design.stages.size():
				return false
			state.mode = "manual"
			_separate()
		"coast":
			state.mode = "manual"
			state.throttle = 0.0
		"retrograde":
			state.mode = "retrograde"
			state.pitch_deg = _retrograde()
		"return":
			state.mode = "return"
			state.phase = "deorbit"
		"parachute":
			state.parachute = true
		"cut":
			state.parachute = false
			state.chute_fraction = 0.0
		"abort":
			_release_pod()
			state.parachute = true
		_:
			return false
	_readouts()
	return true


func _separate() -> void:
	var part: Dictionary = state.design.stages[state.stage]
	var released: float = part.dry_kg + state.stage_fuel_kg
	state.dropped_kg += released
	state.mass_kg -= released
	state.fuel_kg -= state.stage_fuel_kg
	state.stage += 1
	if state.stage < state.design.stages.size():
		state.stage_fuel_kg = float(state.design.stages[state.stage].fuel_kg)
	else:
		state.stage_fuel_kg = 0.0
		state.fuel_kg = 0.0
		state.mass_kg = float(state.design.payload_kg)
		state.throttle = 0.0


func _release_pod() -> void:
	while state.stage < state.design.stages.size():
		_separate()
	state.mode = "recover"
	state.phase = "reentry"
	state.throttle = 0.0


func _retrograde() -> float:
	return rad_to_deg(atan2(-state.horizontal_mps, -state.vertical_mps))


## Observe automatically generated events as (name, elapsed_s) without
## accessing client clocks. Immediate commands belong to the caller's log.
func advance(seconds: float, on_event: Callable = Callable()) -> void:
	if state.is_empty() or state.phase in TERMINAL or not is_finite(seconds) or seconds <= 0:
		return
	var pending: float = state.partial_tick + seconds * HZ
	# Converting whole ticks through seconds introduces scale-dependent
	# roundoff. Snap only near the next boundary and keep true substeps.
	var ticks := floori(pending)
	if 1.0 - (pending - ticks) <= maxf(1e-10, 4e-16 * pending) and pending > ticks:
		ticks += 1
	state.partial_tick = maxf(0.0, pending - ticks)
	var observing := on_event.is_valid()
	var in_orbit: bool = state.phase == "orbit"
	while ticks > 0 and state.phase not in TERMINAL:
		var step := 0
		if state.phase == "pad" and state.mode == "manual" and state.throttle == 0:
			step = ticks
		elif state.altitude_m >= ATMOSPHERE_M and state.throttle == 0 and state.mode in ["manual", "retrograde", "recover"]:
			step = _vacuum_coast(ticks)
		if step == 0:
			var remaining := DT
			while remaining > 0 and state.phase not in TERMINAL:
				if not observing:
					remaining = _step(remaining)
					continue
				var begin: float = state.tick * DT + (DT - remaining)
				var first: int = state.stage
				var armed: bool = state.parachute
				var guiding: bool = state.mode == "launch"
				remaining = _step(remaining)
				var end: float = state.tick * DT + (DT - remaining)
				for discarded in range(first, state.stage):
					on_event.call("Separation", begin)
				if not armed and state.parachute:
					on_event.call("Deployment", begin)
				if guiding and state.phase == "orbit":
					in_orbit = true
					on_event.call("Orbit", begin)
				elif not guiding and state.mode in ["manual", "retrograde"] and state.altitude_m >= ATMOSPHERE_M:
					var conic := _elements()
					var stable: bool = conic.a > 0 and conic.peri >= ATMOSPHERE_M
					if stable and not in_orbit:
						on_event.call("Orbit", end)
					in_orbit = stable
				if state.phase in TERMINAL:
					on_event.call(state.phase.capitalize(), end)
			step = 1
		state.tick += step
		ticks -= step
	_readouts()


static func density(height: float) -> float:
	if height >= ATMOSPHERE_M:
		return 0.0
	return 1.225 * exp(-maxf(0, height) / 7500.0) * (1.0 - smoothstep(70000, ATMOSPHERE_M, height))


# Instantaneous osculating ellipse. For a parabolic or open trajectory
# periapsis still exists, but no finite apoapsis or return period does.
func _elements() -> Dictionary:
	var r: float = RADIUS + state.altitude_m
	var u: float = state.vertical_mps
	var v: float = state.horizontal_mps
	var momentum := r * v
	var reciprocal := 2.0 / r - (u * u + v * v) / MU
	# A speed computed from sqrt(2 mu/r) can straddle the zero-energy
	# boundary by a few binary64 ulps after squaring.
	if absf(reciprocal) * r <= 8.0 * Escape.EPS:
		reciprocal = 0.0
	var eccentricity := sqrt(pow(momentum * v / MU - 1.0, 2) + pow(momentum * u / MU, 2))
	if reciprocal == 0.0:
		eccentricity = 1.0
	return {
		"a": 1.0 / reciprocal if reciprocal > 0 else 0.0, "e": eccentricity, "alpha": reciprocal,
		"peri": momentum * momentum / (MU * (1.0 + eccentricity)) - RADIUS,
		"apo": (1.0 + eccentricity) / reciprocal - RADIUS if reciprocal > 0 else 0.0,
	}


func _guide(height: float, u: float, v: float, drag: float, capacity: float) -> void:
	var r := RADIUS + height
	var g := MU / (r * r)
	var circular := sqrt(MU / r)
	var remaining: float = state.target_altitude_m - height
	if height >= ATMOSPHERE_M and absf(remaining) < 1 and absf(u) < 0.2 and absf(v - circular) < 0.1:
		state.throttle = 0.0
		state.mode = "manual"
		state.phase = "orbit"
		state.pitch_deg = rad_to_deg(atan2(v, u))
		return
	# Track a climb speed derived from available braking distance. As the
	# vertical demand drops, spare thrust gradually becomes tangential.
	var climb := signf(remaining) * minf(sqrt(1.2 * g * absf(remaining)), 0.1 * absf(remaining))
	var up := clampf(g - v * v / r + drag * u + (climb - u) / 1.3, -capacity, capacity)
	var spare := sqrt(maxf(0, capacity * capacity - up * up))
	var east := clampf(u * v / r + drag * v + (circular - v) / 1.3, -spare, spare)
	state.pitch_deg = rad_to_deg(atan2(east, up))
	state.throttle = minf(1.0, sqrt(up * up + east * east) / capacity)
	state.phase = "insertion" if height >= ATMOSPHERE_M else "ascent"


func _drag_area(part: Dictionary) -> float:
	var body: float = part.area_m2 * 0.4 if part else state.design.get("capsule_area_m2", 3.0) * 1.15
	return body + 1.5 * state.design.get("parachute_area_m2", 400.0) * state.chute_fraction


# Return the remaining fraction of this tick if the active tank emptied.
func _step(dt: float) -> float:
	var stages: Array = state.design.stages
	if state.mode == "return" and _elements().peri <= 20000.0:
		_release_pod()
	if state.mode in ["launch", "return"]:
		while state.stage < stages.size() and (state.stage_fuel_kg <= 0 or stages[state.stage].thrust_n == 0):
			if state.stage + 1 == stages.size():
				state.mode = "manual"
				state.throttle = 0.0
				break
			_separate()
		if state.stage >= stages.size():
			state.mode = "manual"
			state.throttle = 0.0
	var h: float = state.altitude_m
	var u: float = state.vertical_mps
	var v: float = state.horizontal_mps
	var m: float = state.mass_kg
	var r := RADIUS + h
	var speed := sqrt(u * u + v * v)
	var rho := density(h)
	var pressure := 0.5 * rho * speed * speed
	var part: Dictionary = stages[state.stage] if state.stage < stages.size() else {}
	if state.mode == "recover" and u < 0 and h <= state.design.get("deploy_altitude_m", 2000.0):
		state.parachute = true
	if state.parachute:
		# Reef the canopy progressively under high pressure and airspeed.
		var opening := rho / (rho + 0.001) / (1 + pow(pressure / 2400.0, 2) + pow(speed / 180.0, 4))
		state.chute_fraction += (opening - state.chute_fraction) * (1.0 - exp(-dt / 2.0))
	var cda := _drag_area(part)
	var drag := 0.5 * rho * cda * speed / m
	var capacity: float = part.thrust_n if part and state.stage_fuel_kg > 0 else 0.0
	if state.mode == "launch":
		_guide(h, u, v, drag, capacity / m)
	elif state.mode in ["return", "retrograde"]:
		state.pitch_deg = _retrograde()
		if state.mode == "return":
			state.throttle = 1.0
	var thrust: float = capacity * state.throttle
	var flow: float = thrust / part.exhaust_mps if thrust > 0 else 0.0
	var spent := minf(state.stage_fuel_kg, dt * flow)
	var span := spent / flow if spent < dt * flow else dt
	var acceleration := thrust / (m - 0.5 * spent)
	var pitch := deg_to_rad(state.pitch_deg)
	var up := acceleration * cos(pitch)
	var east := acceleration * sin(pitch)
	# Symmetric drag impulses keep high-drag integrals dissipative. In vacuum
	# transport specific angular momentum exactly except for applied torque.
	var scale := 1.0 / (1.0 + 0.5 * span * drag)
	u *= scale
	v *= scale
	var mid_r := r + 0.5 * span * u
	var mid_u := u + 0.5 * span * (up + v * v / r - MU / (r * r))
	var mid_v := (r * v + 0.5 * span * east * r) / mid_r
	var h1 := h + mid_u * span
	var u1 := u + span * (up + mid_v * mid_v / mid_r - MU / (mid_r * mid_r))
	var v1 := (r * v + span * east * mid_r) / (RADIUS + h1)
	var end_drag := 0.5 * density(h1) * cda * sqrt(u1 * u1 + v1 * v1) / (m - spent)
	var end_scale := 1.0 / (1.0 + 0.5 * span * end_drag)
	u1 *= end_scale
	v1 *= end_scale
	state.mass_kg -= spent
	state.fuel_kg = maxf(0.0, state.fuel_kg - spent)
	state.stage_fuel_kg -= spent
	if state.stage_fuel_kg <= 0.0:
		if state.mode in ["manual", "retrograde"]:
			state.throttle = 0.0
		if state.stage + 1 == stages.size():
			state.fuel_kg = 0.0
	state.burned_kg += spent
	state.peak_pressure_pa = maxf(pressure, state.peak_pressure_pa)
	if h <= 0 and h1 <= 0:
		# The deck supplies a normal force until thrust can lift the craft.
		state.phase = "pad"
		state.vertical_mps = 0.0
		state.horizontal_mps = 0.0
	elif h1 <= 0:
		var fraction := h / (h - h1)
		state.angle_rad += fraction * span * mid_v / mid_r
		var vr := lerpf(u, u1, fraction)
		var vh := lerpf(v, v1, fraction)
		state.impact_mps = sqrt(vr * vr + vh * vh)
		var absorption: float = state.design.get("recovery_stroke_m", 0.5) * 9.80665 * state.design.get("recovery_g", 12.0)
		state.phase = "landed" if 0.5 * state.impact_mps * state.impact_mps <= absorption else "crashed"
		span *= fraction
		state.altitude_m = 0.0
		state.vertical_mps = 0.0
		state.horizontal_mps = 0.0
		state.throttle = 0.0
		state.mode = "manual"
	else:
		state.angle_rad += span * mid_v / mid_r
		state.altitude_m = h1
		state.max_altitude_m = maxf(h1, state.max_altitude_m)
		state.vertical_mps = u1
		state.horizontal_mps = v1
	return dt - span


# Advance a vacuum coast up to one tick before atmospheric entry. Use
# universal variables where the usual ellipse loses precision or is open.
func _vacuum_coast(ticks: int) -> int:
	var elements := _elements()
	var a: float = elements.a
	var e: float = elements.e
	if a <= 0 or e >= Escape.HIGH_E:
		var span := Escape.advance(state, elements, ticks, MU, RADIUS, ATMOSPHERE_M, HZ)
		if span > 0 and state.mode == "retrograde":
			state.pitch_deg = _retrograde()
		return span
	var r: float = RADIUS + state.altitude_m
	var momentum: float = r * state.horizontal_mps
	var n := sqrt(MU / (a * a * a))
	var e0 := atan2(r * state.vertical_mps / sqrt(MU * a), 1.0 - r / a)
	var m0 := e0 - e * sin(e0)
	if elements.peri < ATMOSPHERE_M and e > 0:
		if state.altitude_m <= ATMOSPHERE_M and state.vertical_mps <= 0:
			return 0
		var entry := TAU - acos(clampf((1.0 - (RADIUS + ATMOSPHERE_M) / a) / e, -1.0, 1.0))
		var until := fposmod(entry - e * sin(entry) - m0, TAU) / n
		ticks = mini(ticks, floori(until * HZ) - 1)
		if ticks <= 0 or until < 2 * DT:
			return 0
	var mean := m0 + ticks * DT * n
	var lo := mean - e
	var hi := mean + e
	for i in 55:
		var trial := (lo + hi) * 0.5
		if trial - e * sin(trial) < mean:
			lo = trial
		else:
			hi = trial
	var e1 := (lo + hi) * 0.5
	var beta := e / (1.0 + sqrt(1.0 - e * e))
	var turn := e1 - e0 + 2.0 * (atan2(beta * sin(e1), 1 - beta * cos(e1))
		- atan2(beta * sin(e0), 1 - beta * cos(e0)))
	var r1 := a * (1.0 - e * cos(e1))
	state.altitude_m = r1 - RADIUS
	state.vertical_mps = sqrt(MU * a) * e * sin(e1) / r1
	state.horizontal_mps = momentum / r1
	state.angle_rad += signf(momentum) * turn
	var highest: float = elements.apo if e1 - e0 >= fposmod(PI - e0, TAU) else state.altitude_m
	# The conic extremum and endpoint use different operations and can
	# round in opposite directions on a circular orbit.
	state.max_altitude_m = maxf(state.max_altitude_m, maxf(highest, state.altitude_m))
	if state.mode == "retrograde":
		state.pitch_deg = _retrograde()
	return ticks


func _readouts() -> void:
	state.elapsed_s = state.tick * DT
	state.guided = state.mode in ["launch", "return", "recover"]
	state.speed_mps = sqrt(state.vertical_mps ** 2 + state.horizontal_mps ** 2)
	state.airspeed_mps = state.speed_mps
	state.atmospheric_density = density(state.altitude_m)
	state.dynamic_pressure_pa = 0.5 * state.atmospheric_density * state.speed_mps ** 2
	var orbit := _elements()
	state.apoapsis_m = orbit.apo
	state.periapsis_m = orbit.peri
	state.bound = orbit.a > 0.0
	state.orbital_period_s = TAU * sqrt(orbit.a ** 3 / MU) if state.bound else 0.0
	state.thrust_n = 0.0
	state.mass_flow_kg_s = 0.0
	state.burn_remaining_s = 0.0
	var stages: Array = state.design.stages
	var part: Dictionary = stages[state.stage] if state.stage < stages.size() else {}
	state.drag_n = _drag_area(part) * state.dynamic_pressure_pa
	if not state.guided and (state.stage_fuel_kg <= 0.0 or part.thrust_n <= 0.0):
		state.throttle = 0.0
	if state.stage_fuel_kg > 0 and part.thrust_n > 0 and state.throttle > 0:
		state.thrust_n = part.thrust_n * state.throttle
		state.mass_flow_kg_s = state.thrust_n / part.exhaust_mps
		state.burn_remaining_s = state.stage_fuel_kg / state.mass_flow_kg_s
	state.twr = state.thrust_n / (state.mass_kg * MU / (RADIUS + state.altitude_m) ** 2)
	if state.phase not in TERMINAL and not state.guided:
		if state.altitude_m <= 0:
			state.phase = "pad"
		elif state.bound and orbit.peri >= ATMOSPHERE_M:
			state.phase = "orbit"
		elif state.vertical_mps < 0 and state.altitude_m < ATMOSPHERE_M:
			state.phase = "descent"
		else:
			state.phase = "ascent" if state.thrust_n > 0 else "coast"
	if state.mode == "recover":
		state.phase = "descent" if state.parachute else "reentry"
	state.advisory = _advisory()


func _advisory() -> String:
	if state.phase == "landed":
		return "Touchdown · Capsule recovered"
	if state.phase == "crashed":
		return "Impact exceeded the landing gear's energy rating"
	if state.mode == "launch":
		if state.target_altitude_m < ATMOSPHERE_M:
			return "Atmospheric target · Drag needs sustaining thrust"
		return "Guidance · Circularizing" if state.phase == "insertion" else "Guidance · Climbing"
	if state.mode == "return":
		return "Retrograde burn · Lowering periapsis"
	if state.parachute:
		return "Canopy inflating" if state.chute_fraction < 0.9 else "Canopy deployed"
	if state.mode == "recover":
		return "Capsule free · Waiting for deployment altitude"
	if state.phase == "orbit":
		return "Stable orbit · Ready for return" if state.fuel_kg > 0 else "Stable orbit · No return propellant"
	if state.stage_fuel_kg == 0 and state.stage < state.design.stages.size():
		return "Empty stage · Separate or coast"
	if state.phase == "pad" and state.throttle > 0 and state.twr <= 1:
		return "Thrust below weight"
	if state.phase == "descent":
		return "Descending · Parachute available"
	return "Manual flight"
