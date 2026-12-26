extends RefCounted
## Translation among body-centred, parallel inertial axes in one edition.
## Epochs are SI seconds from that edition's origin. No mutable selection or
## implicit look-up by physical constants is shared between contexts.
const Ephemeris = preload("res://core/astrodynamics/navigation_ephemeris.gd")
const Transfer = preload("res://core/astrodynamics/moving_transfer.gd")
const Origins = preload("res://core/astrodynamics/origins.gd")
const System = Origins.System
const F = System.F


# Distinct parents can also be nearly coincident. Neumaier summation
# retains local offsets even when an intermediate origin dwarfs them.
class VectorSum:
	var value := F.ZERO.duplicate()
	var residual := F.ZERO.duplicate()

	func add(vector: Array, sign_: float) -> void:
		for i in 3:
			var a: float = value[i]
			var b: float = vector[i] * sign_
			var total := a + b
			residual[i] += (a - total) + b if absf(a) >= absf(b) else (b - total) + a
			value[i] = total

	func total() -> Array:
		return F.add(value, residual)


class Context:
	var _entries: Dictionary[String, Ephemeris] = {}
	var _system := ""
	var _version := 0
	var _origin := {}
	var _root := ""
	var _reason := "Missing navigation definitions."

	var ok: bool:
		get: return _reason.is_empty()
	var reason: String:
		get: return _reason
	var system_id: String:
		get: return _system
	var version: int:
		get: return _version
	var date_origin: Dictionary:
		get: return _origin.duplicate()

	func _init(id: Variant, edition: Variant, origin: Variant, definitions: Variant) -> void:
		_reason = _read(id, edition, origin, definitions)

	func _read(id: Variant, edition: Variant, origin: Variant, definitions: Variant) -> String:
		if not id is String or not id or not F.whole(edition):
			return "Supply a system ID and integral edition."
		if not origin is Dictionary or not origin.get("scale") is String or not origin.scale \
				or not origin.get("epoch") is String or not origin.epoch:
			return "Supply the time scale and date of simulation zero."
		if not definitions is Dictionary or not definitions:
			return "Missing body definitions."
		# Dot assignment in GDScript creates StringName keys. Publish
		# plain strings, including for definitions assembled that way.
		for label in definitions:
			if not (label is String or label is StringName) or not label or not definitions[label] is Dictionary:
				return "Invalid body definition or identifier."
			var name := String(label)
			var entry := Ephemeris.new()
			var error := entry.read(definitions[label])
			if error:
				return name + " — " + error
			_entries[name] = entry
			if not entry.parent:
				if _root:
					return "Multiple roots in this edition."
				_root = name
		if not _root:
			return "No root in this edition."
		for name in _entries:
			var host := _entries[name].parent
			if host:
				if not _entries.has(host):
					return "Unknown parent for " + name + "."
				_entries[host].children.append(name)
		# Each body has one parent except the root. Anything unreachable
		# from that root must lead to a cycle. Avoid recursive depth limits.
		var pending := [_root]
		var reached := 0
		while pending:
			var next := _entries[pending.pop_back()]
			next.children.sort()
			next.children.make_read_only()
			pending.append_array(next.children)
			reached += 1
		if reached != _entries.size():
			return "Cycle in the parent hierarchy."
		_entries.make_read_only()
		_system = id
		_version = int(edition)
		_origin = {"scale": origin.scale, "epoch": origin.epoch}
		return ""

	func key(id: String) -> Dictionary:
		if not ok or not _entries.has(id):
			return {}
		return {"system_id": _system, "version": _version, "body_id": id}

	func has(identity: Variant) -> bool:
		return ok and identity is Dictionary and identity.size() == 3 \
			and identity.get("system_id") is String and identity.system_id == _system \
			and F.whole(identity.get("version")) and int(identity.version) == _version \
			and identity.get("body_id") is String and _entries.has(identity.body_id)

	func root() -> Dictionary:
		return key(_root)

	func parent(identity: Variant) -> Dictionary:
		return key(_entries[identity.body_id].parent) if has(identity) else {}

	func children(identity: Variant) -> Array[Dictionary]:
		var result: Array[Dictionary] = []
		if has(identity):
			for id in _entries[identity.body_id].children:
				result.append(key(id))
		return result

	func body(identity: Variant) -> Dictionary:
		if not has(identity):
			return {}
		var entry := _entries[identity.body_id]
		return {"key": key(identity.body_id), "parent": key(entry.parent), "mu": entry.mu,
			"radius_m": entry.radius_m, "sphere_m": entry.sphere_m}

	func sphere_m(identity: Variant) -> float:
		return _entries[identity.body_id].sphere_m if has(identity) else NAN

	## The child can be at periapsis at any queried epoch. A missing
	## bound gives no permission to skip an encounter search.
	func inside_m(identity: Variant) -> float:
		if not has(identity):
			return 0.0
		var entry := _entries[identity.body_id]
		if entry.parent and not entry.bounded():
			return 0.0
		var distance := entry.sphere_m - entry.slack_m
		for id in entry.children:
			var child := _entries[id]
			if not child.bounded():
				return 0.0
			distance = minf(distance, child.envelope.near_m - child.sphere_m - child.slack_m)
		return maxf(distance, 0.0)

	func local(identity: Variant, epoch_s: float, offset_s := 0.0) -> Dictionary:
		return _entries[identity.body_id].sample(epoch_s, offset_s) if has(identity) else {}

	func state(source: Variant, destination: Variant, epoch_s: float, offset_s := 0.0) -> Dictionary:
		return self.convert(F.ZERO, F.ZERO, source, destination, epoch_s, offset_s)

	func convert(p: Array, v: Array, source: Variant, destination: Variant, epoch_s: float, offset_s := 0.0) -> Dictionary:
		if not has(source) or not has(destination) or not is_finite(epoch_s + offset_s) or not F.valid(p) or not F.valid(v):
			return {}
		if source.body_id == destination.body_id:
			return {"position_m": p.duplicate(), "velocity_mps": v.duplicate()}
		# Remove the shared ancestor chain before sampling. The precision
		# of a moon-to-moon translation is independent of its host's range.
		var terms := {}
		var id: String = source.body_id
		while id != _root:
			terms[id] = 1.0
			id = _entries[id].parent
		id = destination.body_id
		while id != _root:
			terms[id] = terms.get(id, 0.0) - 1.0
			id = _entries[id].parent
		var position := VectorSum.new()
		var velocity := VectorSum.new()
		# Include the point itself before rounding the combined origin.
		position.add(p, 1.0)
		velocity.add(v, 1.0)
		for name in terms:
			if terms[name]:
				var d := _entries[name].sample(epoch_s, offset_s)
				if not d:
					return {}
				position.add(d.position_m, terms[name])
				velocity.add(d.velocity_mps, terms[name])
		var point := position.total()
		var speed := velocity.total()
		return {"position_m": point, "velocity_mps": speed} if F.valid(point) and F.valid(speed) else {}

	## Range comparisons only need the motion envelope. An encounter
	## additionally needs a fixed, positive sphere of influence.
	func motion_bounds(identity: Variant) -> Dictionary:
		if not has(identity):
			return {}
		var entry := _entries[identity.body_id]
		return entry.envelope.duplicate() if entry.motion_bounded() else {}

	func bounds(identity: Variant) -> Dictionary:
		if not has(identity):
			return {}
		var entry := _entries[identity.body_id]
		if not entry.bounded():
			return {}
		var data := entry.envelope.duplicate()
		data.merge({"source": entry.parent, "destination": identity.body_id, "sphere_m": entry.sphere_m,
			"source_key": key(entry.parent), "destination_key": key(identity.body_id)})
		return data

	func track(identity: Variant) -> Transfer.Body:
		var data := bounds(identity)
		if not data:
			return null
		var entry := _entries[identity.body_id]
		var path := Transfer.Body.new(data, entry.absolute(), entry.split())
		path.mu = entry.mu
		path.radius_m = entry.radius_m
		return path

	## The caller supplies a coast solved with the indicated parent's μ.
	## An unbounded ephemeris is distinct from an observed miss.
	func scan(orbit: Transfer.Coast, source: Variant, destination: Variant,
			epoch_s: float, first_s: float, last_s: float) -> Dictionary:
		var path := track(destination)
		if not path or not has(source) or path.bounds.source != source.body_id:
			return {"ok": false, "reason": "Supply a bounded child of this parent in the same edition.", "event": {}}
		var result := Transfer.Encounter.scan(orbit, _entries[source.body_id].mu, epoch_s, first_s, last_s,
			path.bounds, path.local, path.split_local)
		if result.event:
			result.event.source_key = path.bounds.source_key
			result.event.destination_key = path.bounds.destination_key
		return result


# Keep the original operation order down to the last bit for existing
# single-epoch Vela trajectories. Split epochs need the general traversal.
class _VelaContext extends Context:
	func convert(p: Array, v: Array, source: Variant, destination: Variant, epoch_s: float, offset_s := 0.0) -> Dictionary:
		if offset_s != 0.0:
			return super.convert(p, v, source, destination, epoch_s, offset_s)
		if not has(source) or not has(destination):
			return {}
		return System.convert(p, v, source.body_id, destination.body_id, epoch_s)


static func create(system_id: Variant, version: Variant, date_origin: Variant, definitions: Variant) -> Context:
	return Context.new(system_id, version, date_origin, definitions)


## Exact two-body limits for an elliptic relative orbit. Other trajectories
## can instead supply a certified radial envelope and acceleration bound.
static func kepler_bounds(a_m: float, e: float, parent_mu: float, uncertainty_m := 0.0) -> Dictionary:
	if not is_finite(a_m) or a_m <= 0.0 or not is_finite(e) or e < 0.0 or e >= 1.0 \
			or not is_finite(parent_mu) or parent_mu <= 0.0 or not is_finite(uncertainty_m) or uncertainty_m < 0.0:
		return {}
	var near_m := a_m * (1.0 - e)
	var far_m := a_m * (1.0 + e)
	var acceleration := parent_mu / near_m / near_m
	if near_m <= 0.0 or not is_finite(far_m) or not is_finite(acceleration) or acceleration <= 0.0:
		return {}
	var bounds := {"near_m": near_m, "far_m": far_m, "acceleration_mps2": acceleration, "uncertainty_m": uncertainty_m}
	# On an ellipse v² <= μ(1+e)/near. In the general conic bound
	# 2μ²/r⁵ + 24μv²/r⁴ this gives (26+24e)μ²/near⁵. A circle
	# has the sharper exact fourth derivative magnitude n⁴r.
	var fourth := (1.0 if e == 0.0 else 26.0 + 24.0 * e) * acceleration * acceleration / near_m
	if is_finite(fourth) and fourth > 0.0:
		bounds.fourth_mps4 = fourth
	return bounds


static func _vela_child(id: String) -> Dictionary:
	var b: Dictionary = System.BODIES[id]
	var period := TAU / System.rate(id)
	var definition := kepler_bounds(b.orbit_m, 0.0, System.BODIES[b.parent].mu)
	definition.sphere_m = System.sphere(id)
	definition.local = func(epoch_s: float): return System.local(id, epoch_s)
	definition.split_local = func(epoch_s: float, offset_s: float):
		return System.local(id, fmod(epoch_s, period) + fmod(offset_s, period))
	return definition


static func vela() -> Context:
	var definitions := {}
	for id in System.BODIES:
		var b: Dictionary = System.BODIES[id]
		var definition := {"parent": b.parent, "mu": b.mu, "radius_m": b.radius_m}
		if b.parent:
			definition.merge(_vela_child(id))
		definitions[id] = definition
	return _VelaContext.new(Origins.HOME.system_id, Origins.HOME.version,
		{"scale": "simulation", "epoch": "range zero"}, definitions)
