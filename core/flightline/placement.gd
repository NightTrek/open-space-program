extends RefCounted
## Body-fixed radians for the next launch. Projection, terrain and craft
## mass are outside this value. All angles on disk are canonical.
const F = preload("res://core/rigid/frame.gd")
const DEFAULT := {"lat_rad": 0.0, "lon_rad": 0.0, "azimuth_rad": PI * 0.5}


static func resolve(raw: Variant) -> Dictionary:
	if not raw is Dictionary or raw.size() != DEFAULT.size():
		return {}
	for key in DEFAULT:
		if not F.number(raw.get(key)):
			return {}
	var latitude := float(raw.lat_rad)
	if absf(latitude) > PI * 0.5:
		return {}
	var longitude := float(raw.lon_rad)
	if absf(latitude) == PI * 0.5:
		longitude = 0.0
	elif longitude < -PI or longitude >= PI:
		longitude = fposmod(longitude, TAU)
		if longitude >= PI:
			longitude -= TAU
	var bearing := float(raw.azimuth_rad)
	if bearing < 0.0 or bearing >= TAU:
		bearing = fposmod(bearing, TAU)
		if bearing >= TAU:
			bearing = 0.0
	return {"lat_rad": latitude, "lon_rad": longitude, "azimuth_rad": bearing}


static func read(raw: Variant) -> Dictionary:
	var normalized := resolve(raw)
	return normalized if normalized and normalized == raw else {}
