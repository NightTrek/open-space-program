extends "res://tests/descent/footprint.gd"
## Compare conic queries, independent of host timing. The reference
## bisects just the last solver tick and knows the true time in advance.
const Crossing = preload("res://core/descent/footprint.gd")


class Measured:
	extends "res://core/projection/coast.gd"
	var queries := 0

	func at(seconds: float) -> Dictionary:
		queries += 1
		return super.at(seconds)


func _reference(ship: Craft, expected: float) -> int:
	var leg := Measured.new()
	leg.read(ship.state)
	var half := 0.5/float(ship.state.hz)
	var left := expected - half
	var right := minf(leg.span_s, expected + half)
	leg.queries = 0
	while true:
		var mid := left + (right-left)*0.5
		if mid <= left or mid >= right:
			break
		var point := leg.at(mid)
		if Crossing.gap(ship, point, ship.state.attitude_q) <= 0.0:
			right = mid
		else:
			left = mid
	return leg.queries


# A circular pass inside the support bounding box can be thousands of
# seconds long. Project the pod into the orbit's YZ plane for independent
# geometric bounds. A uniform reference steps by the minimum possible gap
# divided by the maximum angular closing rate.
func _circular(pod: Array) -> void:
	var height := 2.0
	var ship := drop(pod, height, [0.0, 0.0, -sqrt(MU/(RAD+height))])
	var y := -ship.clearance(Vector3.UP)
	var z := -ship.clearance(Vector3.FORWARD)
	var radius := sqrt(y*y + z*z)
	var uniform := ceili(TAU*radius/(height-radius)) + 1
	var forecast := Crossing.new()
	var measured := Measured.new()
	forecast.path = measured
	check("circle.placed", forecast.prepare(ship), true)
	check("circle.orbit", measured.kind, "Circular")
	check("circle.margin", height > radius, true)
	measured.queries = 0
	check("circle.clear", forecast.first(), {})
	print("Circular queries ", measured.queries, "   uniform ", uniform)
	check("circle.work", measured.queries < uniform, true)

	# Slightly lower, the bottom rim sweeps through the surface before
	# the farthest point aligns with the local vertical.
	height = 1.75
	var speed := sqrt(MU/(RAD+height))
	ship = drop(pod, height, [0.0, 0.0, -speed])
	check("circle.grazing", forecast.prepare(ship), true)
	var hit := forecast.first()
	var angle := atan2(z, y) - acos(height/radius)
	var expected := angle * (RAD+height)/speed
	check("circle.hit", not hit.is_empty(), true)
	check("circle.instant", hit.get("time_s", -1.0), expected, 1.0/ship.state.hz)


func _initialize() -> void:
	var pod := [part(1, "pod")]
	_circular(pod)
	var placed := Craft.new()
	placed.configure({"parts": pod}, {"environment": System.environment("skein")})
	for height in [1123.4531, 120000.0]:
		var tag := "root.%s" % height
		var ship := drop(pod, height + placed.state.altitude_m, F.ZERO)
		var r: float = RAD + placed.state.altitude_m + height
		var ratio: float = (RAD + placed.state.altitude_m)/r
		var expected := sqrt(r*r*r/(2.0*MU)) * (acos(sqrt(ratio)) + sqrt(ratio*(1.0-ratio)))
		var measured := Measured.new()
		var forecast := Crossing.new()
		forecast.path = measured
		check(tag+".available", forecast.prepare(ship), true)
		measured.queries = 0
		var hit := forecast.first()
		var binary := _reference(ship, expected)
		print("Contact queries at ", height, " m   ", measured.queries, "   bisection ", binary)
		check(tag+".instant", hit.time_s, expected, 1e-8)
		check(tag+".bracket", Crossing.gap(ship, hit, ship.state.attitude_q) <= 0.0, true)
		check(tag+".work", measured.queries < binary, true)
	finish()
