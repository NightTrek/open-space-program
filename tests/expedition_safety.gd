extends SceneTree
# More than one crew can reach a site. Test unique custody across simultaneous
# encounters, interrupted transfers and an independent active carrier.
const Fleet = preload("res://core/program/fleet.gd")
const Route = Fleet.Route
var count := 0
var failed := false


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "FIELD." + id, "ok": ok, "actual": actual, "expected": expected}))


func disk(state: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(state, "", true, true))


func reject(id: String, world, data: Dictionary) -> void:
	var current: Dictionary = world.snapshot()
	var copy := Fleet.new()
	check(id + ".start", copy.restore(current), true)
	var before := copy.snapshot()
	check(id + ".rejected", copy.restore(disk(data)), false)
	check(id + ".preserved", copy.snapshot() == before, true)


func _initialize() -> void:
	var outside := Fleet.new()
	var pristine := outside.snapshot()
	outside.advance(9223372036854775808.0 / Fleet.Vehicle.HZ)
	check("tick_overflow_atomic", outside.snapshot() == pristine, true)
	check("malformed_transfer", outside.trade("deliver", []).ok, false)
	var f := Fleet.new()
	for i in 2:
		check("assemble_%d" % i, f.add(Route.carrier()), true)
		check("outfit_%d" % i, f.fit_lander(), true)
		check("launch_%d" % i, f.command("launch"), true)
	f.advance(1000.27)
	for i in 2:
		f.selected = i
		check("travel_%d" % i, f.depart("skein"), true)
	var moving: Dictionary = f.ships[0].state.duplicate(true)
	check("unrelated_flight", f.add(Route.carrier()), true)
	check("other_trade", f.trade("unload", [f.pod_tag(2), 50000]).ok, true)
	check("unchanged", f.ships[0].state == moving, true)
	f.selected = 1
	var broken := f.snapshot()
	broken.schema = "vela-fleet/2"
	reject("wrong_version", f, broken)
	broken = f.snapshot()
	broken.sorties[1].route.command[0] = "orra"
	reject("wrong_target", f, broken)
	f.advance(f.route().time_left())
	for i in 2:
		f.selected = i
		check("orbit_%d" % i, f.route().state.phase, "parking")
		check("release_%d" % i, f.descend(i == 0), true)
	f.advance(330)
	check("shore", f.port(0), "skein")
	check("parked", f.port(1), "")
	check("orbit_inventory", f.ships[1].state.design.payload_kg, 900.0)
	check("no_orbital_unload", f.trade("unload", [f.pod_tag(1), 200000]).ok, false)
	broken = f.snapshot()
	broken.sorties[0].trip.dry_kg -= 1.0
	reject("missing_mass", f, broken)
	broken = f.snapshot()
	broken.sorties[0].freight_below = false
	reject("switched_pod", f, broken)
	for i in 2:
		f.selected = i
		check("field_%d" % i, f.trip().command("eva"), true)
		check("target_%d" % i, f.trip().command("target", 1), true)
		check("walk_%d" % i, f.trip().command("sample"), true)
	f.advance(2.0)
	var resumed := Fleet.new()
	check("resume", resumed.restore(disk(f.snapshot())), true)
	if not resumed.active():
		quit(1)
		return
	resumed.advance(42.0)
	var first = resumed.sorties[0].trip
	var second = resumed.sorties[1].trip
	check("single_outcrop", resumed.site.taken.size(), 1)
	check("single_core", first.state.sample_kg + second.state.sample_kg, 1.2)
	check("walk_ends", first.state.route + second.state.route, "")
	check("unique_owner", first.state.samples.has("glass") != second.state.samples.has("glass"), true)
	check("read", Fleet.new().restore(disk(resumed.snapshot())), true)
	broken = resumed.snapshot()
	for i in 2:
		broken.sorties[i].trip.samples = {"glass": 1.2}
		broken.sorties[i].trip.sample_kg = 1.2
	reject("duplicate_core", resumed, broken)
	print("DONE ", count)
	quit(1 if failed else 0)
