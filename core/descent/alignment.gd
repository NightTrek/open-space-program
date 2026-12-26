extends RefCounted
## Rotation vector in body coordinates to point the nominal thrust axis at
## local vertical. The manual yaw control is positive around body minus Z.
const F = preload("res://core/rigid/frame.gd")


static func measure(position_m: Array, attitude_q: Array, direction: Array) -> Dictionary:
	var up := F.rotate(F.conjugate(attitude_q), F.scale(position_m, 1.0/F.norm(position_m)))
	var turn := F.cross(direction, up)
	var sine := F.norm(turn)
	var angle := atan2(sine, F.dot(direction, up))
	if sine == 0.0 and angle > 0.0:
		return {"tilt_rad": angle, "pitch_rad": null, "yaw_rad": null, "roll_rad": null}
	var axis := F.scale(turn, angle/sine) if sine > 0.0 else F.ZERO
	return {"tilt_rad": angle, "pitch_rad": axis[0], "yaw_rad": -axis[2], "roll_rad": axis[1]}
