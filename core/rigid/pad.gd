extends RefCounted
## Body-fixed position and true bearing in radians, inertial axes at epoch_s.
## The zero meridian on the equator is +Y. North there is -X and east is -Z.
const F = preload("res://core/rigid/frame.gd")
const Orbit = preload("res://core/rigid/orbit.gd")
const NORTH := [-1.0, 0.0, 0.0]
const UP := [0.0, 1.0, 0.0]
const EAST := [0.0, 0.0, -1.0]
const RIGHT := [1.0, 0.0, 0.0]
const ROUND := 32.0 * 2.220446049250313e-16


## Launch bearing increases clockwise from north. At either pole all
## longitudes share the zero-meridian tangent used by the ground track.
## vertical_q maps craft (+X, +Y, +Z) to (right, up, -forward).
## horizontal_q maps those same axes to (right, forward, up).
static func frame(environment: Dictionary, epoch_s: float, lat_rad: float, lon_rad: float,
		azimuth_rad := PI / 2.0) -> Dictionary:
	if not is_finite(lat_rad) or absf(lat_rad) > PI / 2.0 or not is_finite(lon_rad) \
			or not is_finite(azimuth_rad) or not is_finite(epoch_s):
		return {}
	var env := Orbit.environment(environment)
	if not env or not env.surface or not is_finite(epoch_s * F.norm(env.rotation_rps)):
		return {}
	# F.spin composes on the right. Rotate the fixed meridian first in
	# world time, then apply longitude, latitude, and local heading.
	var turn := F.spin(F.IDENTITY, env.rotation_rps, epoch_s)
	var lon := 0.0 if cos(lat_rad) <= ROUND else lon_rad
	var site := F.spin(turn, NORTH, lon)
	site = F.spin(site, [0.0, 0.0, 1.0], lat_rad)
	var up := F.rotate(site, UP)
	if absf(lat_rad) == PI / 2.0:
		# Exact axial position avoids manufacturing eastward drift when
		# the spin axis and geographic pole coincide.
		up = F.rotate(turn, [-signf(lat_rad), 0.0, 0.0])
	var bearing := atan2(sin(azimuth_rad), cos(azimuth_rad))
	var q := F.spin(site, UP, PI / 2.0 - bearing)
	return {"up": up, "north": F.rotate(site, NORTH), "east": F.rotate(site, EAST),
		"forward": F.rotate(q, EAST), "right": F.rotate(q, RIGHT),
		"vertical_q": q, "horizontal_q": F.spin(q, RIGHT, -PI / 2.0)}
