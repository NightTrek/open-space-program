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


func _initialize() -> void:
	var pod := [part(1, "pod")]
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
