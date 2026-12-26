extends RefCounted
## Orthographic coordinates of a strip fixed to the rotating surface.
## The default matches the site's geometry in client/sky/strip.gd.
const F = preload("res://core/rigid/frame.gd")
const Pad = preload("res://core/rigid/pad.gd")
const DEFAULT := {"up": [0.0, 1.0, 0.0], "forward": [0.0, 0.0, -1.0],
	"threshold_m": -76.0, "length_m": 2100.0, "width_m": 68.0, "aim_m": 270.0}


static func resolve(overrides: Variant) -> Dictionary:
	if not overrides is Dictionary:
		return {}
	var site := DEFAULT.duplicate(true)
	site.merge(overrides, true)
	if site.size() != DEFAULT.size():
		return {}
	for field in ["threshold_m", "length_m", "width_m", "aim_m"]:
		if not F.number(site[field]):
			return {}
	if site.length_m <= 0.0 or site.width_m <= 0.0:
		return {}
	return site.duplicate(true) if _valid_axes(site) else {}


static func _valid_axes(site: Dictionary) -> bool:
	for field in ["up", "forward"]:
		if not F.valid(site.get(field)) or absf(F.norm(site[field]) - 1.0) > 1e-8:
			return false
	return absf(F.dot(site.up, site.forward)) <= 1e-8


## The reference axes live in the body's fixed frame. Launch time
## belongs to the inertial observation, never to the saved strip.
static func from_pad(environment: Dictionary, pad: Dictionary) -> Dictionary:
	for key in ["lat_rad", "lon_rad", "azimuth_rad"]:
		if not F.number(pad.get(key)):
			return {}
	var base := Pad.frame(environment, 0.0, pad.lat_rad, pad.lon_rad, pad.azimuth_rad)
	if not base:
		return {}
	return resolve({"up": base.up, "forward": base.forward})


static func _axes(site: Dictionary, turn: Array) -> Dictionary:
	var up := F.rotate(turn, site.up)
	var ahead := F.rotate(turn, site.forward)
	return {"up": up, "forward": ahead, "right": F.cross(ahead, up)}


## Use the world epoch of the pose being drawn or measured. A visual
## interpolant can have a different epoch from the last solved sample.
static func axes(environment: Dictionary, site: Dictionary, epoch_s: float) -> Dictionary:
	var rate: Variant = environment.get("rotation_rps", F.ZERO)
	if not F.valid(rate) or not is_finite(epoch_s * F.norm(rate)) or not _valid_axes(site):
		return {}
	return _axes(site, F.spin(F.IDENTITY, rate, epoch_s))


static func _east(turn: Array, up: Array) -> Array:
	var east := F.cross(F.rotate(turn, Pad.NORTH), up)
	# At the geographic pole use the zero-meridian tangent of Pad.frame.
	return F.rotate(turn, Pad.EAST) if F.norm(east) <= Pad.ROUND else east


static func _degrees(direction: Array, east: Array, north: Array) -> float:
	var angle := atan2(F.dot(direction, east), F.dot(direction, north))
	# A round trip through the pad quaternion can put due north just
	# west of zero, where adding 360 rounds to exactly 360.
	return 0.0 if absf(angle) <= Pad.ROUND else fposmod(rad_to_deg(angle), 360.0)


static func bearing_deg(site: Dictionary) -> float:
	var east := _east(F.IDENTITY, site.up)
	return _degrees(site.forward, east, F.cross(site.up, east))


static func read(s: Dictionary, site: Dictionary, solved_s: Variant = null) -> Dictionary:
	var radius := F.norm(s.position_m)
	var up := F.scale(s.position_m, 1.0 / radius)
	var rate: Array = s.environment.rotation_rps
	var frame := F.spin(F.IDENTITY, rate, s.tick / float(s.hz) if solved_s == null else solved_s)
	var strip := _axes(site, frame)
	var ahead: Array = strip.forward
	var right: Array = strip.right
	var local := F.rotate(F.conjugate(frame), s.position_m)
	var ground := F.add(s.velocity_mps, F.cross(rate, s.position_m), -1.0)
	var horizontal := F.add(ground, up, -F.dot(up, ground))
	var side := F.dot(horizontal, right)
	var along := F.dot(horizontal, ahead)
	var east := _east(frame, up)
	var course: Variant = null
	var heading: Variant = null
	var nose := F.rotate(s.attitude_q, [0.0, 1.0, 0.0])
	var north := F.cross(up, east)
	if F.norm(horizontal) > 0.0:
		course = _degrees(horizontal, east, north)
	if F.norm(F.cross(nose, up)) > 1e-12:
		heading = _degrees(nose, east, north)
	var x := F.dot(s.position_m, right)
	var d: float = F.dot(s.position_m, ahead) - site.threshold_m
	return {"runway_axes": strip, "along_m": d, "cross_m": x, "along_mps": along, "cross_mps": side,
		"ground_mps": F.norm(horizontal), "climb_mps": F.dot(up, ground), "track": atan2(side, along),
		"heading_deg": heading, "course_deg": course, "nose": atan2(F.dot(nose, right), F.dot(nose, ahead)),
		"over": F.dot(local, site.up) > 0.0 and absf(x) <= site.width_m * 0.5 and d >= 0.0 and d <= site.length_m,
		"remaining_m": site.length_m - d, "to_aim_m": site.aim_m - d, "up": up}
