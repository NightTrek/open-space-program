extends "res://tests/drafting.gd"
## Signs come from the physical measurement. At contact, millimetres
## distinguish a compressed support from visible metres of clearance.
const Instruments = preload("res://client/descent/instruments.gd")


func _initialize() -> void:
	check("indicator.unknown", Instruments.distance(null), "—")
	check("indicator.no_number", Instruments.distance(NAN), "—")
	check("indicator.void", Instruments.distance(INF), "—")
	check("indicator.rest", Instruments.distance(-0.0), "0.00 m")
	check("indicator.rounding", Instruments.distance(-1e-8), "0.00 m")
	check("indicator.below", Instruments.distance(-0.002), "-2.0 mm")
	check("indicator.above", Instruments.distance(0.002), "2.0 mm")
	check("indicator.close", Instruments.distance(0.0814), "81.4 mm")
	check("indicator.span", Instruments.distance(-1.25), "-1.25 m")
	check("indicator.orbit", Instruments.distance(120160.0), "120.16 km")
	check("indicator.planet", Instruments.distance(1100000.0), "1.10 Mm")
	check("indicator.bearing_west", Instruments.bearing(deg_to_rad(-90.0)), "270°")
	check("indicator.bearing_north", Instruments.bearing(deg_to_rad(359.9)), "000°")
	check("indicator.no_bearing", Instruments.bearing(null), "—")
	print("DONE ", count)
	quit(1 if failed else 0)
