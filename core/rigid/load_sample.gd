extends RefCounted
## Transient instrumentation for one assembly. Only the most recent
## physical step is retained. Nothing here enters a vehicle snapshot.
const F = preload("res://core/rigid/frame.gd")
var tick := -1
var at_s := 0.0
var dt_s := 0.0
var before_rps := F.ZERO
var after_rps := F.ZERO
var position_m := F.ZERO
var velocity_mps := F.ZERO
var trace := {}
var separation := {}


static func installation(rows: Dictionary) -> Dictionary:
	var parts := {}
	for id in rows:
		var a: Dictionary = rows[id]
		var r: Dictionary = a.r
		var d: Dictionary = a.d
		parts[id] = {"unit": a.unit.duplicate(),
			"r": {"id": id, "parent": r.parent, "part_id": r.part_id, "enabled": r.enabled,
				"fuel_kg": r.fuel_kg, "wheel_nms": r.wheel_nms.duplicate(),
				"p_m": r.p_m.duplicate(), "q": r.q.duplicate(),
				"port": r.get("port", ""), "mate": r.get("mate", "")},
			"d": {"name": d.name, "dry_kg": d.dry_kg, "mounts": d.get("mounts", []).duplicate(true),
				"propellant": d.propellant, "engine": {"kind": d.engine.get("kind", "")}}}
	return parts


func read(s: Dictionary) -> Dictionary:
	return {"live": current(s), "tick": tick, "at_s": at_s, "dt_s": dt_s,
		"before_rps": before_rps.duplicate(), "after_rps": after_rps.duplicate(),
		"trace": trace.duplicate(true), "separation": separation.duplicate(true)}


func motors(samples: Dictionary, engines: Array) -> void:
	for a in engines:
		var t: Dictionary = samples[a.r.id]
		t.engine_n = t.force
		t.engine_nm = t.moment


func aero(samples: Dictionary) -> void:
	for t in samples.values():
		t.air_n = t.force - t.get("engine_n", Vector3.ZERO)


func _stamp(s: Dictionary, completed: int, epoch: float, dt: float, start: Array) -> void:
	tick = completed
	at_s = epoch
	dt_s = dt
	before_rps = start
	after_rps = s.angular_rps
	position_m = s.position_m
	velocity_mps = s.velocity_mps


func current(s: Dictionary) -> bool:
	return tick == s.tick and position_m == s.position_m and velocity_mps == s.velocity_mps \
		and after_rps == s.angular_rps and not s.secured


func finish(s: Dictionary, rows: Dictionary, samples: Dictionary, start: Array, dt: float, epoch: float) -> void:
	_stamp(s, s.tick + 1, epoch, dt, start)
	for id in rows:
		var a: Dictionary = rows[id]
		var t: Dictionary = samples[id]
		# Preserve the observations before the optional thermal recorder
		# reuses its mass and moment scratch fields.
		t.kg = 0.5 * (t.mass + a.d.dry_kg + a.r.fuel_kg)
		t.rotor = a.r.wheel_nms
		t.contact_nm = t.moment - t.get("engine_nm", Vector3.ZERO)
	trace = samples


func coast(s: Dictionary) -> void:
	_stamp(s, s.tick, s.tick / float(s.hz), 0.0, s.angular_rps)
	trace = {}


## Capture the actual impulse on this side of a released connector.
## Instantaneous impulses have no assumed pulse width.
static func released(s: Dictionary, child: int, parent: int, point: Array, impulse: Array, detached: bool):
	var sample := new()
	var fuel := {}
	for r in s.parts:
		fuel[r.id] = r.fuel_kg
	sample.separation = {"sample_s": s.elapsed_s, "pose_s": s.tick / float(s.hz),
		"child_id": child, "parent_id": parent,
		"detached": detached, "point_m": point.duplicate(), "impulse_ns": impulse.duplicate(), "fuel": fuel}
	return sample
