extends RefCounted
## Signed degree fields are local to the editor. The workshop receives a
## full-precision body-fixed latitude, east longitude and true azimuth.
const KEYS := ["lat_rad", "lon_rad", "azimuth_rad"]
const NAMES := ["Latitude", "Longitude", "Bearing"]


static func degrees(value: float) -> String:
	# Leave tiny nonzero coordinates distinguishable from the reference.
	if value != 0.0 and absf(value) < 1e-9:
		return String.num_scientific(value)
	return String.num(value, 12).trim_suffix(".0")


static func _angle(text: String) -> float:
	var raw := text.strip_edges().trim_suffix("°").strip_edges().replace("−", "-")
	return raw.to_float() if raw.is_valid_float() else NAN


static func _wrap(value: float, lower: float) -> float:
	if value >= lower and value < lower + 360.0:
		return value
	var angle := fmod(value, 360.0)
	if angle < lower:
		angle += 360.0
	if angle >= lower + 360.0:
		angle -= 360.0
	return angle


static func read(fields: Array, original: Dictionary) -> Dictionary:
	var pad := {}
	for i in KEYS.size():
		var raw: String = fields[i]
		var key: String = KEYS[i]
		if original.has(key) and raw == degrees(rad_to_deg(original[key])):
			# Editing one angle must not round the other two on reopening.
			pad[key] = original[key]
			continue
		var value := _angle(raw)
		if not is_finite(value):
			return {"issue": "Enter a finite number for %s." % NAMES[i].to_lower(), "index":i}
		if i == 0 and absf(value) > 90.0:
			return {"issue":"Latitude must be between −90° and 90°.", "index":i}
		if i > 0:
			value = _wrap(value, -180.0 if i == 1 else 0.0)
		pad[key] = deg_to_rad(value)
	if absf(pad.lat_rad) == PI / 2.0:
		pad.lon_rad = 0.0
	return {"pad":pad}


static func _coordinate(value: float, positive: String, negative: String) -> String:
	var magnitude := absf(rad_to_deg(value))
	var mark := positive if value > 0.0 else negative
	return String.num(magnitude, 4).trim_suffix(".0") + "°" + mark if magnitude >= 0.00005 else "0°"


static func bearing(angle: float) -> String:
	var value := rad_to_deg(angle)
	return String.num(0.0 if value >= 359.99995 else value, 4).trim_suffix(".0") + "°"


static func summary(pad: Dictionary) -> String:
	return "%s   ·   %s   ·   %s true" % [_coordinate(pad.lat_rad, "N", "S"),
		_coordinate(pad.lon_rad, "E", "W"), bearing(pad.azimuth_rad)]
