extends RefCounted
## Validate a complete candidate before the active program changes.
const Terrain = preload("res://core/surface/terrain.gd")
const HZ := 60
const HANDOFF_M := 90.0
const PILOT_KG := 100.0
const ROVER_KG := 65.0
const BEACON_KG := 5.0
const HARDWARE_KG := PILOT_KG + ROVER_KG + BEACON_KG


static func kit_mass(rover: bool, beacon: bool) -> float:
	return PILOT_KG + (ROVER_KG if rover else 0.0) + (BEACON_KG if beacon else 0.0)


static func _number(x: Variant) -> bool:
	return (x is int or x is float) and is_finite(x)


static func _integer(x: Variant) -> bool:
	return _number(x) and x >= 0 and int(x) == x


static func _location(data: Variant) -> bool:
	return data is Dictionary and _number(data.get("x")) and _number(data.get("z")) \
			and Vector2(data.x, data.z).is_finite()


static func _beacon(data: Variant) -> bool:
	return _location(data) and _integer(data.get("tick"))


static func _samples_valid(samples: Variant) -> bool:
	if not samples is Dictionary:
		return false
	var matched := 0
	for deposit in Terrain.OUTCROPS:
		if deposit.id in samples:
			var kg: Variant = samples[deposit.id]
			if not _number(kg) or kg != deposit.kg:
				return false
			matched += 1
	return matched == samples.size()


static func valid_site(site: Variant) -> bool:
	if not site is Dictionary or not site.get("schema") is String or site.schema != Terrain.ID:
		return false
	if not _samples_valid(site.get("taken")):
		return false
	for key in ["beacons", "rovers", "surveys"]:
		if not site.get(key) is Array:
			return false
	for beacon in site.beacons:
		if not _beacon(beacon):
			return false
	for rover in site.rovers:
		if not _location(rover) or not _number(rover.get("yaw")):
			return false
	for report in site.surveys:
		if not _location(report) or not _integer(report.get("tick")):
			return false
		if not _number(report.get("height_m")) or not _number(report.get("slope_deg")):
			return false
	return true


static func valid(s: Variant, shape: Dictionary, terrain: Terrain) -> bool:
	if not s is Dictionary:
		return false
	for key in shape:
		if _number(shape[key]):
			if not _number(s.get(key)):
				return false
		elif typeof(s.get(key)) != typeof(shape[key]):
			return false
	if s.schema != shape.schema or not valid_site(s.site):
		return false
	if not _integer(s.tick) or not _integer(s.target) or s.target >= Terrain.OUTCROPS.size():
		return false
	if s.remainder_s < 0 or s.remainder_s >= 1.0 / HZ or absf(s.elapsed_s - (s.tick * (1.0 / HZ) + s.remainder_s)) > 1e-8:
		return false
	if not _location(s) or s.dry_kg < kit_mass(s.has_rover, s.has_beacon) or not is_finite(s.dry_kg + s.start_fuel_kg):
		return false
	if not Vector3(s.px, s.y, s.pz).is_finite() or not Vector2(s.rx, s.rz).is_finite():
		return false
	if not Vector3(s.vx, s.vertical_mps, s.vz).is_finite() or not Vector2(s.p_vx, s.p_vz).is_finite():
		return false
	if s.fuel_kg < 0 or s.spent_kg < 0 or absf(s.start_fuel_kg - s.fuel_kg - s.spent_kg) > 1e-8:
		return false
	if s.throttle < 0 or s.throttle > 1 or s.applied < 0 or s.applied > 1.000001:
		return false
	if (s.rover_deployed and not s.has_rover) or (not s.beacon.is_empty() and not s.has_beacon):
		return false
	if not s.beacon.is_empty() and (not _beacon(s.beacon) or s.beacon.tick > s.tick):
		return false
	if not _samples_valid(s.samples):
		return false
	var kg := 0.0
	for id in s.samples:
		if not id in s.site.taken:
			return false
		kg += s.samples[id]
	if absf(s.sample_kg - kg) > 1e-8 or s.stowed_kg < 0 or s.stowed_kg > s.sample_kg:
		return false
	if s.phase not in ["descent", "landed", "eva", "rover", "ascent", "departed"]:
		return false
	if s.route not in ["", "board", "rover", "go", "sample"]:
		return false
	# A second crew can take a core while the first walks. The walk survives
	# a save, and pickup rechecks the shared deposit on arrival.
	if s.phase not in ["eva", "rover"] and (s.route or s.stowed_kg != s.sample_kg or s.p_vx or s.p_vz):
		return false
	if s.phase == "rover" and (not s.rover_deployed or s.rx != s.px or s.rz != s.pz or s.route == "rover"):
		return false
	if s.walk_m < 0 or s.drive_m < 0 or s.impact_mps < 0:
		return false
	var height: float = s.y - terrain.height(s.x, s.z)
	if s.phase in ["landed", "eva", "rover"]:
		return absf(height) < 1e-6 and s.vx == 0 and s.vz == 0 and s.vertical_mps == 0 and s.applied == 0
	if s.phase == "departed":
		return height >= 0 and s.y >= HANDOFF_M and s.vertical_mps > 0
	return height >= -1e-6
