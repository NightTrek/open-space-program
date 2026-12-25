extends SceneTree
## CREW-01. Real host contact, independent custody and save interruptions.
const Roster = preload("res://core/crew/roster.gd")
const Context = preload("res://core/crew/context.gd")
const Fleet = preload("res://core/program/fleet.gd")
const Yard = preload("res://core/yard/yard.gd")

var checks := 0
var failed := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = absf(actual - expected) <= tolerance if tolerance > 0 else actual == expected
	if not ok:
		failed += 1
	checks += 1
	print("CASE ", JSON.stringify({"id": "CREW-01." + id, "ok": ok, "actual": actual,
		"expected": expected, "tolerance": tolerance}))


func disk(data: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(data, "", true, true))


func _initialize() -> void:
	pilot()
	paths()
	exterior()
	field()
	validation()
	print("DONE ", checks)
	quit(1 if failed else 0)


func pair() -> Dictionary:
	var world := Fleet.new()
	world.add(Yard.default_design())
	world.add(Yard.default_design())
	return Context.build(world)


func pilot() -> void:
	var fleet := Fleet.new()
	var book := Roster.new()
	check("empty", Context.build(fleet).vessels.has("cairn"), true)
	fleet.add(Yard.default_design())
	var context := Context.build(fleet)
	var tag := Context.ship_tag(fleet, 0)
	check("tag", tag, "flight-1")
	check("host", context.vessels[tag].port, "cairn")
	check("station", context.vessels.loom.kind, "station")
	check("uncrewed", book.mass_kg(tag), 0.0)
	check("remote", book.pilot(tag), "")
	check("home", book.location("nara"), "cairn")
	var total := book.total_kg()
	check("take", book.command("take", "nara", tag, context, "kit"), true)
	check("held", book.state.gear.kit.holder, "nara")
	check("other_cannot_take", book.command("take", "elio", tag, context, "kit"), false)
	check("embark", book.command("board", "nara", tag, context), true)
	check("appoint", book.command("pilot", "nara", tag, context), true)
	check("assigned", book.pilot(tag), "nara")
	check("pilot_suit", book.pilot_mass_kg(tag), 100.0)
	check("gear_space", book.mass_kg(tag), 112.0)
	check("ground_ledger", book.mass_kg("cairn") + book.mass_kg(tag), total)
	check("duplicate_board", book.command("board", "nara", tag, context), false)
	check("stow", book.command("stow", "nara", tag, context, "kit"), true)
	check("stowed_cabin", book.state.gear.kit.bay, tag)
	check("stowed_still_aboard", book.mass_kg(tag), 112.0)
	check("second", book.command("board", "elio", tag, context), true)
	check("relief", book.command("pilot", "elio", tag, context), true)
	check("one_pilot", book.pilot(tag), "elio")
	check("off_duty", book.state.people.nara.pilot, false)
	check("relieve", book.command("relieve", "elio", tag, context), true)
	check("automation", book.pilot(tag), "")
	check("go_home", book.command("disembark", "elio", tag, context), true)
	book.command("pilot", "nara", tag, context)
	# Exercise the exact payload ledger the host reconciles before integration.
	var ship = fleet.active()
	var data: Dictionary = ship.state.duplicate(true)
	var mass: float = data.mass_kg
	data.design.payload_kg += book.mass_kg(tag)
	data.mass_kg += book.mass_kg(tag)
	check("added", ship.restore(data), true)
	check("whole_ship", ship.state.mass_kg, mass + 112.0)
	fleet.command("launch")
	book.sync(Context.build(fleet))
	fleet.advance(500.0)
	context = Context.build(fleet)
	check("to_orbit", ship.state.phase, "orbit")
	check("ticks", book.sync(context), true)
	check("profile_sorties", book.state.people.nara.flights, 1)
	check("flight_time", book.state.people.nara.flight_s, 500.0, 1e-8)
	check("logged_pilot_time", book.state.people.nara.pilot_s, 500.0, 1e-8)
	var before := book.snapshot()
	check("repeat_sync", book.sync(context), true)
	check("repeat_once", book.state == before, true)
	check("walk", book.command("eva", "nara", tag, context), true)
	check("pilot_vacant", book.pilot(tag), "")
	check("mass_exterior", book.mass_kg("eva/nara"), 100.0)
	check("mass_interior", book.mass_kg(tag), 12.0)
	var outside: Dictionary = book.state.people.nara.outside
	var v: Array = outside.velocity_mps
	check("hatch_speed", sqrt(v[0] * v[0] + v[1] * v[1]), ship.state.speed_mps, 1e-6)
	check("space_frame", outside.frame, "vela")
	check("reboard", book.command("board", "nara", tag, context), true)
	check("mass_back", book.mass_kg(tag), 112.0)
	check("empty_ledger", book.mass_kg("eva/nara"), 0.0)
	var stable := book.snapshot()
	context.clock_s = 1.0
	check("stale", book.sync(context), false)
	check("stale_atomic", book.state == stable, true)


func paths() -> void:
	var c := pair()
	var a := "flight-1"
	var b := "flight-2"
	var book := Roster.new()
	book.command("take", "nara", a, c, "case")
	book.command("board", "nara", a, c)
	book.command("pilot", "nara", a, c)
	var carried := book.mass_kg(a)
	check("reserve", book.command("transfer", "nara", b, c), true)
	check("pending_location", book.location("nara"), a)
	check("reserved_mass", book.mass_kg(b), 0.0)
	check("reserved_role", book.pilot(a), "nara")
	check("second_reservation", book.command("transfer", "nara", b, c), false)
	var saved := disk(book.snapshot())
	var reordered := c.duplicate(true)
	var tags: Array = c.vessels.keys()
	tags.reverse()
	reordered.vessels.clear()
	for tag in tags:
		reordered.vessels[tag] = c.vessels[tag].duplicate(true)
	var other := Roster.new()
	check("restore_transfer", other.restore(saved, reordered), true)
	check("pending_target", other.state.pending.nara.target, b)
	check("finish", other.command("complete", "nara", b, reordered), true)
	check("finish_direct", book.command("complete", "nara", b, c), true)
	check("equivalent", disk(other.snapshot()) == disk(book.snapshot()), true)
	check("finish_location", other.location("nara"), b)
	check("departed_mass", other.mass_kg(a), 0.0)
	check("received_mass", other.mass_kg(b), carried)
	check("received_case", other.state.gear.case.holder, "nara")
	check("captain_change", other.pilot(a), "")
	check("duplicate_finish", other.command("complete", "nara", b, reordered), false)
	check("duplicate_no_mass", other.mass_kg(b), carried)
	book.restore(saved, c)
	c.vessels[b].pressurized = false
	book.sync(c)
	check("pressure_cancel", book.state.pending.is_empty(), true)
	check("pressure_stays", book.location("nara"), a)
	check("pressure_stops", book.command("transfer", "nara", b, c), false)
	c.vessels[b].pressurized = true
	book.command("transfer", "nara", b, c)
	check("close_hatch", book.command("hatch", "nara", a, c), true)
	check("auto_cancel", book.state.pending.is_empty(), true)
	check("cancel_location", book.location("nara"), a)
	check("closed", book.command("eva", "nara", a, c), false)
	book.command("hatch", "nara", a, c)
	book.command("transfer", "nara", b, c)
	check("manual_cancel", book.command("cancel", "nara", b, c), true)
	check("cancel_mass", book.mass_kg(a), carried)
	book.command("transfer", "nara", b, c)
	c.vessels[b].port = ""
	book.sync(c)
	check("departed", book.state.pending.is_empty(), true)
	check("disconnected", book.command("transfer", "nara", b, c), false)
	c.vessels[b].linked = [a]
	c.vessels[a].linked = [b]
	check("dock", book.command("transfer", "nara", b, c), true)
	check("dock_finish", book.command("complete", "nara", b, c), true)
	check("dock_mass", book.mass_kg(b), carried)


func exterior() -> void:
	var c := pair()
	var a := "flight-1"
	var b := "flight-2"
	var book := Roster.new()
	book.command("board", "elio", b, c)
	book.command("pilot", "elio", b, c)
	book.command("take", "nara", a, c, "line")
	book.command("board", "nara", a, c)
	var moved := book.mass_kg(a)
	var aboard := book.mass_kg(b)
	book.command("eva", "nara", a, c)
	book.command("monitor", "nara", a, c)
	check("outside_location", book.location("nara"), "eva/nara")
	check("outside_mass", book.mass_kg("eva/nara"), moved)
	check("outside_removed", book.mass_kg(a), 0.0)
	check("distress", book.command("distress", "nara", a, c), true)
	check("signal", book.state.people.nara.distress, true)
	book.command("hatch", "nara", a, c)
	check("blocked_return", book.command("board", "nara", a, c), false)
	c.vessels[b].port = ""
	check("no_remote_rescue", book.command("rescue", "nara", b, c), false)
	var initial := book.reserve_s("nara")
	c.clock_s = 200.0
	c.vessels[a].position_m = [123.0, 14.0, 56.0]
	c.vessels[a].velocity_mps = [3.0, -4.0, 2.0]
	book.sync(c)
	check("eva_clock", book.state.people.nara.eva_s, 200.0)
	check("monitor", book.reserve_s("nara"), initial - 200.0, 1e-6)
	check("moving_anchor", book.state.people.nara.outside.position_m, [123.0, 14.0, 56.0])
	check("tether_speed", book.state.people.nara.outside.velocity_mps, [3.0, -4.0, 2.0])
	var copy := Roster.new()
	check("exterior_suspend", copy.restore(disk(book.snapshot()), c), true)
	var stale := book.snapshot()
	stale.people.nara.outside.position_m[1] += 5.0
	check("invalid_anchor", copy.restore(stale, c), false)
	c.clock_s = 86400.0 * 300
	copy.sync(c)
	check("monitor_empty", copy.reserve_s("nara"), 0.0)
	check("not_dead", copy.location("nara"), "eva/nara")
	c.vessels[b].port = "cairn"
	check("rescue", copy.command("rescue", "nara", b, c), true)
	check("rescued_location", copy.location("nara"), b)
	check("rescued_mass", copy.mass_kg(b), aboard + moved)
	check("rescued_gear", copy.state.gear.line.holder, "nara")
	check("rescue_logged", copy.state.people.elio.rescues, 1)
	check("rescue_saved", copy.restore(disk(copy.snapshot()), c), true)
	var assist := copy.snapshot()
	assist.log[-2].detail = "invalid"
	check("invalid_assist", copy.restore(assist, c), false)
	check("deactivate_signal", copy.state.people.nara.distress, false)
	check("repeat_rescue", copy.command("rescue", "nara", b, c), false)
	check("supply", copy.command("refill", "nara", b, c), true)
	check("full", copy.reserve_s("nara"), initial)
	check("global_mass", copy.total_kg(), book.total_kg())


class Host:
	extends RefCounted
	var clock_s := 42.0
	var selected := 0
	var ships := []
	var plans := []
	var sorties := []
	var aircraft := []
	var targets := []
	var approaches := []
	var loom = Fleet.station()
	var tags := ["boat-A", "boat-B"]

	func crew_ship_tag(i: int) -> String:
		return tags[i]

	func port(_i: int) -> String:
		return "cairn"

	func air_port(_i: int) -> String:
		return "shoal"


class Field:
	extends RefCounted
	var state := {}


func field() -> void:
	var world := Host.new()
	var boat := Fleet.new()
	boat.add(Yard.default_design())
	boat.add(Yard.default_design())
	world.ships = boat.ships
	world.plans = boat.plans
	var lander := Field.new()
	lander.state = {"phase": "landed", "px": 21.0, "pz": -11.0, "p_vx": 1.0, "p_vz": -0.5,
		"sample_kg": 3.0, "stowed_kg": 1.0, "walk_m": 40.0, "drive_m": 0.0}
	var trip := {"trip": lander, "route": null}
	world.sorties = [trip, {"trip": null, "route": null}]
	var air := Field.new()
	air.state = {"phase": "parked", "surface": "deck", "elapsed_s": 12.0,
		"decks": [{"id": "shoal", "name": "Shoal"}], "deck_id": "shoal",
		"attitude": [0.0, 0.0, 0.0, 1.0], "position_m": [400.0, 0.0, 8.0],
		"rates_rad_s": [0.0, 0.0, 2.0], "velocity_mps": [3.0, 0.0, 0.0]}
	world.aircraft = [air]
	var c := Context.build(world)
	check("host_key", c.selected, "boat-A")
	check("host_air_key", Context.air_tag(world, 0), "air-1")
	var plane: Dictionary = c.vessels["air-1"]
	check("host_air_port", plane.port, "shoal")
	check("host_air_rotation_x", plane.velocity_mps[0], 3.0 - 2.0 * plane.position_m[1], 1e-6)
	check("host_air_rotation_y", plane.velocity_mps[1], 2.0 * (plane.position_m[0] - 400.0), 1e-6)
	check("host_air_offset", plane.velocity_mps[0] != 3.0, true)
	var book := Roster.new()
	check("host_island", book.command("board", "nara", "air-1", c), false)
	book.command("board", "nara", "boat-A", c)
	book.command("pilot", "nara", "boat-A", c)
	lander.state.phase = "eva"
	world.ships.reverse()
	world.plans.reverse()
	world.tags.reverse()
	world.sorties.reverse()
	world.clock_s += 5.0
	c = Context.build(world)
	check("field_sync", book.sync(c), true)
	check("field_id", book.location("nara"), "field/boat-A")
	check("field_unique", book.mass_kg("boat-A"), 0.0)
	check("field_aboard", book.manifest_kg("boat-A"), 100.0)
	check("field_no_double_sample", book.mass_kg("field/boat-A"), 100.0)
	check("pilot_retained", book.pilot("boat-A"), "nara")
	check("field_named", book.state.people.nara.outside.kind, "field")
	check("field_sample", book.state.people.nara.outside.sample_kg, 2.0)
	check("field_no_fake_return", book.command("board", "nara", "boat-A", c), false)
	check("field_no_duplicate", book.command("eva", "nara", "boat-A", c), false)
	var restored := Roster.new()
	check("field_restore", restored.restore(disk(book.snapshot()), c), true)
	lander.state.phase = "rover"
	lander.state.px = 100.0
	world.clock_s += 42.0
	restored.sync(Context.build(world))
	check("field_rover", restored.state.people.nara.outside.mode, "rover")
	check("field_pos", restored.state.people.nara.outside.position_m[0], 100.0)
	check("field_clock", restored.state.people.nara.eva_s, 42.0)
	lander.state.phase = "landed"
	world.clock_s += 5.0
	restored.sync(Context.build(world))
	check("field_return", restored.location("nara"), "boat-A")
	check("field_mass_back", restored.mass_kg("boat-A"), 100.0)
	check("other_empty", restored.mass_kg("boat-B"), 0.0)
	# If the host advances an entire flight between polls, identify a
	# completed sortie without crediting hours spent tied to the deck.
	c = Context.build(world)
	plane = c.vessels["air-1"]
	plane.port = "cairn"
	restored.command("board", "elio", "air-1", c)
	plane.flight_active = true
	plane.port = "shoal"
	c.clock_s += 86400.0
	plane.flight_s += 86400.0
	check("jumped_plane", restored.sync(c), true)
	check("jumped_sortie", restored.state.people.elio.flights, 1)
	check("no_parked_hours", restored.state.people.elio.flight_s, 0.0)
	c.clock_s += 172800.0
	plane.flight_s += 172800.0
	restored.sync(c)
	check("no_false_sortie", restored.state.people.elio.flights, 1)
	check("jumped_saved", restored.restore(disk(restored.snapshot()), c), true)


func validation() -> void:
	var c := pair()
	var book := Roster.new()
	book.command("take", "nara", "flight-1", c, "kit")
	book.command("board", "nara", "flight-1", c)
	book.command("pilot", "nara", "flight-1", c)
	book.command("transfer", "nara", "flight-2", c)
	var original := book.snapshot()
	for key in ["schema", "wrong_type", "name", "pilot", "gear", "owner", "hidden", "energy", "flight_time", "anchor", "lost", "reserve", "history", "future"]:
		var corrupt := original.duplicate(true)
		match key:
			"schema": corrupt.schema = "vela-crew/9001"
			"wrong_type": corrupt.schema = []
			"name": corrupt.people.nara.name = 123
			"pilot":
				corrupt.people.elio.pilot = true
				corrupt.people.elio.bay = "flight-1"
			"gear": corrupt.gear.erase("case")
			"owner": corrupt.gear.kit.holder = "missing"
			"hidden": corrupt.gear.kit.bay = "flight-2"
			"energy": corrupt.people.nara.supply.power_j = -1.0
			"flight_time": corrupt.people.nara.flight_s = INF
			"anchor": corrupt.people.nara.outside = {"kind": "tether"}
			"lost": corrupt.people.nara.bay = "boat-X"
			"reserve": corrupt.pending.nara.target = "flight-1"
			"history": corrupt.log[0].person = "nobody"
			"future": corrupt.log[-1].time = 99999.0
		check("reject." + key, book.restore(corrupt, c), false)
		check("atomic." + key, book.state == original, true)
	check("json_valid", book.restore(disk(original), c), true)
	var copy := book.snapshot()
	copy.people.nara.bay = "changed"
	check("detached", book.location("nara"), "flight-1")
