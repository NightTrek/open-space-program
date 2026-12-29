extends "res://core/rigid/body.gd"
## Six-axis active flight. Commands change actuators, never velocity or pose.
const GravityField = preload("res://core/rigid/gravity_field.gd")
const LoadSample = preload("res://core/rigid/load_sample.gd")
var _load_sample: LoadSample
var _retry_coast := false
var _inside_squared := INF
var reference: GravityField:
	set(value):
		reference = value
		_refresh_field()


func _refresh_field() -> void:
	var radius := reference.inside_m(state.environment) if reference and state else INF
	_inside_squared = radius * radius


## Unbound trials use the local clock as their world clock. A linked
## flight supplies the same launch origin to all of its separated pieces.
func launch_epoch_s() -> float:
	return reference.launch_epoch_s if reference else 0.0


## Epoch of the actual inertial sample. The fractional tick is pending
## integration and has no corresponding solved position or attitude yet.
func solved_epoch_s() -> float:
	return launch_epoch_s() + state.tick / float(state.hz) if state else NAN


func recording_loads() -> bool:
	return _load_sample != null


func record_loads(enabled: bool) -> bool:
	if not state:
		return false
	if enabled != recording_loads():
		_load_sample = LoadSample.new() if enabled else null
	return true


## Detached diagnostic data, produced only on request. The installation
## and the observation belong to this body even after another one separates.
func load_observation() -> Dictionary:
	if not state or not _rows:
		return {}
	return {"rows": LoadSample.installation(_rows), "elapsed_s": state.elapsed_s, "secured": state.secured,
		"sample": _load_sample.read(state) if _load_sample else {}}


func _adopt(craft) -> bool:
	var adopted := super._adopt(craft)
	_load_sample = craft._load_sample
	_refresh_field()
	return adopted


func _rebase(hit: Dictionary, observer: Callable, accounting: Callable, previous: Dictionary = {}) -> void:
	# Observers only see flight events. Burn accounting also needs both
	# sides of the translation so it cannot count a change of origin as
	# physical impulse. Only the position, velocity and central body move.
	if accounting.is_valid() and previous.is_empty():
		_readouts()
		previous = state.duplicate()
	state.environment = hit.environment
	state.position_m = hit.position_m
	state.velocity_mps = hit.velocity_mps
	state.coast = {}
	_refresh_field()
	_retry_coast = true
	if accounting.is_valid():
		_readouts()
		accounting.call(previous, state)
	if observer.is_valid():
		for crossing in hit.get("crossings", [hit]):
			observer.call(crossing.event, crossing.age_s)


func _check_field(observer: Callable, accounting: Callable) -> void:
	var s := state
	if reference and F.dot(s.position_m, s.position_m) >= _inside_squared:
		var hit := reference.integrated(s.position_m, s.velocity_mps, s.environment, s.tick / float(s.hz))
		if hit:
			_rebase(hit, observer, accounting)


func _piece(parts: Array, impulse: Array, at: Array):
	var piece = get_script().new(_library)
	piece.state = snapshot()
	piece.reference = reference
	var s: Dictionary = piece.state
	s.parts = parts.duplicate(true)
	s.contact_count = 0
	s.ground_n = 0.0
	s.coast = {}
	Support.release(s)
	if not piece._rebuild():
		return null
	var kg: Dictionary = piece._mass
	var offset := F.add(kg.center, _mass.center, -1.0)
	var dv := F.add(F.cross(s.angular_rps, offset), impulse, 1.0 / kg.kg)
	var angular_impulse := F.cross(F.add(at, kg.center, -1.0), impulse)
	s.position_m = F.add(s.position_m, F.rotate(s.attitude_q, offset))
	s.velocity_mps = F.add(s.velocity_mps, F.rotate(s.attitude_q, dv))
	s.angular_rps = F.add(s.angular_rps, F.apply(kg.inverse, angular_impulse))
	s.burned_kg = 0.0
	for a in piece._rows.values():
		s.burned_kg += a.d.fuel_kg * a.r.fill - a.r.fuel_kg
	Analysis.subset(piece._rows, s)
	piece._readouts()
	return piece


# Detach a connected subtree. Impulse is expressed in body N s at the
# released connector. The receiver and donor both retain their own COM.
func detach(ids: Array, impulse_ns := []):
	if ids.is_empty() or ids.size() >= _rows.size() or (not impulse_ns.is_empty() and not F.valid(impulse_ns)):
		return null
	var chosen := {}
	for id in ids:
		if not F.whole(id) or not _rows.has(int(id)) or chosen.has(int(id)):
			return null
		chosen[int(id)] = true
	var root := 0
	var left := []
	var right := []
	for r in state.parts:
		if not chosen.has(r.id):
			if chosen.has(r.parent):
				return null
			left.append(r)
		else:
			if r.parent == 0:
				return null
			var copy: Dictionary = r.duplicate(true)
			if not chosen.has(r.parent):
				if root:
					return null
				root = r.id
				copy.parent = 0
				copy.released = _rows[root].d.specs.has("release_ns")
			right.append(copy)
	if not root:
		return null
	var at: Array = _rows[root].r.p_m
	var impulse := F.ZERO if impulse_ns.is_empty() else impulse_ns
	var fragment = _piece(right, impulse, at)
	var remaining = _piece(left, F.scale(impulse, -1.0), at)
	if fragment == null or remaining == null:
		return null
	if _load_sample:
		var parent: int = _rows[root].r.parent
		fragment._load_sample = LoadSample.released(fragment.state, root, parent, at, impulse, true)
		remaining._load_sample = LoadSample.released(remaining.state, root, parent, at, F.scale(impulse, -1.0), false)
	fragment.state.impulse_ns = 0.0
	_adopt(remaining)
	return fragment


func stage() -> Array:
	if state.is_empty() or state.stage == -1:
		return []
	Support.release(state)
	var selected: int = state.stage
	var collars := []
	for a in _rows.values():
		if a.r.stage != selected or not a.r.enabled:
			continue
		if not a.d.engine.is_empty():
			a.r.lit = true
		if a.r.parent != 0 and a.d.specs.has("release_ns") and not a.r.released:
			collars.append(a)
	# If multiple release branches nest, detach the innermost child first.
	collars.sort_custom(func(a, b): return a.depth > b.depth if a.depth != b.depth else a.r.id < b.r.id)
	# Keep one attachment index across nested cuts. Each detach still
	# rebuilds the two live geometries and applies the next real impulse.
	var children := Assembly.child_index(_rows) if not collars.is_empty() else {}
	var emitted := []
	for a in collars:
		var parent: Dictionary = _rows[a.r.parent]
		var line := F.add(a.r.p_m, parent.r.p_m, -1.0)
		var distance := F.norm(line)
		if distance == 0.0:
			line = F.rotate(a.r.q, [0.0, -1.0, 0.0])
			distance = 1.0
		var kick := F.scale(line, a.d.specs.release_ns / distance)
		var detached = detach(Assembly.branch(_rows, children, a.r.id), kick)
		if detached:
			emitted.append(detached)
	state.coast = {}
	_readouts()
	return emitted


# Retain a common vacuum epoch across saves and display frames. The
# propagator returns a shorter whole-tick span before atmospheric entry.
func _coast(ticks: int, observer: Callable, accounting: Callable) -> int:
	var s := state
	if F.norm(s.position_m) < s.environment.radius_m + O.boundary(s.environment, _reach) or _can_burn():
		return 0
	var wheel := Wheels.drive(_layout.wheels, Airframe.axes(s.controls, s.angular_rps), 0.0)
	if wheel.torque != F.ZERO:
		return 0
	var a: Dictionary = s.coast
	if a.is_empty():
		a = {"p": s.position_m, "v": s.velocity_mps, "tick": s.tick, "q": s.attitude_q, "w": s.angular_rps}
	var previous: int = s.tick - a.tick
	var result := O.arc(a.p, a.v, s.environment, s.hz, previous + ticks, _reach)
	if result.is_empty() or result[0] <= previous:
		return 0
	# Search from the retained epoch. Splitting a long time advance or
	# restoring a checkpoint cannot skip an encounter between samples.
	var hit := reference.coast(a, s.environment, s.hz, result[0]) if reference else {}
	if hit and hit.ticks > previous:
		result[0] = hit.ticks
	else:
		hit = {}
	# Depletion can end powered motion inside a single control interval.
	# Settle that impulse in the old frame before any passive translation.
	var prior := {}
	if hit and accounting.is_valid():
		_readouts()
		prior = s.duplicate()
	var span: int = result[0] - previous
	var dt := 1.0 / float(s.hz)
	var free := F.free_turn(a.get("q", s.attitude_q), a.get("w", s.angular_rps),
		_mass.tensor, wheel.before, (result[0] if a.has("q") else span) * dt)
	if free:
		s.attitude_q = free[0]
		s.angular_rps = free[1]
	else:
		for i in span:
			var turn := F.turn(s.attitude_q, s.angular_rps, F.ZERO, _mass, dt, wheel.before, wheel.before)
			s.attitude_q = turn[0]
			s.angular_rps = turn[1]
	s.tick += span
	if hit:
		_rebase(hit, observer, accounting, prior)
	else:
		s.coast = a
		s.position_m = result[1]
		s.velocity_mps = result[2]
	Analysis.passive(s, _rows, s.tick - span)
	if _load_sample:
		_load_sample.coast(s)
	return span


# Bound travel for the entire measured drift. Both endpoints may be
# below the inner safe radius even when the intervening arc is not.
func _sweep(dv: Array, shift: Array, at: float, dt: float) -> Dictionary:
	var s := state
	var r := F.norm(s.position_m)
	var gravity: float = s.environment.mu / (r * r) if r > 0.0 else 0.0
	var far := r + F.norm(shift) + dt * (F.norm(s.velocity_mps) + 0.5 * (F.norm(dv) + gravity * dt))
	if far * far < _inside_squared:
		return {}
	return reference.swept(s.position_m, s.velocity_mps, s.environment, at, dt, dv, shift)


func _step(max_dt: float, observer: Callable, at: float, measure: Callable,
		sample: LoadSample, accounting: Callable) -> float:
	var s := state
	# Seed support only at the start of the flight. Later substeps of tick
	# zero have their own contact result, even when still near the surface.
	var grounded: bool = s.contact_count > 0 or (at == 0.0 and Support.grounded(s, _rows, _mass))
	var prior := _mass
	var air := O.sample(s)
	var near_surface: bool = s.environment.density_kg_m3 == 0.0 and s.environment.surface \
		and F.norm(s.position_m) < s.environment.radius_m + _reach
	var axes := Airframe.axes(s.controls, s.angular_rps)
	var groups := _demand(air)
	var available := Propulsion.duration(groups, max_dt)
	var aero := Airframe.interval(_layout.members, prior, s, air, axes, available)
	var dt: float = aero.dt
	var fixed_direction: bool = aero.fixed_direction
	var trace := {}
	var initial_rates: Array = s.angular_rps
	if s.analysis.enabled or sample:
		trace = Analysis.Structure.begin(_rows)
	if s.analysis.enabled:
		air.center = prior.at
		var planet := F.rotate(F.conjugate(s.attitude_q), s.environment.rotation_rps)
		air.rotation = F.vector(F.add(initial_rates, planet, -1.0))
	var burn := Propulsion.fire(groups, prior, axes, dt, trace)
	if sample:
		sample.motors(trace, _layout.motors)
	# Keep per-member load recording in engine/air/contact order. Only
	# inflate canopies for the accepted duration, exactly once.
	if aero.changed_canopy or not trace.is_empty():
		aero = Airframe.forces(_layout.members, prior, s, air, axes, dt, trace)
	if sample:
		sample.aero(trace)
	var torque := F.add(burn.torque, F.array(aero.torque))
	var force := F.add(burn.body, F.array(aero.force))
	var delta := F.ZERO
	var midpoint := prior
	if burn.used > 0.0:
		_mass = _layout.properties()
		delta = F.add(_mass.center, prior.center, -1.0)
		var tensor := []
		for i in 6:
			tensor.append(0.5 * (prior.tensor[i] + _mass.tensor[i]))
		midpoint = {"tensor": tensor, "inverse": F.inverse(tensor)}
		torque = F.add(torque, F.cross(delta, force), -0.5)
	var wheel := Wheels.drive(_layout.wheels, axes, dt)
	var turn := F.turn(s.attitude_q, s.angular_rps, torque, midpoint, dt, wheel.before, wheel.after)
	var mass_factor: float = dt / (prior.kg - 0.5 * burn.used)
	if burn.used > 1e-7 * prior.kg:
		mass_factor = dt * log(prior.kg / _mass.kg) / burn.used
	var dv := F.rotate(turn[2], F.scale(force, mass_factor))
	if fixed_direction:
		dv = F.add(F.rotate(turn[2], F.scale(burn.body, mass_factor)),
			F.rotate(s.attitude_q, F.scale(F.array(aero.force), mass_factor)))
	var shift := F.rotate(turn[2], delta)
	var crossing := _sweep(dv, shift, at, dt) if reference else {}
	O.translate(s, dv, shift, dt)
	if burn.used > 0.0:
		var prior_burned: float = s.burned_kg
		s.burned_kg += burn.used
		if measure.is_valid():
			# Only the thrust vector changes velocity. Opposed jets still
			# spend propellant. Use the actual meter increment so a receipt
			# and a replay use one rounding history, including previous burns.
			measure.call(F.rotate(turn[2], F.scale(burn.body, mass_factor)),
				burn.thrust * mass_factor, s.burned_kg - prior_burned)
		var angular := F.add(s.angular_rps, turn[1])
		var transported := F.rotate(turn[2], F.cross(angular, delta))
		s.velocity_mps = F.add(s.velocity_mps, transported, 0.5)
		if crossing:
			crossing.velocity_mps = F.add(crossing.velocity_mps, transported, 0.5)
	s.attitude_q = turn[0]
	s.angular_rps = turn[1]
	s.impulse_ns += burn.thrust * dt
	if crossing:
		_rebase(crossing, observer, accounting)
	Contact.solve(s, _rows, _mass, dt, _reach, trace)
	# The final substep and any restraint share the solved tick's clock.
	# Keep split-step times inside that tick even if the sum rounds past it.
	var finish: float = (s.tick + 1) / float(s.hz)
	if dt < max_dt:
		finish = clampf(at + dt, s.tick / float(s.hz), finish)
	if sample:
		sample.finish(s, _rows, trace, initial_rates, dt, finish)
	if s.analysis.enabled:
		Analysis.step(s, _rows, trace, air, initial_rates, dt, finish, not grounded and s.contact_count > 0)
	_retry_coast = _retry_coast or burn.depleted or (air.rho > 0.0 and F.norm(s.position_m) >= s.environment.radius_m + O.Flight.ATMOSPHERE_M)
	if not _retry_coast and near_surface:
		_retry_coast = F.norm(s.position_m) >= s.environment.radius_m + _reach
	if observer.is_valid():
		if burn.depleted:
			observer.call("Fuel depleted", finish)
		if grounded != (s.contact_count > 0):
			observer.call("Touchdown" if s.contact_count else "Liftoff", finish)
	return dt


func advance(seconds: float, on_event := Callable(), on_translation := Callable()) -> bool:
	if state.is_empty() or not is_finite(seconds) or seconds < 0:
		return _reject("Choose a finite nonnegative flight interval.")
	var s := state
	var pending: float = seconds * s.hz
	if not is_finite(pending) or pending >= 9223372036854775808.0:
		return _reject("This interval exceeds the integer tick representation.")
	var whole := floori(pending)
	# Separate the complete ticks before adding the saved fractional
	# phase. A whole-second jump cannot round away an earlier partial tick.
	var phase: float = pending - whole + s.partial_tick
	if phase >= 1.0 or 1.0 - phase <= 1e-10:
		whole += 1
		phase = maxf(0.0, phase - 1.0)
	if whole > 0x7fffffffffffffff - s.tick:
		return _reject("The resulting epoch exceeds the integer tick representation.")
	return advance_to_tick(s.tick + whole, phase, on_event, on_translation)


## Controllers schedule exact integer boundaries. Converting a long coast to
## seconds and multiplying back can miss an ignition by almost one tick.
## The fractional phase is unintegrated time carried into the next call.
func advance_to_tick(target: int, phase := 0.0, on_event := Callable(), on_translation := Callable(),
		measure := Callable()) -> bool:
	var s := state
	if s.is_empty() or not is_finite(phase) or phase < 0.0 or phase >= 1.0:
		return _reject("Expected a prepared craft and a valid fractional tick.")
	if target < s.tick or (target == s.tick and phase < s.partial_tick):
		return _reject("Flight time cannot move backwards.")
	var whole: int = target - s.tick
	s.partial_tick = phase
	var quantum := 1.0 / float(s.hz)
	_retry_coast = true
	if whole > 0:
		_check_field(on_event, on_translation)
	while whole > 0:
		if s.secured:
			Support.coast(s, whole)
			Analysis.passive(s, _rows, s.tick - whole)
			break
		if _retry_coast:
			_retry_coast = false
			whole -= _coast(whole, on_event, on_translation)
			if not whole:
				break
			if _retry_coast:
				continue
		s.coast = {}
		var left := quantum
		# The observer retains only the final measured step of this
		# interval. A surface restraint can end integration at any tick.
		var sample := _load_sample if whole == 1 or s.secure_on_contact else null
		while left > 0.0:
			var epoch: float = s.tick * quantum + (quantum - left)
			left -= _step(left, on_event, epoch, measure, sample, on_translation)
		s.tick += 1
		whole -= 1
		if reference:
			_check_field(on_event, on_translation)
		if s.secure_on_contact and s.contact_count > 0 and not _can_burn():
			Support.engage(s, _mass)
			if on_event.is_valid():
				on_event.call("Secured", s.tick / float(s.hz))
	_readouts()
	reason = ""
	return true
