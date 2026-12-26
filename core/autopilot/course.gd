extends RefCounted
## A heading describes the intended orbital tangent at departure.
## Freeze the launch plane in inertial axes once. Continuing to follow
## local compass east would not hold an inclined orbital plane.
const Ground = preload("res://core/descent/ground.gd")
const Pad = preload("res://core/rigid/pad.gd")
const Craft = preload("res://core/rigid/craft.gd")
const F = Ground.F
const DOUBLE_EPS := 2.220446049250313e-16


static func inclination(normal: Array) -> float:
	return rad_to_deg(atan2(sqrt(normal[1]*normal[1]+normal[2]*normal[2]), -normal[0]))


## An inverse tangent just west of north can round to a full turn.
## Use the same roundoff convention as the launch frame.
static func compass_rad(angle: float) -> float:
	return 0.0 if absf(angle) <= Pad.ROUND else fposmod(angle, TAU)


## A resting vehicle still advances through ordinary contact integration.
## Permit a unit of positional roundoff per step for the preset alone,
## while the directions are indistinguishable by their dot product.
static func _stand_roundoff(s: Dictionary, up: Array, pad_up: Array, error: float) -> bool:
	if s.get("phase") not in ["pad", "runway", "secured"] or s.get("burned_kg") != 0.0:
		return false
	# Anchoring rotates a fixed pose. Waiting adds no contact steps.
	var steps: int = s.get("anchor", {}).get("tick", s.get("tick", 0))
	return error <= Pad.ROUND + steps * DOUBLE_EPS and absf(1.0 - F.dot(up, pad_up)) <= Pad.ROUND


## Use the authored tangent only at this pad. Reconstructing longitude
## from a tiny equatorial component loses precision close to the poles.
## The selected world and the original pad are paired by the range.
static func track(s: Dictionary, epoch_s: float, pad := {}) -> Dictionary:
	if not s.get("environment") is Dictionary:
		return {}
	var surface := Ground.sample(s, s.environment, epoch_s)
	if not surface or not pad:
		return surface
	for field in ["lat_rad", "lon_rad", "azimuth_rad"]:
		if not F.number(pad.get(field)):
			return {}
	var axes := Pad.frame(s.environment, 0.0, pad.lat_rad, pad.lon_rad, pad.azimuth_rad)
	if not axes:
		return {}
	surface.preset_deg = rad_to_deg(fposmod(pad.azimuth_rad, TAU))
	var error := F.norm(F.add(surface.up, axes.up, -1.0))
	if error > Pad.ROUND:
		if not _stand_roundoff(s, surface.up, axes.up, error):
			surface.preset_deg = 90.0
		return surface
	surface.lat_rad = pad.lat_rad
	surface.lon_rad = atan2(-axes.east[1], -axes.east[2])
	var velocity := F.add(F.scale(surface.north, surface.north_mps), surface.east, surface.east_mps)
	surface.north = axes.north
	surface.east = axes.east
	surface.north_mps = F.dot(velocity, axes.north)
	surface.east_mps = F.dot(velocity, axes.east)
	if surface.heading_rad == null:
		surface.forward = axes.north
		surface.right = F.cross(surface.forward, surface.up)
	else:
		surface.heading_rad = compass_rad(atan2(surface.east_mps, surface.north_mps))
	return surface


static func default_heading_deg(craft: Craft, pad := {}) -> float:
	if not craft or not craft.state:
		return NAN
	var surface := track(craft.state, craft.solved_epoch_s(), pad)
	return surface.get("preset_deg", 90.0) if surface else NAN


static func resolve(s: Dictionary, heading_deg: Variant, launch_epoch_s := 0.0, pad := {}) -> Dictionary:
	if not F.whole(s.get("tick")) or not F.whole(s.get("hz")) or s.hz <= 0:
		return {}
	var epoch: float = launch_epoch_s + s.tick / float(s.hz)
	return from_track(s, track(s, epoch, pad), epoch, heading_deg)


## The departure display also needs the local track. Share the same
## solved sample so the preview cannot use a second epoch or basis.
static func from_track(s: Dictionary, surface: Dictionary, epoch: float, heading_deg: Variant) -> Dictionary:
	if heading_deg == null:
		heading_deg = surface.get("preset_deg")
	if not surface or not F.number(heading_deg):
		return {}
	var bearing := fposmod(heading_deg, 360.0)
	if bearing == 360.0:
		bearing = 0.0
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
