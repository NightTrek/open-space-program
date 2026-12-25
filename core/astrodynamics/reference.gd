extends "res://core/rigid/gravity_field.gd"
## Connect a physical flight to moving worlds without changing its local
## clock. The immutable launch epoch is shared by every separated piece.
const System = preload("res://core/astrodynamics/system.gd")
const Forecast = preload("res://core/astrodynamics/forecast.gd")
const Patch = preload("res://core/astrodynamics/patch.gd")
const StepCrossing = preload("res://core/astrodynamics/step_crossing.gd")
const PREFIX := "Gravity   "


func _init(epoch_s: float) -> void:
	launch_epoch_s = epoch_s


static func label(source: String, destination: String) -> String:
	return PREFIX + source.capitalize() + " → " + destination.capitalize()


static func successor(current: String, event: String) -> String:
	if not event.begins_with(PREFIX):
		return current
	for id in System.BODIES:
		if System.BODIES[id].parent == current or System.BODIES[current].parent == id:
			if label(current, id) == event:
				return id
	return ""


func inside_m(environment: Dictionary) -> float:
	var id := System.primary(environment)
	if not id:
		return INF
	var distance := System.sphere(id) - System.uncertainty(id)
	for other in System.BODIES:
		var b: Dictionary = System.BODIES[other]
		if b.parent == id:
			distance = minf(distance, b.orbit_m - System.sphere(other) - System.uncertainty(other))
	return distance


func _state(source: String, target: String, age: float, point: Dictionary) -> Dictionary:
	return {"position_m": point.position_m, "velocity_mps": point.velocity_mps,
		"environment": System.environment(target), "age_s": age, "event": label(source, target)}


func coast(origin: Dictionary, environment: Dictionary, hz: int, ticks: int) -> Dictionary:
	var source := System.primary(environment)
	if not source:
		return {}
	var start: float = origin.tick / float(hz)
	var hit := Patch.first(origin.p, origin.v, source, launch_epoch_s + start, ticks / float(hz))
	if not hit:
		return {}
	var boundary := mini(ticks, ceili(hit.time_s * hz))
	var elapsed: float = hit.time_s
	var remaining := maxf(0.0, boundary / float(hz) - elapsed)
	var events := [{"event": label(source, hit.destination), "age_s": start + elapsed}]
	var point := hit
	# A grazing pass can also leave the sphere before the next tick.
	while remaining > 0.0:
		var arc := Patch.arc(hit.position_m, hit.velocity_mps, hit.destination, hit.epoch_s)
		if not arc:
			return {}
		var next := Patch.next(arc, hit.destination, hit.epoch_s, remaining)
		if not next or elapsed + next.time_s <= elapsed:
			point = arc.at(remaining)
			break
		elapsed += next.time_s
		events.append({"event": label(hit.destination, next.destination), "age_s": start + elapsed})
		hit = next
		point = hit
		remaining = maxf(0.0, boundary / float(hz) - elapsed)
	if not point:
		return {}
	var out := _state(source, hit.destination, events[0].age_s, point)
	out.event = events[0].event
	out.crossings = events
	out.ticks = boundary
	return out


func swept(p: Array, v: Array, env: Dictionary, age: float,
		dt: float, dv: Array, shift: Array) -> Dictionary:
	var out := StepCrossing.advance(p, v, env, launch_epoch_s + age, dt, dv, shift)
	if out:
		for hit in out.crossings:
			hit.event = label(hit.source, hit.destination)
			hit.age_s = age + hit.time_s
	return out


func integrated(position_m: Array, velocity_mps: Array, environment: Dictionary, age_s: float) -> Dictionary:
	var source := System.primary(environment)
	var at := launch_epoch_s + age_s
	var target := System.destination(position_m, velocity_mps, source, at)
	if not target or target == source:
		return {}
	var point := System.convert(position_m, velocity_mps, source, target, at)
	return _state(source, target, age_s, point) if point else {}


func in_frame(state: Dictionary, frame_environment: Dictionary) -> Dictionary:
	var primary := System.primary(state.environment)
	var frame := System.primary(frame_environment)
	if not primary or not frame:
		return {}
	var out := {"primary": primary, "frame": frame,
		"altitude_m": System.F.norm(state.position_m) - state.environment.radius_m}
	if primary != frame:
		var epoch: float = launch_epoch_s + state.tick / float(state.hz)
		out.merge(System.convert(state.position_m, state.velocity_mps, primary, frame, epoch))
	return out


func after(state: Dictionary, seconds: float) -> Dictionary:
	var forecast := Forecast.new()
	if not forecast.build(state, launch_epoch_s + state.elapsed_s, seconds):
		return {}
	var out := forecast.at(seconds)
	if out:
		out.environment = state.environment if out.primary == forecast.primary else System.environment(out.primary)
	return out
