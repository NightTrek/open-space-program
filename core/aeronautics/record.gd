extends RefCounted
## Only the command held between feedback samples and the slower trim
## prediction survive a checkpoint. The range continues to own the body.
const F = preload("res://core/rigid/frame.gd")
const Course = preload("res://core/aeronautics/course.gd")
const SCHEMA := "vela-aeronautics/1"
const KEYS := ["schema", "stamp", "mode", "options", "phase", "start_tick", "next_tick",
	"fuel_start", "trim", "trim_tick"]
const CACHE := ["max_n", "drag_n", "requested_throttle", "alpha"]


static func stride(s: Dictionary) -> int:
	return maxi(1, roundi(s.hz / 20.0))


static func trim_stride(s: Dictionary) -> int:
	return maxi(1, roundi(s.hz * 0.35))


static func _current(s: Dictionary) -> Dictionary:
	var hardware := []
	for r in s.parts:
		hardware.append([r.id, r.part_id, r.enabled, r.lit, r.spool, r.fuel_kg])
	return {"tick": s.tick, "phase": s.partial_tick, "hz": s.hz, "stage": s.stage,
		"mass": s.mass_kg, "spent": s.burned_kg, "p": s.position_m, "v": s.velocity_mps,
		"q": s.attitude_q, "omega": s.angular_rps, "h": s.wheel_nms, "inertia": s.inertia_kg_m2,
		"controls": s.controls, "hardware": hardware, "environment": s.environment}


static func stamp(s: Dictionary) -> Dictionary:
	return _current(s).duplicate(true)


static func matches(saved: Dictionary, s: Dictionary) -> bool:
	return saved == _current(s)


static func create(s: Dictionary, request: String, options: Dictionary, status: String) -> Dictionary:
	return {"schema": SCHEMA, "stamp": stamp(s), "mode": request, "options": options,
		"phase": status, "next_tick": s.tick, "start_tick": s.tick, "fuel_start": s.burned_kg,
		"trim": {}, "trim_tick": s.tick}


static func _phase(raw: Dictionary) -> bool:
	if not raw.phase is String or raw.phase not in Course.ROUTE or raw.phase == "Parked":
		return false
	match raw.mode:
		"circuit": return true
		"cruise": return raw.phase in ["Launch roll", "Rotate", "Climb", "Cruise"]
		"approach": return raw.phase in ["Final", "Flare", "Rollout"]
	return false


static func valid(raw: Dictionary, s: Dictionary) -> bool:
	if raw.size() != KEYS.size() or not raw.has_all(KEYS) or not raw.schema is String or raw.schema != SCHEMA:
		return false
	if not raw.mode is String or not _phase(raw) or not raw.options is Dictionary:
		return false
	if raw.options != Course.settings(raw.options) or raw.options.is_empty():
		return false
	if not raw.stamp is Dictionary or not matches(raw.stamp, s):
		return false
	for field in ["start_tick", "next_tick", "trim_tick"]:
		if not F.whole(raw[field]) or raw[field] < 0:
			return false
	if raw.start_tick > s.tick or raw.next_tick < s.tick or raw.next_tick - s.tick > stride(s):
		return false
	if (int(raw.next_tick) - int(raw.start_tick)) % stride(s) and raw.next_tick != 0x7fffffffffffffff:
		return false
	if raw.trim_tick < raw.start_tick or raw.trim_tick - s.tick > trim_stride(s):
		return false
	if not F.number(raw.fuel_start) or raw.fuel_start < 0.0 or raw.fuel_start > s.burned_kg:
		return false
	if not raw.trim is Dictionary:
		return false
	if not raw.trim:
		return true
	if raw.trim.size() != CACHE.size():
		return false
	for field in CACHE:
		if not F.number(raw.trim.get(field)):
			return false
	return absf(raw.trim.alpha) <= PI * 0.5
