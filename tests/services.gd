extends "res://tests/air_service.gd"
# Cross-system custody through an aircraft, a carrier and a moon expedition.
const Wire = preload("res://core/storage/wire.gd")


func restart(f, id: String) -> void:
	var clone := Fleet.new()
	var data: Dictionary = f.snapshot()
	var parsed = Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(data))))
	check(id + ".exact", parsed == data, true)
	check(id + ".new", clone.restore(parsed), true)
	check(id + ".replace", f.restore(parsed), true)
	check(id + ".rewrite", f.snapshot() == clone.snapshot(), true)


func _initialize() -> void:
	var f := Fleet.new()
	if not f.has_method("personnel") or not f.has_method("service"):
		check("binding", false, true)
		quit(1)
		return
	var plane := "air-1"
	var ship := "flight-1"
	var total: float = f.crew.total_kg()
	check("cairn", f.crew.mass_kg("cairn"), total)
	check("deck", f.create_plane("empty"), true)
	check("carrier", f.add(f.draft), true)
	var dry_air: float = f.air.active().state.mass_kg
	var wet: float = f.active().state.mass_kg
	check("take", f.personnel("take", "nara", "", "kit"), true)
	check("board_air", f.personnel("board", "nara", plane), true)
	check("air_with_pilot", f.air.active().state.mass_kg, dry_air + 112)
	check("air_load_still_empty", f.air.active().state.payload_kg, 0.0)
	check("reserve", f.personnel("transfer", "nara", ship), true)
	check("no_teleport", f.active().state.mass_kg, wet)
	restart(f, "ticket")
	check("move", f.personnel("complete", "nara", ship), true)
	check("air_light", f.air.active().state.mass_kg, dry_air)
	check("aboard", f.active().state.mass_kg, wet + 112)
	check("rocket_freight", f.cargo_kg(0), 200.0)
	check("lose_load", f.trade("unload", [ship, 100000]).ok, true)
	check("not_lost", f.active().state.mass_kg, wet + 12)
	check("take_helm", f.personnel("pilot", "nara", ship), true)
	check("guidance", f.command("launch"), true)
	f.advance(550)
	check("orbit", f.active().state.phase, "orbit")
	check("time", f.crew.state.people.nara.pilot_s > 0, true)
	check("tether", f.personnel("eva", "nara", ship), true)
	check("outside", f.crew.location("nara"), "eva/nara")
	check("call", f.personnel("distress", "nara", ship), true)
	check("unconnected", f.personnel("rescue", "nara", plane), false)
	f.advance(10000.0)
	restart(f, "outside")
	check("board", f.personnel("board", "nara", ship), true)
	check("crew_total", f.crew.mass_kg("cairn") + f.crew.mass_kg(ship), total)
	var copy := f.snapshot()
	copy.crew.people.nara.bay = plane
	reject("wrong_ship", f, copy)
	copy = f.snapshot()
	copy.crew.people.nara.body_kg += 1
	reject("stored_mass", f, copy)
	copy = f.snapshot()
	copy.services.state.clock_s = "@0"
	reject("bad_service_clock", f, copy)
	copy = f.snapshot()
	copy.research.journal.append({})
	reject("false_claim", f, copy)
	copy = f.snapshot()
	copy.schema = "vela-fleet/4"
	reject("wrong_generation", f, copy)
	restart(f, "current")
	check("intact", f.crew.location("nara"), ship)
	delegation()
	landing()
	print("DONE ", count)
	quit(1 if failed else 0)


func delegation() -> void:
	var f := Fleet.new()
	f.create_plane("empty")
	var order := {"tag": "air-1", "origin": "cairn", "destination": "shoal",
		"cargo_id": "filters", "grams": 100000, "first_s": 60, "delegate": true}
	check("create_line", f.service("create", order), true)
	f.advance(90.0)
	check("flying", f.air.active().state.surface, "air")
	check("running", f.services.controller("air-1"), "line-1")
	restart(f, "run")
	f.advance(450.0)
	check("delivery", f.exchange.port_mass_g("shoal"), 100000)
	check("payment", f.exchange.state.balance_mcr.carrier, 300000)
	check("loaded", f.air.active().state.payload_kg, 0.0)
	restart(f, "return")


func landing() -> void:
	var f := Fleet.new()
	var tag := "flight-1"
	f.add(Fleet.Route.carrier())
	f.fit_lander()
	check("geo", f.personnel("board", "mira", tag), true)
	check("pilot", f.personnel("pilot", "mira", tag), true)
	f.command("launch")
	f.advance(1600)
	check("outbound", f.depart("skein"), true)
	f.advance(f.route().time_left())
	check("crew_extra_thrust", f.descend(), false)
	var light := Fleet.new()
	check("without_freight", light.restore(f.snapshot()), true)
	check("no_pallet", light.descend(false, 330.0), true)
	light.advance(light.route().time_left() + 30.0)
	if light.trip():
		check("separate_holds", light.port(0), "")
		check("no_goods", light.trade("unload", [tag, 100000]).ok, false)
		check("people_can_exit", light.personnel("disembark", "mira", tag), true)
		check("surface_base", light.crew.location("mira"), "skein")
		check("light_lander", light.trip().state.dry_kg, 600.0)
		restart(light, "pallet_in_orbit")
		check("crew_can_board", light.personnel("board", "mira", tag), true)
		check("crew_back", light.trip().state.dry_kg, 691.0)
		check("freight_still_aloft", light.cargo_kg(0), 200.0)
	else:
		check("light_party", false, true)
	check("detach", f.descend(true, 330.0), true)
	restart(f, "fall")
	f.advance(f.route().time_left() + 30.0)
	if not f.trip():
		check("landed", false, true)
		return
	check("ground_party", f.trip().state.dry_kg, 891.0)
	check("ground_unload", f.trade("unload", [tag, 100000]).ok, true)
	check("ground_cargo", f.trip().state.dry_kg, 791.0)
	check("eva", f.trip().command("eva"), true)
	f.receive_surveys()
	check("field", f.crew.location("mira"), "field/flight-1")
	check("field_kit", f.trip().mass_kg() - f.trip().craft_mass_kg(), 91.0)
	check("measure", f.trip().command("survey"), true)
	f.receive_surveys()
	restart(f, "ground")
	check("field_aboard", f.trip().command("board"), true)
	f.receive_surveys()
	check("pilot_restored", f.crew.location("mira"), tag)
	check("ascent_request", f.trip().command("ascend"), true)
	f.pilot_surface(40.0, Vector2.ZERO, 0.0)
	check("ascend", f.ascend(), true)
	f.advance(f.route().time_left())
	check("crew_returned", f.active().state.design.payload_kg, f.route().lander_kg() + 700.0 + 100.0 + 91.0)
	restart(f, "rejoin")
