extends RefCounted
## Orthographic coordinates of a strip fixed to the rotating surface.
## The default matches the site's geometry in client/sky/strip.gd.
const F = preload("res://core/rigid/frame.gd")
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
	for field in ["up", "forward"]:
		if not F.valid(site[field]) or absf(F.norm(site[field]) - 1.0) > 1e-8:
			return {}
	if absf(F.dot(site.up, site.forward)) > 1e-8:
		return {}
	return site.duplicate(true)


static func read(s: Dictionary, site: Dictionary, solved_s := -1.0) -> Dictionary:
	var radius := F.norm(s.position_m)
	var up := F.scale(s.position_m, 1.0 / radius)
	var rate: Array = s.environment.rotation_rps
	var frame := F.spin(F.IDENTITY, rate, solved_s if solved_s >= 0.0 else s.tick / float(s.hz))
	var ahead := F.rotate(frame, site.forward)
	var right := F.cross(ahead, F.rotate(frame, site.up))
	var local := F.rotate(F.conjugate(frame), s.position_m)
	var ground := F.add(s.velocity_mps, F.cross(rate, s.position_m), -1.0)
	var horizontal := F.add(ground, up, -F.dot(up, ground))
	var side := F.dot(horizontal, right)
	var along := F.dot(horizontal, ahead)
	var north_pole := F.rotate(frame, [-1.0, 0.0, 0.0])
	var east := F.cross(north_pole, up)
	var course: Variant = null
	var heading: Variant = null
	var nose := F.rotate(s.attitude_q, [0.0, 1.0, 0.0])
	if F.norm(east) > 0.0:
		var north := F.cross(up, east)
		if F.norm(horizontal) > 0.0:
			course = fposmod(rad_to_deg(atan2(F.dot(horizontal, east), F.dot(horizontal, north))), 360.0)
		if F.norm(F.cross(nose, up)) > 1e-12:
			heading = fposmod(rad_to_deg(atan2(F.dot(nose, east), F.dot(nose, north))), 360.0)
	var x := F.dot(s.position_m, right)
	var d: float = F.dot(s.position_m, ahead) - site.threshold_m
	return {"along_m": d, "cross_m": x, "along_mps": along, "cross_mps": side,
		"ground_mps": F.norm(horizontal), "climb_mps": F.dot(up, ground), "track": atan2(side, along),
		"heading_deg": heading, "course_deg": course, "nose": atan2(F.dot(nose, right), F.dot(nose, ahead)),
		"over": F.dot(local, site.up) > 0.0 and absf(x) <= site.width_m * 0.5 and d >= 0.0 and d <= site.length_m,
		"remaining_m": site.length_m - d, "to_aim_m": site.aim_m - d, "up": up}
