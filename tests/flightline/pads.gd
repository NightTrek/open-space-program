extends "res://tests/flightline.gd"
## Choose a launch point independently of the aircraft, rocket, current
## craft and world. Exercise the public workshop with physical resting poses.
const Shop = preload("res://core/flightline/workshop.gd")
const Pad = preload("res://core/rigid/pad.gd")
const F = Line.Craft.F
const HOME := {"system_id": "vela", "version": 1, "body_id": "vela"}
const MOON := {"system_id": "vela", "version": 1, "body_id": "skein"}
const DEFAULT := {"lat_rad": 0.0, "lon_rad": 0.0, "azimuth_rad": PI * 0.5}
const TROPICS := {"lat_rad": 0.1967, "lon_rad": -1.456, "azimuth_rad": 1.17}


func _initialize() -> void:
	var shop := Shop.new()
	check("pads.control", shop.has_method("place_pad"), true)
	if not failed:
		_controls(shop)
	if not failed:
		_launch(shop)
	print("DONE ", count)
	quit(1 if failed else 0)


func _controls(shop) -> void:
	var before: Dictionary = shop.snapshot()
	check("pads.default", shop.launch_site().pad, DEFAULT)
	check("pads.elsewhere", shop.place_pad(MOON, TROPICS), false)
	check("pads.old_selection", shop.snapshot() == before, true)
	check("pads.reaffirm", shop.place_pad(HOME, DEFAULT), true)
	check("pads.unchanged", shop.snapshot() == before, true)
	var edited := TROPICS.duplicate()
	check("pads.set", shop.place_pad(HOME, edited), true)
	edited.azimuth_rad = 0.0
	shop.launch_site().pad.lat_rad = 0.0
	check("pads.detached", shop.launch_site().pad, TROPICS)
	check("pads.changed", shop.snapshot().schema, "vela-workshop/7")
	check("pads.flightline", shop.snapshot().line.schema, "flightline/7")
	check("pads.same", shop.select_site(HOME), true)
	check("pads.same_place", shop.launch_site().pad, TROPICS)
	check("pads.bench", shop.snapshot().library == before.library, true)
	var stationed: Dictionary = shop.snapshot()
	for bad in [null, {}, false, "Tropics", TROPICS.merged({"radius_m": 2.0}),
			{"lat_rad": 0.0, "lon_rad": 0.0}, {"lat_rad": 1.6, "lon_rad": 0.0, "azimuth_rad": 0.0},
			{"lat_rad": 0.0, "lon_rad": NAN, "azimuth_rad": 0.0},
			{"lat_rad": 0.0, "lon_rad": 0.0, "azimuth_rad": INF},
			{"lat_rad": "0", "lon_rad": 0.0, "azimuth_rad": 0.0}]:
		var tag := str(count)
		check("pads.invalid." + tag, shop.place_pad(HOME, bad), false)
		check("pads.atomic." + tag, shop.snapshot() == stationed, true)
	var dateline := {"lat_rad": 0.0, "lon_rad": 3.0 * PI, "azimuth_rad": -PI * 0.5}
	check("pads.wrap", shop.place_pad(HOME, dateline), true)
	check("pads.date", shop.launch_site().pad.lon_rad, -PI, 1e-14)
	check("pads.west", shop.launch_site().pad.azimuth_rad, 1.5 * PI, 1e-14)
	for pole in [-1, 1]:
		dateline.lat_rad = PI * pole * 0.5
		check("pads.pole." + str(pole), shop.place_pad(HOME, dateline), true)
		check("pads.meridian." + str(pole), shop.launch_site().pad.lon_rad, 0.0)
	check("pads.old", shop.restore(before), true)
	check("pads.legacy", shop.snapshot() == before and shop.launch_site().pad == DEFAULT, true)
	check("pads.restore", shop.restore(stationed), true)
	check("pads.recalled", shop.launch_site().pad, TROPICS)


func _launch(shop) -> void:
	var line = shop.line
	check("pads.delay", line.advance_to(2130.125), true)
	check("pads.rollout", shop.rollout(), true)
	if failed:
		print(shop.reason)
		return
	var initial: Dictionary = line.active().state
	var axes := Pad.frame(initial.environment, line.clock_s, TROPICS.lat_rad, TROPICS.lon_rad, TROPICS.azimuth_rad)
	var expect := F.scale(axes.up, F.norm(initial.position_m))
	check("pads.inertial", F.norm(F.add(initial.position_m, expect, -1.0)), 0.0, 1e-8)
	check("pads.orientation", initial.attitude_q, axes.vertical_q)
	check("pads.co_rotation", initial.velocity_mps, F.cross(initial.environment.rotation_rps, initial.position_m))
	check("pads.secure", line.command("secure"), true)
	check("pads.hold", line.advance(46.003125), true)
	var before: Dictionary = line.current().snapshot()
	check("pads.other", shop.select_site(MOON), true)
	check("pads.clear", shop.launch_site().pad, DEFAULT)
	check("pads.immutable", line.current().snapshot() == before, true)
	check("pads.second", shop.rollout(), true)
	check("pads.original", line.flights[0].pad, TROPICS)
	check("pads.reference", line.flights[1].pad, DEFAULT)
	var prior: Dictionary = shop.snapshot()
	var copy := Shop.new()
	check("pads.combined", copy.restore(prior), true)
	check("pads.restart", copy.snapshot() == prior, true)
	check("pads.resumed", copy.line.advance(14.125) and line.advance(14.125), true)
	check("pads.continuation", copy.snapshot() == shop.snapshot(), true)
	for bad in ["missing", "extra", "alone", "wrong", "before", "after", "unknown", "broken"]:
		var raw := prior.duplicate(true)
		match bad:
			"missing": raw.line.erase("pad")
			"extra": raw.line.pad.axis = 1
			"alone": raw.line.flights[1].erase("pad")
			"wrong": raw.line.flights[0].pad.lat_rad = -2.0
			"before": raw.schema = Shop.SITES
			"after": raw.line.schema = Line.SITES
			"unknown": raw.line.flights[1].pad.azimuth_rad = 2.0 * TAU
			"broken": raw.line.pad.lon_rad = -INF
		var active: Dictionary = copy.snapshot()
		check("pads.bad_history." + bad, copy.restore(raw), false)
		check("pads.protected." + bad, copy.snapshot() == active, true)
