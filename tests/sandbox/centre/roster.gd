extends "res://tests/flightline.gd"
## Browsing any mission must be independent of whoever actually has control.
const Home = preload("res://core/flightline/home_bearing.gd")
const Shop = preload("res://core/flightline/workshop.gd")
const ROSTER_PATH := "res://client/sandbox/centre/roster.gd"
const SK := {"system_id": "vela", "version": 1, "body_id": "skein"}


func _initialize() -> void:
	var shop := Shop.new()
	var line := shop.line
	check("centre.roster.available", ResourceLoader.exists(ROSTER_PATH), true)
	if not failed:
		var roster = load(ROSTER_PATH)
		_bays(shop.library)
		_fleet(roster, shop, line)
	print("DONE ", count)
	quit(1 if failed else 0)


func _bays(book: Library) -> void:
	var start := book.snapshot()
	var spire: Dictionary = book.preview_bay("vertical")
	var swift: Dictionary = book.preview_bay("horizontal")
	check("centre.spire", [spire.name, spire.parts.size()], ["Spire", 7])
	check("centre.swift", [swift.name, swift.parts.size()], ["Swift", 17])
	check("centre.view", book.snapshot() == start, true)
	spire.parts.clear()
	check("centre.detached", book.snapshot() == start, true)
	check("centre.hall", book.visit_bay("horizontal"), true)
	check("centre.same", book.bench.snapshot() == swift, true)
	check("centre.blank", book.blank("vertical"), true)
	book.bench.title = "An unfinished draft"
	check("centre.file", book.visit_bay("horizontal"), true)
	var before := book.snapshot()
	var pad: Dictionary = book.preview_bay("vertical")
	check("centre.draft", [pad.name, pad.parts.size()], ["An unfinished draft", 0])
	pad.name = "Overwritten"
	check("centre.untouched", before == book.snapshot(), true)
	check("centre.open_hall", book.preview_bay("horizontal") == book.bench.snapshot(), true)
	check("centre.no_hall", book.preview_bay("bogus"), {})
	check("centre.rocket", book.example("spire"), true)


func _fleet(roster, shop: Shop, line: Line) -> void:
	check("centre.empty", roster.seats(line), [])
	check("centre.unknown", roster.find(line, {}), -1)
	check("centre.first", shop.rollout(), true)
	var cradle: Dictionary = roster.seats(line)[0]
	check("centre.stage", line.command("stage") and line.command("throttle", 1.0), true)
	check("centre.live", line.advance(2.0) and line.command("stage") and line.advance(0.503125), true)
	check("centre.split", line.pieces().size(), 2)
	check("centre.site", shop.select_site(SK), true)
	check("centre.second", shop.rollout(), true)
	check("centre.focus", [line.selected, line.focus], [1, 0])
	var initial := shop.snapshot()
	var rows: Array = roster.seats(line)
	check("centre.count", rows.size(), 3)
	check("centre.old", rows[0].scope.flight_id, 1)
	check("centre.booster", rows[1].scope.piece, 1)
	check("centre.report", rows[1].mass_kg, line.flights[0].bodies[1].state.mass_kg)
	check("centre.active", rows[2].scope.flight_id, 2)
	check("centre.focused", [rows[0].active, rows[1].active, rows[2].active], [false, false, true])
	check("centre.primary", rows[1].scope.primary_key.body_id, "vela")
	check("centre.moon", rows[2].scope.primary_key, SK)
	var watched: Dictionary = roster.inspect(line, rows[1].scope)
	check("centre.live_sample", watched.ok, true)
	check("centre.current", roster.inspect(line, rows[2].scope) == Home.read(line), true)
	check("centre.surface", watched.target.primary_key.body_id, "vela")
	check("centre.clock", watched.pending_s, 0.003125, 1e-10)
	check("centre.noswitchover", initial == shop.snapshot(), true)
	for bad in [{}, {"flight_id":1}, rows[1].scope.merged({"piece":-1}, true),
			rows[1].scope.merged({"piece":0}, true), rows[1].scope.merged({"primary_key":SK}, true),
			rows[1].scope.merged({"piece":1.0}, true)]:
		check("centre.bad." + str(count), roster.find(line, bad), -1)
	check("centre.select", line.select(0, 1), true)
	check("centre.match", Home.read(line) == watched, true)
	check("centre.low", roster.inspect(line, {}), {})
	check("centre.retire", line.retire(0), true)
	check("centre.missing", roster.find(line, cradle.scope), -1)
	check("centre.none", roster.inspect(line, rows[1].scope), {})
	check("centre.moved", roster.find(line, rows[2].scope), 0)
	check("centre.again", shop.restore(shop.snapshot()), true)
	check("centre.restored", roster.find(shop.line, rows[2].scope), -1)
	var current: Dictionary = roster.seats(shop.line)[0]
	check("centre.match_id", current.scope.flight_id, rows[2].scope.flight_id)
	check("centre.new_object", current.scope != rows[2].scope, true)
	check("centre.primary_now", roster.find(shop.line, current.scope), 0)
