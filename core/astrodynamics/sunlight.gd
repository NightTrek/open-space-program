extends RefCounted
## Angular sizes from an observer in a translating inertial frame. The
## relative origin cancels in double precision before any angle is taken.
const System = preload("res://core/astrodynamics/system.gd")
const F = System.F
const STAR := "star"


## Visible area of a uniform circular emitter on an angular sky chart.
## Use the two sector angles and subtract two triangles at their chord.
## There is no chord for a concentric, total, annular or disjoint transit.
static func visible_fraction(source: float, disk: float, separation: float) -> float:
	if separation >= source + disk or disk <= 0.0:
		return 1.0
	if separation + source <= disk:
		return 0.0
	if separation + disk <= source:
		var ratio := disk / source
		return 1.0 - ratio * ratio
	var chord := 0.5 * (separation + (source - disk)*(source + disk)/separation)
	var h := sqrt(maxf(0.0, (source - chord)*(source + chord)))
	var a := atan2(h, chord)
	var b := atan2(h, separation - chord)
	var area := source*source*a + disk*disk*b - separation*h
	return clampf(1.0 - area/(PI*source*source), 0.0, 1.0)


static func observe(primary: String, observer_m: Array, epoch_s: float) -> Dictionary:
	if not System.BODIES.has(primary) or not F.valid(observer_m) or not is_finite(epoch_s):
		return {}
	var to_star := F.add(System.state(STAR, epoch_s, primary).position_m, observer_m, -1.0)
	var distance := F.norm(to_star)
	if distance == 0.0:
		return {}
	var direction := F.scale(to_star, 1.0 / distance)
	var angle := asin(minf(1.0, System.BODIES[STAR].radius_m / distance))
	var reading := {"direction": direction, "distance_m": distance, "radius_rad": angle,
		"visibility": 1.0, "occluder": "", "neighbor": "", "offset_m": [], "radius_sine": 0.0}
	for id in System.BODIES:
		if id == STAR:
			continue
		var offset := F.scale(observer_m, -1.0) if id == primary else F.add(
			System.state(id, epoch_s, primary).position_m, observer_m, -1.0)
		var d := F.norm(offset)
		if d == 0.0:
			continue
		var radius := minf(1.0, System.BODIES[id].radius_m / d)
		if id != primary and radius > reading.radius_sine:
			reading.neighbor = id
			reading.radius_sine = radius
			reading.offset_m = offset
		if d >= distance:
			continue
		var gap := atan2(F.norm(F.cross(direction, offset)), F.dot(direction, offset))
		var amount := visible_fraction(angle, asin(radius), gap)
		# Independent occultations report the most obstructing silhouette.
		if amount < reading.visibility:
			reading.visibility = amount
			reading.occluder = id
	return reading
