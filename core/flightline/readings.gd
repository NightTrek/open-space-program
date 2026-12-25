extends RefCounted
## The local vertical is radial. Body axes point right (+X), forward (+Y)
## and up (+Z). At the island runway +Y initially points due east along -Z.
const Frame = preload("res://core/rigid/frame.gd")


static func attitude(craft) -> Dictionary:
	var s: Dictionary = craft.state
	var up := Frame.vector(s.position_m).normalized()
	var axes := Frame.basis(s.attitude_q)
	var vertical := axes.transposed() * up
	var pitch := asin(clampf(vertical.y, -1.0, 1.0))
	var level := Vector2(vertical.x, vertical.z)
	var bank := 0.0 if level.is_zero_approx() else atan2(vertical.x, vertical.z)
	var east := Vector3.LEFT.cross(up).normalized()
	var heading: Variant = null
	if not east.is_zero_approx() and not level.is_zero_approx():
		heading = fposmod(rad_to_deg(atan2(axes.y.dot(east), axes.y.dot(up.cross(east)))), 360.0)
	var relative := Frame.add(s.velocity_mps, Frame.cross(s.environment.rotation_rps, s.position_m), -1.0)
	var local := Frame.rotate(Frame.conjugate(s.attitude_q), relative)
	return {"pitch_deg": rad_to_deg(pitch), "bank_deg": rad_to_deg(bank), "heading_deg": heading,
		"path": Frame.vector(local).normalized(), "speed_mps": Frame.norm(relative)}


static func inspect(craft, index: int) -> Dictionary:
	var state: Dictionary = craft.state
	if index < 0 or index >= state.parts.size():
		return {}
	var part: Dictionary = state.parts[index]
	return {"id": part.id, "part_id": part.part_id, "enabled": part.enabled, "stage": part.stage,
		"fuel_kg": part.fuel_kg, "lit": part.lit, "spool": part.spool, "canopy": part.canopy,
		"measurements": craft.inspect(part.id, false)}
