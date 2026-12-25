extends SceneTree
## Boundaries for version migration and atomic replacement of a running program.
const Fleet = preload("res://core/program/fleet.gd")
const Wire = preload("res://core/storage/wire.gd")
const INTRODUCED := [
	["loom", "exchange", "targets", "approaches", "maneuvers"],
	["sorties", "site"], ["air", "network"], ["crew", "services", "research"], ["campaign"]]
var count := 0
var failed := false


# Context providers can consult the candidate's launch records, custody and
# planned maneuvers. Observe the actual host passed to the domain callbacks.
class ObservedFleet extends Fleet:
	static var checked := false
	static var complete := true

	func context() -> Dictionary:
		if not ships.is_empty():
			checked = true
			complete = complete and maneuvers.size() == ships.size() and not logbook.is_empty() \
				and draft.name == "Tide survey" and crew.location("nara") == "flight-1"
		return super.context()


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "RESTORE." + id, "ok": ok, "actual": actual, "expected": expected}))


func _initialize() -> void:
	for v in range(1, 6):
		historical(v)
	linked_carriers()
	var mixed := active_program()
	var data := mixed.snapshot()
	var candidate := ObservedFleet.new()
	check("program.loaded", candidate.restore(data), true)
	check("program.context", ObservedFleet.checked, true)
	check("program.complete", ObservedFleet.complete, true)
	check("program.wire", Wire.encode(candidate.snapshot()) == Wire.encode(data), true)
	check("program.clock_carry", data.clock_error != 0.0, true)
	mixed.advance(0.5125)
	candidate.advance(0.5125)
	check("program.resumed", candidate.snapshot() == mixed.snapshot(), true)
	rollback(mixed, data)
	detached(data)
	print("DONE ", count)
	quit(1 if failed else 0)


func historical(version: int) -> void:
	var path := "res://tests/fixtures/restoration/v%d.json" % version
	if version == 4:
		path = "res://tests/fixtures/vela-fleet-4.json"
	var original: Dictionary = Wire.decode(JSON.parse_string(FileAccess.get_file_as_string(path)))
	var data := original.duplicate(true)
	var id := "v%d." % version
	check(id + "generation", data.schema, "vela-fleet/%d" % version)
	var host := Fleet.new()
	var valid := host.restore(data)
	check(id + "read", valid, true)
	if not valid:
		return
	check(id + "source", data == original, true)
	check(id + "clock", host.clock_s, [2.125, 40.25, 530.75, 48.5, 7.3125][version - 1])
	check(id + "phase", host.ships[0].state.phase, "orbit" if version == 3 else "ascent")
	check(id + "port", host.port(0), "")
	check(id + "crew", host.crew.location("nara"), "flight-1" if version == 5 else "cairn")
	check(id + "ships", host.ships.size(), 2 if version == 2 else 1)
	check(id + "planes", host.aircraft.size(), 1 if version >= 4 else 0)
	check(id + "stock", host.exchange.cargo_g("flight-1"), 200000)
	check(id + "clock_market", host.exchange.state.clock_s, floori(data.clock_s))
	check(id + "radio", host.network.state.nodes.size(), host.ships.size())
	check(id + "funding", host.campaign.state.cash_mcr, 0)
	var modern := host.snapshot()
	check(id + "current", modern.schema, "vela-fleet/6")
	var copy := Fleet.new()
	check(id + "reopen", copy.restore(Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(modern))))), true)
	check(id + "same", copy.snapshot() == modern, true)
	host.advance(0.1375)
	copy.advance(0.1375)
	check(id + "resume", copy.snapshot() == host.snapshot(), true)
	for section in INTRODUCED[version - 1]:
		var broken := data.duplicate(true)
		broken[section] = modern[section]
		check(id + "premature_" + section, host.restore(broken), false)
	check(id + "unchanged", host.snapshot() == copy.snapshot(), true)


func linked_carriers() -> void:
	# Two vehicles in the same orbit expose both the legacy commission
	# sequence and links in which the first vehicle targets a later one.
	var path := "res://tests/fixtures/restoration/v3.json"
	var original: Dictionary = Wire.decode(JSON.parse_string(FileAccess.get_file_as_string(path)))
	var raw := {"schema": "vela-fleet/1", "clock_s": original.clock_s, "draft": original.draft,
		"plans": [original.plans[0], original.plans[0].duplicate(true)],
		"ships": [original.ships[0], original.ships[0].duplicate(true)], "selected": 0, "logbook": []}
	raw.ships[1].angle_rad += 0.001
	var host := Fleet.new()
	check("links.migrate", host.restore(raw), true)
	var commands: Array = host.exchange.snapshot().commands
	check("links.receipt_order", commands.map(func(row): return row[1]),
		["bind/flight-1", "migration/flight-1", "bind/flight-2", "migration/flight-2"])
	check("links.target", host.select_target(1), true)
	var unpaired := host.snapshot()
	check("links.begin", host.begin_approach(false), true)
	var paired := host.snapshot()
	var reopened := Fleet.new()
	check("links.load", reopened.restore(paired), true)
	check("links.active", reopened.pair().active, true)
	check("links.partner", is_same(reopened.target(), reopened.ships[1]), true)
	check("links.owner", reopened.owner(1), 0)
	var other := Fleet.new()
	check("links.alternate", other.restore(unpaired), true)
	other.selected = 1
	check("links.reverse", other.select_target(0), true)
	check("links.alternate_pair", other.begin_approach(false), true)
	var conflict := paired.duplicate(true)
	conflict.targets[1] = 0
	conflict.approaches[1] = other.pair().snapshot()
	check("links.double_booked", reopened.restore(conflict), false)
	check("links.reset", other.restore(unpaired), true)
	other.selected = 1
	check("links.queue", other.schedule([{"offset_s": 100.0, "tangential_mps": 50.0, "radial_mps": 0.0}]), true)
	conflict = paired.duplicate(true)
	conflict.maneuvers[1] = other.queue().snapshot()
	check("links.busy", reopened.restore(conflict), false)
	check("links.previous", reopened.snapshot() == paired, true)
	check("links.queue_restore", reopened.restore(other.snapshot()), true)
	check("links.queue_active", reopened.queue().pending(), true)


func active_program() -> Fleet:
	var host := Fleet.new()
	check("setup.fund", host.fund("start", [3000000]).ok, true)
	check("setup.craft", host.add(host.draft), true)
	host.draft.name = "Tide survey"
	check("setup.board", host.personnel("board", "nara", "flight-1"), true)
	check("setup.pilot", host.personnel("pilot", "nara", "flight-1"), true)
	check("setup.plane", host.create_plane("empty"), true)
	var route := {"tag": "air-1", "origin": "cairn", "destination": "shoal",
		"cargo_id": "filters", "grams": 100000, "first_s": 60, "delegate": true}
	check("setup.schedule", host.service("create", route), true)
	check("setup.launch", host.command("launch"), true)
	host.advance(61.125)
	host.advance(0.1)
	return host


func references(host: Fleet) -> Array:
	return [host.campaign, host.services, host.network, host.crew, host.research, host.loom,
		host.exchange, host.air, host.air.active(), host.ships, host.active(), host.site,
		host.sorties[0], host.approaches[0], host.maneuvers[0], host.logbook, host.plans, host.draft]


func rollback(host: Fleet, data: Dictionary) -> void:
	var before := host.snapshot()
	var live := references(host)
	host.notice = "Awaiting uplink"
	for fault in ["version", "carry", "chronology", "selection", "target", "length", "receipt",
			"payload", "passenger", "service", "publication", "campaign"]:
		var corrupt := data.duplicate(true)
		match fault:
			"version": corrupt.schema = "vela-fleet/7"
			"carry": corrupt.clock_error = 1.0
			"chronology": corrupt.logbook[0].time = corrupt.clock_s + 0.1
			"selection": corrupt.selected = -1
			"target": corrupt.targets[0] = 0
			"length": corrupt.sorties.clear()
			"receipt": corrupt.exchange.commands.clear()
			"payload": corrupt.ships[0].design.payload_kg += 1.0
			"passenger": corrupt.crew.people.nara.bay = "air-1"
			"service": corrupt.services.state.clock_s = "@0"
			"publication": corrupt.research.journal.append({})
			"campaign": corrupt.campaign.ledger.append({})
		var input := corrupt.duplicate(true)
		check(fault + ".reject", host.restore(corrupt), false)
		check(fault + ".read_only", corrupt == input, true)
		var now := references(host)
		var same := true
		for i in live.size():
			same = same and is_same(live[i], now[i])
		check(fault + ".identity", same, true)
		check(fault + ".rollback", host.notice == "Awaiting uplink" and host.snapshot() == before, true)
	check("replace.valid", host.restore(data), true)
	check("replace.notice", host.notice, "")
	check("replace.state", host.snapshot() == data, true)


func detached(data: Dictionary) -> void:
	var copy := Fleet.new()
	var source := data.duplicate(true)
	check("detach.load", copy.restore(source), true)
	var output := copy.snapshot()
	for tree in [source, output]:
		tree.draft.name = "Changed"
		tree.plans[0].name = "Edited plan"
		tree.ships[0].design.name = "Renamed"
		tree.logbook[0].event = "Other event"
		tree.crew.people.nara.bay = "cairn"
		tree.air.models.clear()
		tree.campaign.steps.clear()
		tree.site.surveys.append({})
		tree.targets[0] = 0
		tree.services.state.routes.clear()
	check("detach.ownership", copy.snapshot() == data, true)
