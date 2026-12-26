extends "res://tests/flightline.gd"
## Preserve the site's independent selection across older schema features
## in one save. Check the actual disk envelope, logical history and body state.
const Shop = preload("res://core/flightline/workshop.gd")
const Checkpoint = preload("res://client/flightline/checkpoint.gd")
const PATH := "user://multi-origin-record.json"


func _initialize() -> void:
	var shop := Shop.new()
	_run(shop)
	print("DONE ", count)
	quit(1 if failed else 0)


func _run(shop: Shop) -> void:
	var line := shop.line
	check("fleet.late", line.advance_to(1200.3125), true)
	check("fleet.wing", shop.library.example("swift"), true)
	check("fleet.takeoff", shop.rollout(), true)
	check("fleet.engine", line.fly_aircraft("stage"), true)
	check("fleet.director", line.fly_aircraft("engage", {"mode": "circuit"}), true)
	var historical := shop.snapshot()
	check("fleet.previous", historical.schema, Shop.AIRCRAFT)
	check("fleet.write", Checkpoint.write(PATH, shop), true)
	check("fleet.skein", shop.select_site(shop.sites()[1].key), true)
	check("fleet.load", shop.library.example("dart"), true)
	check("fleet.pad", shop.rollout(), true)
	check("fleet.stage", line.command("stage"), true)
	check("fleet.thrust", line.command("throttle", 0.9), true)
	check("fleet.progress", line.advance(2.09375), true)
	check("fleet.pointing", line.steer("engage", {"mode": "hold"}), true)
	check("fleet.pair", line.rehearse(), true)
	check("fleet.collars", line.berth("guide"), true)
	check("fleet.other", shop.select_site(shop.sites()[2].key), true)
	check("fleet.continue", line.advance(0.375), true)
	var layered := shop.snapshot()
	check("fleet.schema", layered.schema, Shop.SITES)
	check("fleet.line", layered.line.schema, Line.SITES)
	check("fleet.entries", layered.line.flights.size(), 4)
	check("fleet.aircraft", layered.line.flights[0].has("aircraft"), true)
	check("fleet.steering", layered.line.flights[1].has("attitude"), true)
	check("fleet.berths", layered.line.berths.size(), 1)
	check("fleet.home", layered.line.flights[0].origin.body_id, "vela")
	check("fleet.moon", layered.line.flights[1].origin.body_id, "skein")
	check("fleet.practice", layered.line.flights[2].origin.body_id, "vela")
	check("fleet.selected", layered.line.site.body_id, "orra")
	check("fleet.save", Checkpoint.write(PATH, shop), true)
	var restored := Shop.new()
	check("fleet.load_disk", Checkpoint.read(PATH, restored), true)
	check("fleet.checkpoint", restored.snapshot() == layered, true)
	if failed:
		print(restored.reason)
		return
	for i in 4:
		check("fleet.select.%d" % i, restored.line.select(i), true)
		check("fleet.owner.%d" % i, restored.line.control_owner(), ["aircraft", "attitude", "berthing", "berthing"][i])
		check("fleet.world.%d" % i, restored.line.primary_id(), ["vela", "skein", "vela", "vela"][i])
	check("fleet.focus", restored.line.select(line.selected), true)
	check("fleet.march", line.advance(0.625), true)
	check("fleet.march.a", restored.line.advance(0.1875), true)
	check("fleet.march.b", restored.line.advance(0.4375), true)
	check("fleet.independent", restored.snapshot() == shop.snapshot(), true)
	var following := restored.snapshot()
	for damage in ["mislabel", "attitude", "director", "berths", "origin"]:
		var corrupt := layered.duplicate(true)
		match damage:
			"mislabel": corrupt.line.flights[2].origin = corrupt.line.site
			"attitude": corrupt.line.flights[1].erase("attitude")
			"director": corrupt.line.flights[0].erase("aircraft")
			"berths": corrupt.line.erase("berths")
			"origin": corrupt.line.flights[0].origin.erase("body_id")
		check("fleet.reject." + damage, restored.restore(corrupt), false)
		check("fleet.atomic." + damage, restored.snapshot() == following, true)
	check("fleet.backup", Checkpoint.read(PATH + ".bak", restored), true)
	check("fleet.history", restored.snapshot() == historical, true)
	check("fleet.reset", restored.launch_site().key.body_id, "vela")
