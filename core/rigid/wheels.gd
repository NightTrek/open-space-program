extends RefCounted
## A rotor stores angular momentum, not unlimited vacuum control authority.
const F = preload("res://core/rigid/frame.gd")


static func drive(rows: Dictionary, axes: Vector3, dt: float) -> Dictionary:
	var before := F.ZERO
	var after := F.ZERO
	var torque := F.ZERO
	var saturated := false
	var axis := F.array(axes.limit_length())
	for a in rows.values():
		if not a.d.specs.has("momentum_nms") or not a.r.enabled:
			continue
		var capacity: float = a.d.specs.momentum_nms
		var h: Array = a.r.wheel_nms
		before = F.add(before, h)
		var requested := F.scale(axis, a.d.specs.torque_nm)
		var next := F.add(h, requested, -dt)
		if F.norm(next) >= capacity and capacity > 0.0:
			saturated = true
			next = F.scale(next, capacity / F.norm(next))
			if dt == 0.0 and F.dot(h, requested) < 0.0:
				requested = F.add(requested, h, -F.dot(h, requested) / (capacity * capacity))
		after = F.add(after, next)
		torque = F.add(torque, requested)
		if dt > 0.0:
			a.r.wheel_nms = next
	return {"before": before, "after": after, "torque": torque, "saturated": saturated}
