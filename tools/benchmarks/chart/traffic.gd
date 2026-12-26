extends RefCounted
## Synthetic Vela-centred inertial articles at epoch zero. +Y is the launch
## meridian and -Z points east. No simulation steps, saved craft or random seed.
const Craft = preload("res://core/rigid/craft.gd")
const Origins = preload("res://core/astrodynamics/origins.gd")
const GROUPS := ["sparse", "clustered", "offscreen"]


static func build(group: String) -> Array:
	var ships := []
	var field := Origins.environment(Origins.HOME)
	var count := 4 if group == "sparse" else 24
	for i in count:
		var angle := deg_to_rad(0.35 * i) if group == "clustered" else TAU * i / count
		var radius := 1800000.0 + 3000.0 * i
		if group == "offscreen" and i >= 2 and i % 2 == 0:
			radius += 2200000.0
		# Start each ellipse at periapsis with e = 0.025.
		var speed := sqrt(1.025 * field.mu / radius)
		var design := {"name": "%s-%02d" % [group, i], "bay": "vertical", "parts": [
			{"id": 1, "part_id": "pod", "parent": 0, "transform": Transform3D.IDENTITY}]}
		var ship := Craft.new()
		if not ship.configure(design, {"environment": field,
				"position_m": [0.0, radius * cos(angle), -radius * sin(angle)],
				"velocity_mps": [0.0, -speed * sin(angle), -speed * cos(angle)]}):
			push_error(ship.reason)
			return []
		ships.append(ship)
	return ships


static func summary(samples: Array) -> Dictionary:
	var sorted := samples.duplicate()
	sorted.sort()
	var result := {"max": sorted.back()}
	for percent: int in [50, 95, 99]:
		# Take the ceiling exactly, including integral ranks such as 95% of 120.
		@warning_ignore("integer_division")
		var rank := (percent * sorted.size() + 99) / 100
		result["p%d" % percent] = sorted[rank - 1]
	return result
