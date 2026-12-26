extends RefCounted
## A massless trajectory described by its displacement from an analytic
## Kepler reference. This field is private to one detached comparison.
const Frames = preload("res://core/astrodynamics/navigation_frames.gd")
const Coast = preload("res://core/projection/coast.gd")
const F = Frames.F
const ZERO := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]

var frames: Frames.Context
var primary: Dictionary
var origin_s: float
var epoch_offset_s := 0.0
var frame: Dictionary
var bodies: Array[Dictionary] = []
var orbit := Coast.new()
var initial: Dictionary
var supplied: Dictionary
var translation_error_m := 0.0
var translation_error_mps := 0.0
var cancel: Callable
var status := ""
var reason := ""
var evaluations := 0
var ephemeris_samples := 0
var bounded_motion := true
var _cache := {}


func stop(tag: String, message: String) -> void:
	if not status:
		status = tag
		reason = message


func stopped() -> bool:
	if not status and cancel.is_valid() and cancel.call():
		stop("cancelled", "Coast comparison cancelled.")
	return not status.is_empty()


# Differential acceleration toward d between the field point r and
# the origin. For |r| << |d| evaluate k³ - 1 without subtracting two
# nearly equal numbers. k = |d-r|/|d|, q = k² - 1 = r·(r-2d)/|d|².
# Near the other mass the direct expression is better conditioned.
static func tide(mu: float, r: Array, d: Array, gap: Array) -> Array:
	if not mu:
		return F.ZERO
	var distance := F.norm(d)
	var near := F.norm(gap)
	if not distance or not near or not is_finite(distance + near):
		return []
	var acceleration := mu / near / near
	if F.norm(r) >= 0.5 * distance:
		return F.add(F.scale(gap, acceleration / near), d, -mu / distance / distance / distance)
	var q := F.dot(F.scale(r, 1.0 / distance), F.scale(F.add(r, d, -2.0), 1.0 / distance))
	var k := near / distance
	var shape := q * (3.0 + q * (3.0 + q)) / (1.0 + k * k * k)
	return F.scale(F.add(r, d, shape), -acceleration / near)


# Only unmatched parent edges contribute to the relative motion.
func _body(key: Dictionary) -> Dictionary:
	var item := frames.body(key)
	var links := {}
	for start in [key, primary]:
		var child: Dictionary = start
		while child and child != frames.root():
			if links.has(child.body_id):
				links.erase(child.body_id)
			else:
				links[child.body_id] = child
			child = frames.parent(child)
	item.acceleration_mps2 = 0.0
	item.uncertainty_m = 0.0
	item.bounded = true
	for link in links.values():
		var bounds := frames.motion_bounds(link)
		if not bounds:
			item.bounded = false
			bounded_motion = false
		else:
			item.acceleration_mps2 += bounds.acceleration_mps2
			item.uncertainty_m += bounds.uncertainty_m
	return item


func prepare(context: Frames.Context, centre: Dictionary, keys: Array, epoch_s: float, state: Dictionary) -> void:
	frames = context
	primary = frames.key(centre.body_id)
	origin_s = epoch_s
	frame = frames.key(state.get("frame_key", primary).body_id)
	bodies.append(_body(primary))
	var ids := []
	for key in keys:
		if stopped():
			return
		if not frames.has(key) or key.body_id == primary.body_id or key.body_id in ids:
			stop("invalid", "Select distinct perturbers from the primary's system edition.")
			return
		ids.append(key.body_id)
	ids.sort()
	for id in ids:
		if stopped():
			return
		bodies.append(_body(frames.key(id)))
	supplied = {"position_m": state.position_m.duplicate(), "velocity_mps": state.velocity_mps.duplicate()}
	initial = frames.convert(supplied.position_m, supplied.velocity_mps, frame, primary, epoch_s, epoch_offset_s)
	if not initial:
		stop("unavailable", "The initial state cannot be translated to the primary.")
		return
	# A remote primary can exceed the precision of the supplied local
	# coordinates. Report the measurable loss separately from RK error.
	if frame != primary:
		var returned := frames.convert(initial.position_m, initial.velocity_mps, primary, frame, epoch_s, epoch_offset_s)
		if not returned:
			stop("unavailable", "The initial observation frame is unavailable.")
			return
		translation_error_m = F.norm(F.add(returned.position_m, supplied.position_m, -1.0))
		translation_error_mps = F.norm(F.add(returned.velocity_mps, supplied.velocity_mps, -1.0))
	var radius := F.norm(initial.position_m)
	if not is_finite(radius):
		stop("unavailable", "The initial radius exceeds numerical range.")
		return
	if not radius or not bodies[0].mu:
		return
	# A point mass has no solid surface. Use the initial radius for the
	# inactive altitude datum required by Coast. Only actual radii can
	# terminate the physical trajectory. A nominal conic may pass below it.
	var datum: float = bodies[0].radius_m if bodies[0].radius_m else radius
	var env := {"mu": bodies[0].mu, "radius_m": datum, "surface": false,
		"density_kg_m3": 0.0, "pressure_pa": 0.0}
	if not orbit.read_at_epoch(initial.merged({"environment": env}), origin_s + epoch_offset_s):
		stop("unavailable", "Cannot solve the initial two-body reference.")


func restart_step() -> void:
	_cache.clear()


func at(t: float) -> Dictionary:
	if stopped():
		return {}
	if _cache.has(t):
		return _cache[t]
	var reference := initial
	if t:
		if bodies[0].mu:
			reference = orbit.at(t)
		else:
			# Retain a small linear displacement until after subtracting
			# a distant moving origin. Adding it to p0 can round it away.
			var position := Frames.VectorSum.new()
			position.add(initial.position_m, 1.0)
			position.add(initial.velocity_mps, t)
			reference = {"position_m": position.value, "velocity_mps": initial.velocity_mps,
				"remainder_m": position.residual}
	if not reference or not F.valid(reference.position_m) or not F.valid(reference.velocity_mps):
		stop("unavailable", "The reference conic is singular or unavailable.")
		return {}
	var origins := [{"position_m": F.ZERO, "velocity_mps": F.ZERO}]
	for i in range(1, bodies.size()):
		if stopped():
			return {}
		ephemeris_samples += 1
		var point := frames.state(bodies[i].key, primary, origin_s, epoch_offset_s + t)
		if not point:
			stop("unavailable", "Missing ephemeris for " + bodies[i].key.body_id + ".")
			return {}
		if bodies[i].mu and not F.norm(point.position_m):
			stop("unavailable", "A perturber coincides with the primary.")
			return {}
		origins.append(point)
	var value := {"reference": reference, "origins": origins}
	_cache[t] = value
	return value


# The correction is a separate addend. Subtract the origin from the
# analytic reference first to preserve a small close-approach vector.
static func relative(data: Dictionary, correction: Array, i: int) -> Dictionary:
	var p := F.add(data.reference.position_m, data.origins[i].position_m, -1.0)
	if data.reference.has("remainder_m"):
		p = F.add(p, data.reference.remainder_m)
	var v := F.add(data.reference.velocity_mps, data.origins[i].velocity_mps, -1.0)
	return {"position_m": F.add(p, correction), "velocity_mps": F.add(v, correction.slice(3))}


func derivative(t: float, y: Array) -> Array:
	var data := at(t)
	if not data:
		return []
	evaluations += 1
	var offset := y.slice(0, 3)
	var centre: Array = data.reference.position_m
	if data.reference.has("remainder_m"):
		offset = F.add(offset, data.reference.remainder_m)
	var p := F.add(centre, offset)
	var a := tide(bodies[0].mu, offset, F.scale(centre, -1.0), F.scale(p, -1.0))
	if not a:
		stop("unavailable", "Singular primary gravity.")
		return []
	var sum := Frames.VectorSum.new()
	sum.add(a, 1.0)
	for i in range(1, bodies.size()):
		var d: Array = data.origins[i].position_m
		var gap := F.add(F.add(d, centre, -1.0), offset, -1.0)
		var effect := tide(bodies[i].mu, p, d, gap)
		if not effect:
			stop("unavailable", "Singular perturbation from " + bodies[i].key.body_id + ".")
			return []
		sum.add(effect, 1.0)
	var value := y.slice(3) + sum.total()
	if not F.valid(value, 6):
		stop("precision", "The differential acceleration exceeds numerical range.")
		return []
	return value


# Positive root of |v| h + A h²/2 = r/2, in a cancellation-free form.
static func _half_range(r: float, v: float, a: float) -> float:
	var rate := v + sqrt(v * v + a * r)
	return r / rate if rate else INF


# Bootstrap a safe local time scale. Until any separation halves, each
# point gravity is at most four times its initial magnitude. The same
# bound on relative travel then prevents a rapid hit between RK stages.
func geometry(data: Dictionary, y: Array) -> Dictionary:
	var h := INF
	var acceleration := 0.0
	var ranges := []
	var r := F.norm(F.add(data.reference.position_m, y))
	for i in bodies.size():
		var motion := relative(data, y, i)
		var distance := F.norm(motion.position_m)
		var speed := F.norm(motion.velocity_mps)
		var mu: float = bodies[i].mu
		if not is_finite(distance + speed) or (not distance and mu):
			stop("unavailable", "Invalid separation from a gravitating centre.")
			return {}
		ranges.append([distance, speed])
		if not mu:
			continue
		if not i:
			acceleration += 4.0 * mu / distance / distance
			continue
		var track: Dictionary = data.origins[i]
		var d := F.norm(track.position_m)
		h = minf(h, _half_range(d, F.norm(track.velocity_mps), bodies[i].acceleration_mps2))
		var limit := 4.0 * (mu / distance / distance + mu / d / d)
		# The point-field Jacobian has norm 2μ/ρ³. In a distant
		# nearly uniform field bound only its physical tidal variation.
		var gap := 0.5 * d - 1.5 * r
		if gap > 0.0 and (bodies[0].mu or bodies[0].radius_m):
			limit = minf(limit, 3.0 * r * (mu / gap / gap / gap))
		acceleration += limit
	for i in bodies.size():
		if bodies[i].mu or bodies[i].radius_m:
			h = minf(h, _half_range(ranges[i][0], ranges[i][1], acceleration + bodies[i].acceleration_mps2))
	if bodies[0].mu:
		var baseline := F.norm(data.reference.position_m)
		h = minf(h, _half_range(baseline, F.norm(data.reference.velocity_mps), 4.0 * bodies[0].mu / baseline / baseline))
	return {"step_s": h, "acceleration_mps2": acceleration}
