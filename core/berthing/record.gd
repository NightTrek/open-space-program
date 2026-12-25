extends RefCounted
## Validate the pair and its external bodies as a single transaction.
const Craft = preload("res://core/rigid/craft.gd")
const Drive = preload("res://core/berthing/drive.gd")
const Joint = preload("res://core/berthing/joint.gd")
const Ports = preload("res://core/berthing/ports.gd")
const Frames = preload("res://core/berthing/frames.gd")
const F = Craft.F
const SCHEMA := "vela-berthing/1"
const MODES := ["manual", "guide", "hold", "brake", "retreat", "locked"]
const OUTCOMES := ["Missed", "Rebounded", "Released"]


static func settings(template: Dictionary, options: Variant, hz: int) -> Dictionary:
	if not options is Dictionary:
		return {}
	var result := template.duplicate()
	for k in options:
		if not template.has(k) or not F.number(options[k]) or options[k] < 0:
			return {}
		result[k] = float(options[k])
	for key in ["position_s", "velocity_s", "turn_s", "controller_hz", "braking_fraction"]:
		if result[key] <= 0.0 or not is_finite(1.0 / result[key]):
			return {}
	if result.restitution > 1.0 or hz / result.controller_hz >= 9223372036854775808.0:
		return {}
	return result


static func stamp(body: Craft, fitting: Dictionary, include_epoch := true) -> Dictionary:
	var s := body.state
	var out := {"fitting": fitting, "hardware": []}
	if include_epoch and body.reference is Frames.Reference:
		out.launch_epoch_s = body.reference.launch_epoch_s
	for field in ["tick", "partial_tick", "hz", "environment", "name", "mass_kg", "com_m", "burned_kg",
		"position_m", "velocity_mps", "attitude_q", "angular_rps", "controls", "wheel_nms", "impulse_ns"]:
		out[field] = s[field]
	for r in s.parts:
		out.hardware.append([r.id, r.parent, r.part_id, r.enabled, r.lit, r.spool, r.fuel_kg, r.wheel_nms])
	return out.duplicate(true)


static func _body(raw: Dictionary, key: String, external: Variant) -> Craft:
	if external != null:
		if not external is Craft or external.state.is_empty():
			return null
		return external if not raw.has(key) or raw[key] == external.snapshot() else null
	var body := Craft.new()
	return body if body.restore(raw.get(key)) else null


static func _commands(p: Dictionary, body: Craft, neutral: Dictionary) -> bool:
	if not p.get("controls") is Dictionary or p.controls.size() != neutral.size():
		return false
	for key in neutral:
		if not F.number(p.controls.get(key)) or absf(p.controls[key]) > 1.0:
			return false
	if p.mode != "manual" and p.controls != neutral:
		return false
	var d = p.get("demand")
	if not d is Dictionary or d.size() != 2 or not d.get("valves") is Dictionary or not F.valid(d.get("turn")):
		return false
	for x in d.turn:
		if absf(x) > 1.0:
			return false
	var bank := Drive.capability(body)
	for id in d.valves:
		if not id is String or not F.number(d.valves[id]) or d.valves[id] <= 0.0 or d.valves[id] > 1.0:
			return false
		if not bank.jets.any(func(j): return j.id == id):
			return false
	return p.mode != "locked" or (d.turn == F.ZERO and d.valves.is_empty())


static func _events(events: Variant, elapsed: float, locked: bool) -> bool:
	if not events is Array:
		return false
	var last := 0.0
	var linked := false
	for e in events:
		if not e is Dictionary or e.size() != 2 or not F.number(e.get("time_s")) or not e.get("kind") is String:
			return false
		if e.time_s < last or e.time_s > elapsed or linked != (e.kind == "Released"):
			return false
		if e.kind not in OUTCOMES and e.kind.to_lower() not in MODES:
			return false
		last = e.time_s
		linked = e.kind == "Locked"
	return linked == locked


static func _history(p: Dictionary, a: Craft, b: Craft, fixed: bool, tune: Dictionary) -> bool:
	if not p.get("status") is String or not p.get("joint") is Dictionary or not F.number(p.get("hold_m")):
		return false
	if p.status != p.mode.capitalize() and (p.mode != "manual" or p.status not in OUTCOMES):
		return false
	for key in ["initial_kg", "impact_mps", "impulse_ns", "dissipated_j"]:
		if not F.number(p.get(key)) or p[key] < 0.0:
			return false
	if p.initial_kg > a.state.burned_kg or p.get("detour") not in [-1.0, 0.0, 1.0]:
		return false
	if not F.whole(p.get("next_tick")) or p.next_tick < 0:
		return false
	if not _events(p.get("events"), a.state.elapsed_s, p.mode == "locked"):
		return false
	if p.mode == "locked":
		return a.state.environment == b.state.environment and Joint.valid(p.joint, a, b, fixed) \
			and p.joint.epoch == p.next_tick and p.dissipated_j >= p.joint.lost_j
	var interval: int = p.next_tick - a.state.tick
	return p.joint.is_empty() and interval >= 0 and interval <= maxi(1, roundi(a.state.hz / tune.controller_hz))


static func read(raw: Variant, craft: Craft, other: Variant, template: Dictionary, neutral: Dictionary) -> Dictionary:
	if not raw is Dictionary or raw.get("schema") != SCHEMA or not raw.get("prescribed") is bool:
		return {}
	if raw.has("primary") != raw.has("target") or raw.size() != (9 if raw.has("primary") else 7):
		return {}
	var a := _body(raw, "primary", craft)
	var b := _body(raw, "target", other)
	if not a or not b or a == b:
		return {}
	if not F.number(raw.get("clock_offset_s")):
		return {}
	var offset: float = b.state.elapsed_s - a.state.elapsed_s
	if absf(offset - raw.clock_offset_s) >= 1.0 / minf(a.state.hz, b.state.hz):
		return {}
	for field in ["a", "b"]:
		var entry = raw.get(field)
		if not entry is Dictionary or not entry.get("fitting") is Dictionary or not F.whole(entry.fitting.get("id")):
			return {}
		var body := a if field == "a" else b
		# Standalone saves reconstruct a private field. A compact range
		# record must agree with the flight's already validated reference.
		var anchored: bool = entry.has("launch_epoch_s")
		if anchored:
			if not F.number(entry.launch_epoch_s) or entry.launch_epoch_s < 0:
				return {}
			if not (craft if field == "a" else other):
				body.reference = Frames.Reference.new(entry.launch_epoch_s)
		var port := Ports.choose(body, entry.fitting.id)
		if not port or stamp(body, port, anchored) != entry:
			return {}
	if raw.a.has("launch_epoch_s") != raw.b.has("launch_epoch_s"):
		return {}
	if raw.a.has("launch_epoch_s"):
		var expected: float = raw.a.launch_epoch_s - raw.b.launch_epoch_s
		if absf(expected - raw.clock_offset_s) >= 1.0 / minf(a.state.hz, b.state.hz):
			return {}
	var tune := settings(template, raw.get("tune"), a.state.hz)
	var program = raw.get("program")
	if tune != raw.get("tune") or not tune or not program is Dictionary or program.size() != 13:
		return {}
	if program.get("mode") not in MODES or not _commands(program, a, neutral):
		return {}
	if not _history(program, a, b, raw.prescribed, tune):
		return {}
	return {"a": a, "b": b}
