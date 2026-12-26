extends RefCounted
## A heading describes the intended orbital tangent at departure.
## Freeze the launch plane in inertial axes once. Continuing to follow
## local compass east would not hold an inclined orbital plane.
const Ground = preload("res://core/descent/ground.gd")
const F = Ground.F


static func inclination(normal: Array) -> float:
	return rad_to_deg(atan2(sqrt(normal[1]*normal[1]+normal[2]*normal[2]), -normal[0]))


static func resolve(s: Dictionary, heading_deg: Variant, launch_epoch_s := 0.0) -> Dictionary:
	if not F.number(heading_deg) or not F.whole(s.get("tick")) or not F.whole(s.get("hz")) \
			or s.hz <= 0 or not s.get("environment") is Dictionary:
		return {}
	var epoch: float = launch_epoch_s + s.tick / float(s.hz)
	var surface := Ground.sample(s, s.environment, epoch)
	if not surface:
		return {}
	var bearing := fposmod(heading_deg, 360.0)
	var azimuth := deg_to_rad(bearing)
	# Exact cardinal components keep the standard equatorial launch planar.
	var n := 0.0 if bearing in [90.0, 270.0] else cos(azimuth)
	var e := 0.0 if bearing in [0.0, 180.0] else sin(azimuth)
	var forward := F.add(F.scale(surface.north, n), surface.east, e)
	var spin: Array = s.environment.rotation_rps
	var turn := F.spin(F.IDENTITY, spin, epoch)
	forward = F.rotate(turn, forward)
	var normal := F.cross(s.position_m, forward)
	var length := F.norm(normal)
	if length == 0.0 or not is_finite(length):
		return {}
	normal = F.scale(normal, 1.0 / length)
	var motion := F.cross(spin, s.position_m)
	return {"heading_deg": bearing, "forward": forward, "normal": normal,
		"inclination_deg": inclination(normal),
		"inherited_mps": F.dot(motion, forward), "across_mps": F.dot(motion, normal)}
