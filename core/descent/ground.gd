extends RefCounted
## Rotation and bearings in the flight solver's body-fixed frame. North is
## -X. The zero meridian on the equator is +Y and east there is -Z.
const F = preload("res://core/rigid/frame.gd")
const ROUND := 32.0 * 2.220446049250313e-16


static func site(lat_rad: float, lon_rad: float) -> Dictionary:
	if not is_finite(lat_rad) or absf(lat_rad) > PI * 0.5 or not is_finite(lon_rad):
		return {}
	var c := cos(lat_rad)
	return {"lat_rad": lat_rad, "lon_rad": atan2(sin(lon_rad), cos(lon_rad)),
		"up": [-sin(lat_rad), c * cos(lon_rad), -c * sin(lon_rad)]}


## Supply the world epoch of the position and velocity sample. A trial
## without a flight reference starts at epoch zero.
static func sample(point: Dictionary, environment: Dictionary, epoch_s: float) -> Dictionary:
	if not F.valid(point.get("position_m")) or not F.valid(point.get("velocity_mps")):
		return {}
	if not is_finite(epoch_s) or not F.valid(environment.get("rotation_rps")) \
			or not F.number(environment.get("radius_m")) or environment.radius_m <= 0.0:
		return {}
	var p: Array = point.position_m
	var r := F.norm(p)
	if r <= 0.0 or not is_finite(r):
		return {}
	var spin: Array = environment.rotation_rps
	var relative := F.add(point.velocity_mps, F.cross(spin, p), -1.0)
	var rot := F.spin(F.IDENTITY, spin, -epoch_s)
	var up := F.rotate(rot, F.scale(p, 1.0/r))
	var velocity := F.rotate(rot, relative)
	if not F.valid(up) or not F.valid(velocity) or not is_finite(F.norm(velocity)):
		return {}
	var equator: float = sqrt(up[1]*up[1] + up[2]*up[2])
	# At a pole all longitudes describe one point. Use the zero meridian
	# tangent for display, while the actual velocity defines a moving track.
	var lon := atan2(-up[2], up[1]) if equator > ROUND else 0.0
	var east := [0.0, -sin(lon), -cos(lon)]
	var north := F.cross(up, east)
	var n := F.dot(velocity, north)
	var e := F.dot(velocity, east)
	var horizontal := sqrt(n*n + e*e)
	var speed := F.norm(velocity)
	var heading = null
	var forward := north
	if horizontal > speed * ROUND:
		forward = F.add(F.scale(north, n / horizontal), east, e / horizontal)
		heading = fposmod(atan2(e, n), TAU)
	return {"radius_m": environment.radius_m, "altitude_m": r - environment.radius_m,
		"lon_rad": lon, "lat_rad": atan2(-up[0], equator), "up": up, "north": north, "east": east,
		"forward": forward, "right": F.cross(forward, up), "heading_rad": heading,
		"vertical_mps": F.dot(up, velocity), "horizontal_mps": horizontal, "speed_mps": speed,
		"north_mps": n, "east_mps": e}


## Project the shortest great-circle displacement into the instantaneous
## track axes. Positive along is ahead and positive cross is to the right.
## Both components refer to one tangent plane. Their norm is arc distance.
static func offset(here: Dictionary, there: Dictionary) -> Dictionary:
	if not there or not here:
		return {}
	var start: Array = here.up
	var end: Array = there.up
	var sine := F.norm(F.cross(start, end))
	var cosine := F.dot(start, end)
	var length: float = here.radius_m * atan2(sine, cosine)
	if sine <= ROUND:
		var at_site := cosine >= 0.0
		return {"distance_m": 0.0 if at_site else length, "bearing_rad": null,
			"along_m": 0.0 if at_site else null, "cross_m": 0.0 if at_site else null}
	var tangent := F.scale(F.cross(F.cross(start, end), start), 1.0 / sine)
	var bearing := atan2(F.dot(here.east, tangent), F.dot(here.north, tangent))
	return {"distance_m": length, "bearing_rad": fposmod(bearing, TAU),
		"along_m": length * F.dot(here.forward, tangent), "cross_m": length * F.dot(here.right, tangent)}
