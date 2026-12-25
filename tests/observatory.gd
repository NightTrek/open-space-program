extends SceneTree
const Fleet = preload("res://core/program/fleet.gd")
var count := 0
var failed := false


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "SYSTEMS." + id, "ok": ok, "actual": actual, "expected": expected}))


func disk(state: Dictionary) -> Dictionary:
	return JSON.parse_string(JSON.stringify(state, "", true, true))


func _initialize() -> void:
	var f = Fleet.new()
	if not f.has_method("telemetry"):
		check("network", false, true)
		quit(1)
		return
	check("empty", f.telemetry("observe", ["Camera", 4096]).ok, false)
	f.advance(20.0)
	check("network_clock", f.network.state.clock_s, 20.0)
	var other := Fleet.new()
	other.add(Fleet.Route.carrier("filters"))
	var forged_design := other.snapshot()
	forged_design.plans[0] = Fleet.Route.carrier("relay")
	forged_design.ships[0].design.cargo_id = "relay"
	check("bind_mismatch", other.restore(disk(forged_design)), false)
	check("bind_preserved", other.plans[0].cargo_id, "filters")
	check("carrier", f.add(Fleet.Route.carrier()), true)
	check("lander", f.fit_lander(), true)
	var tag := "flight-1"
	check("radio", f.network.state.nodes.has(tag), true)
	check("offline", f.telemetry("radio", [false, false, true, 60e9, 128000.0, "X"]).ok, true)
	var record: Dictionary = f.telemetry("observe", ["Spectrum", 65536])
	check("queued", record.ok, true)
	check("launch", f.command("launch"), true)
	f.advance(1200)
	check("waiting", f.network.state.observations[record.id].status, "queued")
	check("queue_save", f.restore(disk(f.snapshot())), true)
	check("online", f.telemetry("radio", [true, false, true, 60e9, 128000.0, "X"]).ok, true)
	f.advance(18000.0)
	check("receipt", f.network.state.received, [record.id])
	check("transfer", f.depart("skein"), true)
	f.advance(f.route().time_left() * 0.7)
	check("transit_clock", f.network.state.clock_s, f.clock_s)
	check("transfer_read", f.restore(disk(f.snapshot())), true)
	f.advance(f.route().time_left())
	check("park", f.route().state.body, "skein")
	check("descent", f.descend(), true)
	f.advance(f.route().time_left() + 30.0)
	check("ground", f.trip().state.phase, "landed")
	check("survey", f.trip().command("survey"), true)
	f.receive_surveys()
	check("observation", f.network.state.observations.size(), 2)
	f.receive_surveys()
	check("unique", f.network.state.observations.size(), 2)
	var survey: Dictionary = f.network.state.observations["field/1"]
	check("site", survey.details.site, "Brine Cut")
	check("moon", survey.body, "skein")
	check("source", survey.tag, tag)
	check("clock", survey.epoch_s, f.clock_s)
	check("new_vessel", f.add(f.draft), true)
	check("new_radio", f.network.state.nodes.size(), 2)
	f.advance(86400.0)
	check("background", f.network.state.observations["field/1"].status, "received")
	check("both", f.network.state.received.size(), 2)
	check("archive", f.restore(disk(f.snapshot())), true)
	var safe: Dictionary = f.snapshot()
	for key in ["clock_s", "nodes", "received", "schema"]:
		var corrupt := safe.duplicate(true)
		corrupt.network[key] = null
		check("reject_" + key, f.restore(disk(corrupt)), false)
		check("preserve_" + key, f.snapshot() == safe, true)
	var missing: Dictionary = f.snapshot()
	missing.network.nodes.erase("flight-2")
	check("radio_missing", f.restore(disk(missing)), false)
	var forged: Dictionary = f.snapshot()
	forged.site.surveys[0].carrier = "flight-2"
	check("wrong_survey_source", f.restore(disk(forged)), false)
	forged = f.snapshot()
	forged.site.surveys[0].height_m += 70.0
	check("altered_survey", f.restore(disk(forged)), false)
	forged = f.snapshot()
	var local_epoch: float = forged.site.surveys[0].epoch_s
	forged.site.surveys[0].tick = ceili((local_epoch + 100.0) * Fleet.Expedition.HZ)
	check("survey_older_than_program", f.restore(disk(forged)), false)
	var old: Dictionary = f.snapshot()
	old.schema = "vela-fleet/3"
	check("prevent_downgrade", f.restore(disk(old)), false)
	for key in ["crew", "research", "services", "campaign"]:
		old.erase(key)
	old.erase("network")
	old.erase("air")
	check("survey_missing_network", Fleet.new().restore(disk(old)), false)
	old.site.surveys[0].erase("carrier")
	check("survey_time_alone", Fleet.new().restore(disk(old)), false)
	old.site.surveys[0].erase("epoch_s")
	old.site.surveys[0].tick = old.sorties[0].trip.tick
	for id in ["shoal", "alder", "tender"]:
		old.exchange.setup.ports.erase(id)
		old.exchange.setup.balance_mcr.erase(id)
	check("load_expedition", f.restore(disk(old)), true)
	check("old_commission", f.network.state.nodes.size(), 2)
	check("old_time", f.network.state.clock_s, f.clock_s)
	check("old_site", f.site.surveys.size(), 1)
	check("new_island", f.exchange.state.ports.has("shoal"), true)
	f.selected = 0
	f.receive_surveys()
	check("legacy_untagged", f.network.state.observations.is_empty(), true)
	check("fresh_read", f.trip().command("survey"), true)
	f.receive_surveys()
	check("next_record", f.network.state.observations.keys(), ["field/2"])
	check("restore_again", f.restore(disk(f.snapshot())), true)
	print("DONE ", count)
	quit(1 if failed else 0)
