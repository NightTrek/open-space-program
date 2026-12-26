extends RefCounted
## An inactive historical record is {}. Active records carry no vehicle,
## target trajectory, references, or executable callbacks.
const F = preload("res://core/rigid/frame.gd")
const Authority = preload("res://core/rigid/steering_authority.gd")
const Aim = preload("res://core/attitude/aim.gd")
const SCHEMA := "vela-attitude/1"
const KEYS := ["schema", "mode", "target_id", "base_q", "roll_deg", "roll_lock", "jets",
	"start_tick", "next_tick", "signature", "changed", "valves", "anchor_kg", "past_kg", "stamp"]


static func stride(s: Dictionary) -> int:
	return maxi(1, roundi(s.hz / 20.0))


static func stamp(s: Dictionary) -> Dictionary:
	var c: Dictionary = s.controls
	return {"tick": s.tick, "phase": s.partial_tick, "hz": s.hz, "stage": s.stage,
		"mass": s.mass_kg, "spent": s.burned_kg, "p": s.position_m, "v": s.velocity_mps,
		"q": s.attitude_q, "omega": s.angular_rps, "h": s.wheel_nms,
		"controls": [c.pitch, c.roll, c.yaw, c.damping, c.throttle]}.duplicate(true)


static func target_valid(mode: String, target_id: Variant) -> bool:
	return F.whole(target_id) and (target_id > 0 if mode == "target" else target_id == 0)


static func create(s: Dictionary, mode: String, options: Dictionary) -> Dictionary:
	if mode not in Aim.MODES or not target_valid(mode, options.get("target_id", 0)):
		return {}
	for key in options:
		if key not in ["target_id", "attitude_q", "roll_deg", "roll_lock", "jets"]:
			return {}
	if options.has("attitude_q") and (mode != "hold" or not Aim.unit_q(options.attitude_q)):
		return {}
	if not options.get("jets", false) is bool or not options.get("roll_lock", true) is bool:
		return {}
	if not F.number(options.get("roll_deg", 0.0)):
		return {}
	return {"schema": SCHEMA, "mode": mode, "target_id": int(options.get("target_id", 0)),
		"base_q": F.unit(options.get("attitude_q", s.attitude_q)), "roll_deg": float(options.get("roll_deg", 0.0)),
		"roll_lock": options.get("roll_lock", true), "jets": options.get("jets", false),
		"start_tick": s.tick, "next_tick": s.tick, "signature": [], "changed": false,
		"valves": {}, "anchor_kg": s.burned_kg, "past_kg": 0.0, "stamp": stamp(s)}


static func _hardware(raw: Dictionary, craft) -> bool:
	if not raw.signature is Array or not raw.valves is Dictionary:
		return false
	var outlets := []
	for key in raw.valves:
		if not raw.jets or not key is String or not key.is_valid_int() or key.length() > 19:
			return false
		if (key.length() == 19 and key > "9223372036854775807") or str(int(key)) != key:
			return false
		if not F.number(raw.valves[key]) or raw.valves[key] <= 0.0 or raw.valves[key] > 1.0:
			return false
		outlets.append(int(key))
	return Authority.installed(craft, raw.signature, outlets)


static func valid(raw: Dictionary, craft) -> bool:
	if raw.size() != KEYS.size() or not raw.has_all(KEYS) or not raw.schema is String or raw.schema != SCHEMA:
		return false
	if not raw.mode is String or raw.mode not in Aim.MODES or not target_valid(raw.mode, raw.target_id) or not Aim.unit_q(raw.base_q):
		return false
	if not F.number(raw.roll_deg) or not raw.jets is bool or not raw.roll_lock is bool or not raw.changed is bool:
		return false
	var s: Dictionary = craft.state
	if not F.whole(raw.start_tick) or raw.start_tick < 0 or raw.start_tick > s.tick:
		return false
	if not F.whole(raw.next_tick) or raw.next_tick < s.tick or raw.next_tick - s.tick > stride(s):
		return false
	if not F.number(raw.anchor_kg) or raw.anchor_kg < 0.0 or raw.anchor_kg > s.burned_kg:
		return false
	if not F.number(raw.past_kg) or raw.past_kg < 0.0 or not is_finite(raw.past_kg + s.burned_kg):
		return false
	return raw.stamp is Dictionary and raw.stamp == stamp(s) and _hardware(raw, craft)
