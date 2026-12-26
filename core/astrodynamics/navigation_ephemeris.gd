extends RefCounted
## A navigation snapshot of one parent-relative trajectory. Accept a
## sampler without an envelope for coordinates only. Missing bounds can
## never certify an encounter-free radial interval.
const F = preload("res://core/rigid/frame.gd")
const EPS := preload("res://core/flight/escape.gd").EPS
const LIMITS := ["near_m", "far_m", "acceleration_mps2", "uncertainty_m"]

var parent := ""
var children: Array[String] = []
var mu: float
var radius_m: float
var sphere_m := INF
var envelope := {}
var slack_m := 0.0
var _absolute: Callable
var _split: Callable
var _providers: Array[RefCounted] = []


func read(definition: Dictionary) -> String:
	if not definition.get("parent") is String:
		return "Supply a parent identifier or the empty string for the root."
	parent = definition.parent
	for field in ["mu", "radius_m"]:
		if not F.number(definition.get(field)) or definition[field] < 0:
			return "Invalid " + field + "."
	mu = definition.mu
	radius_m = definition.radius_m
	if not parent:
		return ""
	if not definition.get("local", Callable()) is Callable or not definition.get("split_local", Callable()) is Callable:
		return "Invalid ephemeris callback."
	_absolute = definition.get("local", Callable())
	_split = definition.get("split_local", Callable())
	if not _absolute.is_valid() and not _split.is_valid():
		return "Supply a parent-relative ephemeris."
	if (_absolute.is_valid() and _absolute.get_argument_count() != 1) \
			or (_split.is_valid() and _split.get_argument_count() != 2):
		return "Expected local(epoch_s) or split_local(epoch_s, offset_s)."
	# A bound Callable is a weak link. The last detached track can
	# outlive the caller's provider and the context that issued it.
	for reader in [_absolute, _split]:
		if reader.is_valid():
			var owner: Object = reader.get_object()
			if owner is RefCounted and owner not in _providers:
				_providers.append(owner)
	sphere_m = NAN
	if definition.has("sphere_m"):
		if not F.number(definition.sphere_m) or definition.sphere_m <= 0.0:
			return "Invalid encounter radius."
		sphere_m = definition.sphere_m
	for field in LIMITS + ["fourth_mps4"]:
		if definition.has(field) and (not F.number(definition[field]) or definition[field] < 0):
			return "Invalid " + field + "."
	if definition.has_all(["near_m", "far_m"]) and definition.near_m > definition.far_m:
		return "The minimum orbital radius exceeds the maximum."
	if definition.has_all(LIMITS):
		for field in LIMITS:
			envelope[field] = float(definition[field])
		if definition.has("fourth_mps4"):
			envelope.fourth_mps4 = float(definition.fourth_mps4)
		slack_m = envelope.uncertainty_m + 32.0 * EPS * envelope.far_m
		if not is_finite(slack_m):
			return "Ephemeris uncertainty exceeds numerical range."
		envelope.make_read_only()
	return ""


func motion_bounded() -> bool:
	return not envelope.is_empty() and (_split.is_valid() or _absolute.is_valid())


func bounded() -> bool:
	return is_finite(sphere_m) and motion_bounded()


func sample(epoch_s: float, offset_s: float) -> Dictionary:
	if not is_finite(epoch_s + offset_s):
		return {}
	if not parent:
		return {"position_m": F.ZERO.duplicate(), "velocity_mps": F.ZERO.duplicate()}
	var point: Variant
	if _split.is_valid():
		point = _split.call(epoch_s, offset_s)
	elif _absolute.is_valid():
		point = _absolute.call(epoch_s + offset_s)
	if not point is Dictionary or not F.valid(point.get("position_m")) or not F.valid(point.get("velocity_mps")):
		return {}
	if envelope:
		var r := F.norm(point.position_m)
		if r < envelope.near_m - slack_m or r > envelope.far_m + slack_m:
			return {}
	return {"position_m": point.position_m.duplicate(), "velocity_mps": point.velocity_mps.duplicate()}


## Capture the snapshot itself. A detached search may outlive its context.
func absolute() -> Callable:
	var entry := self
	return func(epoch_s: float) -> Dictionary: return entry.sample(epoch_s, 0.0)


func split() -> Callable:
	if not _split.is_valid():
		return Callable()
	var entry := self
	return func(epoch_s: float, offset_s: float) -> Dictionary: return entry.sample(epoch_s, offset_s)
