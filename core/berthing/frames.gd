extends RefCounted
## Body-centred inertial axes are parallel. Only position, velocity and
## the acceleration of the origin change between two such frames.
const Craft = preload("res://core/rigid/craft.gd")
const Reference = preload("res://core/astrodynamics/reference.gd")
const System = Reference.System
const F = Craft.F


static func comparable(a: Craft, b: Craft) -> bool:
	if (a.reference is Reference) != (b.reference is Reference):
		return false
	if a.state.environment == b.state.environment:
		return true
	for body in [a, b]:
		var env: Dictionary = body.state.environment
		if not body.reference is Reference or env != System.environment(System.primary(env)):
			return false
	return true


static func _acceleration(id: String, epoch: float) -> Array:
	var result := F.ZERO
	while System.BODIES[id].parent:
		var rate := System.rate(id)
		result = F.add(result, System.local(id, epoch).position_m, -rate * rate)
		id = System.BODIES[id].parent
	return result


# Project the receiver to the chaser's measured sample. Never compare two
# local vectors across a sphere edge or mutate a ship for an inspection.
static func receiver(a: Craft, b: Craft) -> Dictionary:
	if a.state.environment == b.state.environment:
		return b.state
	var epoch: float = a.reference.launch_epoch_s + a.state.tick / float(a.state.hz)
	var source := System.primary(b.state.environment)
	var destination := System.primary(a.state.environment)
	var projected := b.state.duplicate()
	projected.merge(System.convert(b.state.position_m, b.state.velocity_mps, source, destination, epoch), true)
	var gravity := Craft.O.gravity(b.state.position_m, b.state.environment.mu)
	var origin := F.add(_acceleration(source, epoch), _acceleration(destination, epoch), -1.0)
	projected.acceleration_mps2 = F.add(gravity, origin)
	return projected


# A clock correction is local to this solver interval. Other detached
# pieces continue to use their immutable, unmodified launch reference.
static func offset(body: Craft, shift_s: float) -> void:
	if shift_s != 0.0 and body.reference is Reference:
		body.reference = Reference.new(body.reference.launch_epoch_s + shift_s)


static func _notify(body: Craft, destination: Dictionary, observer: Callable, at: float) -> void:
	var previous: Dictionary = body.state.environment
	if previous == destination:
		return
	body.state.environment = destination.duplicate(true)
	body._refresh_field()
	if observer.is_valid():
		observer.call(Reference.label(System.primary(previous), System.primary(destination)), maxf(0.0, at))


static func shared(a: Craft, b: Craft, hit: Dictionary, offset_s: float,
		primary_events: Callable, target_events: Callable) -> void:
	_notify(a, hit.environment, primary_events, hit.age_s)
	_notify(b, hit.environment, target_events, hit.age_s + offset_s)


# Two collar faces can touch while the mathematical boundary runs
# between them. Place the new joint in the field of its mass centre.
static func latch(joint: Dictionary, a: Craft, b: Craft, offset_s: float,
		primary_events: Callable, target_events: Callable) -> void:
	if not a.reference:
		return
	var age: float = a.state.tick / float(a.state.hz)
	var hit := a.reference.integrated(joint.p, joint.v, a.state.environment, age)
	var destination: Dictionary = hit.environment if hit else a.state.environment
	if hit:
		joint.p = hit.position_m
		joint.v = hit.velocity_mps
	for body in [a, b]:
		var s: Dictionary = body.state
		if s.environment == destination:
			continue
		var point := System.convert(s.position_m, s.velocity_mps, System.primary(s.environment),
			System.primary(destination), a.reference.launch_epoch_s + age)
		s.position_m = point.position_m
		s.velocity_mps = point.velocity_mps
		s.coast = {}
	_notify(a, destination, primary_events, age)
	_notify(b, destination, target_events, age + offset_s)
