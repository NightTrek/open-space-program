extends "res://tests/astrodynamics/closest_pass.gd"
## Eccentric anomaly supplies a separate geometric witness for close and
## widely spaced craft sharing one oriented ellipse.
const Motion = preload("res://core/astrodynamics/relative_frames.gd")
const Frames = Motion.Frames
const DT := 1e-7
const DX := 1e-6
var context := Frames.vela()
var map := Motion.new(context, T)
var home := context.key("vela")


func ellipse(e: float) -> Forecast.Coast:
	return Patch.arc([0.0, R, 0.0], [0.0, 0.0, -sqrt((1.0 + e) * MU / R)], "vela", T)


func twin(curve: Forecast.Coast, shift: float) -> Forecast.Coast:
	var start := curve.at(shift)
	return Patch.arc(start.position_m, start.velocity_mps, "vela", T)


func near_coincident() -> void:
	var delay := 0.0001
	for e in [0.05, 0.001, 0.00001]:
		var first := ellipse(e)
		var period: float = first.period_s
		var own := map.coast(home, first, 0.0, period)
		var peer := map.coast(home, twin(first, delay), 0.0, period)
		var result := map.extrema(own, peer, 0.0, period, DT, DX)
		var tag := "shared." + str(e)
		check(tag + ".turns", result.extrema.size(), 2)
		check(tag + ".first", result.closest.time_s, 0.5 * (period - delay), DT)
		check(tag + ".last", result.farthest.time_s, period - 0.5 * delay, DT)
		var peri_speed := sqrt((1.0 + e) * MU / R)
		check(tag + ".apo", result.closest.distance_m, peri_speed * delay * (1.0 - e) / (1.0 + e), DX)
		check(tag + ".peri", result.farthest.distance_m, peri_speed * delay, DX)


func opposed() -> void:
	var e := 0.36
	var first := ellipse(e)
	var period: float = first.period_s
	var own := map.coast(home, first, 0.0, 2.0 * period)
	var peer := map.coast(home, twin(first, period * 0.5), 0.0, 2.0 * period)
	var result := map.extrema(own, peer, period * 0.05, period * 1.05, DT, DX)
	# Opposite mean anomalies give two minima, and both maxima
	# occur with one craft at periapsis and the other at apoapsis.
	var anomaly := PI * 0.5
	for i in 12:
		anomaly -= (anomaly - e * sin(anomaly) - PI * 0.5) / (1.0 - e * cos(anomaly))
	var a := R / (1.0 - e)
	var small := 2.0 * a * sqrt(1.0 - e * e) * sin(anomaly)
	check("opposed.turns", result.extrema.size(), 4)
	for i in mini(4, result.extrema.size()):
		var event: Dictionary = result.extrema[i]
		var tag := "opposed.%d" % i
		check(tag + ".time", event.time_s, (i + 1) * 0.25 * period, DT)
		check(tag + ".distance", event.distance_m, 2.0 * a if i % 2 else small, DX)
		check(tag + ".kind", event.kind, "maximum" if i % 2 else "minimum")


func oblique() -> void:
	# At an interior maximum cos(h) = e cos(p), where 2h separates
	# the two eccentric anomalies and p is their average. Prescribe
	# p = pi/3, then generate both flights from the implied time shift.
	var e := 0.4
	var first := ellipse(e)
	var period: float = first.period_s
	var n := TAU / period
	var p := PI / 3.0
	var h := acos(e * cos(p))
	var gap := 2.0 * (h - sin(h) * cos(h)) / n
	var shift := (p - e * sin(p) * cos(h)) / n
	var centre := period - gap * 0.5
	var own := map.coast(home, first, 0.0, 3.0 * period)
	var peer := map.coast(home, twin(first, gap), 0.0, 3.0 * period)
	var result := map.extrema(own, peer, centre - 0.05 * period, centre + 0.95 * period, DT, DX)
	check("oblique.turns", result.extrema.size(), 4)
	var times := [centre, centre + shift, centre + 0.5 * period, centre + period - shift]
	for i in mini(times.size(), result.extrema.size()):
		var event: Dictionary = result.extrema[i]
		var tag := "oblique.%d" % i
		check(tag + ".time", event.time_s, times[i], DT)
		check(tag + ".kind", event.kind, "maximum" if i % 2 else "minimum")
		check(tag + ".slope", event.closure_mps, 0.0, 1e-7)


func _initialize() -> void:
	near_coincident()
	opposed()
	oblique()
	print("DONE ", count)
	quit(1 if failed else 0)
