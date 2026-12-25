extends SceneTree

const Values = preload("res://core/storage/values.gd")
const Lab = preload("res://core/research/research.gd")
const Network = preload("res://core/relay/network.gd")
const Route = preload("res://core/routes/route.gd")
const Vehicle = Route.Vehicle


class Sortie:
	var route := Route.new()
	var trip = null
	var returned := {}


class Campaign:
	var network := Network.new()
	var research := Lab.new()
	var clock_s := 0.0
	var selected := -1
	var ships := []
	var sorties := []
	var site := {"taken": {}, "surveys": []}

	func pod_tag(index: int) -> String:
		return "flight-%d" % (index + 1)

	func add() -> void:
		var ship := Vehicle.new()
		ship.configure(Route.carrier())
		var sortie := Sortie.new()
		selected = ships.size()
		ships.append(ship)
		sorties.append(sortie)
		network.register(pod_tag(selected), ship, sortie.route, clock_s)

	func study(action: String, args: Array) -> Dictionary:
		return research.submit(self, action, args)

	func advance(seconds: float) -> void:
		clock_s += seconds
		network.advance_to(clock_s)
		for i in ships.size():
			ships[i].advance(seconds)
			network.track(pod_tag(i), ships[i], sorties[i].route, clock_s)

	func restore(raw: Variant) -> bool:
		return research.restore(raw, network, site, sorties, ships, clock_s)


var count := 0
var failed := false


func check(name: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = is_finite(actual) and absf(actual - expected) <= tolerance
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "RESEARCH." + name, "actual": actual, "expected": expected,
		"tolerance": tolerance, "ok": ok}))


func disk(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value, "", true, true))


class Ground:
	var state := {"samples": {}}


func _restore(f: Campaign, name: String) -> void:
	var raw := f.research.snapshot()
	var n := Network.new()
	check(name + ".network", n.restore(disk(f.network.snapshot()), f.clock_s), true)
	f.network = n
	var lab := Lab.new()
	check(name + ".restore", lab.restore(disk(raw), n, f.site, f.sorties, f.ships, f.clock_s), true)
	check(name + ".equal", Values.same(lab.snapshot(), raw), true)
	f.research = lab


func _reject(f: Campaign, name: String, data: Variant) -> void:
	var before := f.research.snapshot()
	check("reject." + name, f.restore(data), false)
	check("atomic." + name, Values.same(before, f.research.snapshot()), true)


func _forecast() -> void:
	var f := Campaign.new()
	check("empty", f.study("record", ["wind"]).ok, false)
	f.add()
	check("start", f.study("record", ["wind"]).ok, true)
	check("held", f.study("curate", ["instrument/1"]).ok, false)
	check("same_epoch", f.study("record", ["wind"]).duplicate, true)
	check("one_packet", f.network.state.observations.size(), 1)
	_restore(f, "queued")
	f.advance(1.0)
	check("transmitting", f.network.state.observations["instrument/1"].status, "sending")
	_restore(f, "partial")
	f.advance(59.0)
	check("curate", f.study("curate", ["instrument/1"]).ok, true)
	check("unproven", f.study("publish", ["forecast"]).ok, false)
	check("second", f.study("record", ["wind"]).ok, true)
	f.advance(60)
	check("new", f.research.inspect(f).fresh, 1)
	check("receive", f.study("curate_all", []).ok, true)
	check("publish", f.study("publish", ["forecast"]).ok, true)
	var view := f.research.inspect(f)
	check("cites", view.projects.forecast.ids, ["instrument/1", "instrument/2"])
	check("fit.cos", view.model.cos_mps, 3.0, 1e-12)
	check("fit.sin", view.model.sin_mps, 4.0, 0.0625)
	check("fit.peak", view.model.amplitude_mps, 5.0, 0.0625)
	var analytic := (atan2(4.0, 3.0) + PI * 0.5) / Lab.Instruments.FREQUENCY
	check("fit.zero", view.lull.at_s, analytic, view.lull.uncertainty_s)
	check("fit.future", view.lull.wait_s > 0.0, true)
	check("fit.center", Lab.Instruments.predict(view.model, view.lull.at_s).value, 0.0, 1e-12)
	var original := f.research.snapshot()
	var forecast: Dictionary = f.research.state.publications.forecast.duplicate(true)
	check("repeat.publish", f.study("publish", ["forecast"]).duplicate, true)
	check("repeat.curate", f.study("curate", ["instrument/1"]).duplicate, true)
	check("repeat.all", f.study("curate_all", []).duplicate, true)
	view.projects.forecast.ids.clear()
	view.shelf["instrument/1"].source.details.value = -1.0
	view.journal.clear()
	check("detached", Values.same(original, f.research.snapshot()), true)
	_restore(f, "published")
	check("trial.no_flight", f.study("publish", ["trial"]).ok, false)
	f.advance(view.lull.wait_s)
	check("launch", f.ships.front().command("launch"), true)
	f.advance(0.5)
	check("airborne", f.ships[0].state.altitude_m > 0.0, true)
	check("trial.record", f.study("record", ["wind"]).ok, true)
	f.advance(6)
	f.study("curate_all", [])
	check("trial.publish", f.study("publish", ["trial"]).ok, true)
	check("trial.ids", f.research.state.publications.trial.proof.ids, ["instrument/3"])
	check("trial.forecast", f.research.state.publications.trial.proof.result.forecast, 5)
	check("trial.no_rewrite", Values.same(f.research.state.publications.forecast, forecast), true)
	_restore(f, "trial")
	var raw := f.research.snapshot()
	for pair in [["stamp", "epoch_s", -1.0], ["nan", "epoch_s", NAN], ["future", "epoch_s", f.clock_s + 0.1],
			["unknown", "kind", "advance"], ["replayed", "serial", 1], ["paper", "id", "forecast"],
			["payload", "proof", []], ["name", "id", 1.0], ["operation", "kind", false]]:
		var bad := raw.duplicate(true)
		bad.journal.back()[pair[1]] = pair[2]
		_reject(f, pair[0], bad)
	var corrupt := raw.duplicate(true)
	corrupt.journal.append(corrupt.journal.back().duplicate(true))
	corrupt.journal.back().serial = corrupt.journal.size()
	_reject(f, "double_award", corrupt)
	corrupt = raw.duplicate(true)
	corrupt.journal.back().proof.ids = ["instrument/1"]
	_reject(f, "citation", corrupt)
	corrupt = raw.duplicate(true)
	corrupt.journal[1].epoch_s = 1.0
	_reject(f, "before_radio", corrupt)
	corrupt = raw.duplicate(true)
	corrupt.journal[3].epoch_s = 55.0
	_reject(f, "reorder", corrupt)
	corrupt = raw.duplicate(true)
	corrupt.journal[4].proof["result"] = {"cos_mps": 3.1}
	_reject(f, "fit", corrupt)
	corrupt = raw.duplicate(true)
	corrupt.journal.clear()
	_reject(f, "lost_record", corrupt)
	var radio: Dictionary = f.network.state.observations["instrument/1"]
	var first: float = radio.details.value
	radio.details.value = first + 0.1
	_reject(f, "tamper", raw)
	radio.details.value = first
	radio.tag = "flight-2"
	_reject(f, "wrong_tag", raw)
	radio.tag = "flight-1"
	radio.path.append("loom")
	_reject(f, "wrong_path", raw)
	radio.path.pop_back()
	check("restore_after_rejection", f.restore(raw), true)


func _profiles() -> void:
	var f := Campaign.new()
	f.add()
	check("invalid.verb", f.study("send", ["wind"]).ok, false)
	check("invalid.sensor", f.study("record", ["vane"]).ok, false)
	check("invalid.profile", f.study("profile", ["huge"]).ok, false)
	check("invalid.id", f.study("curate", [15]).ok, false)
	check("invalid.args", f.study("curate_all", ["wind"]).ok, false)
	check("invalid.paper", f.study("publish", ["all"]).ok, false)
	check("invalid.time", f.network.advance_to(1.0), true)
	check("invalid.unsynced", f.study("record", ["wind"]).ok, false)
	f.advance(1.0)
	f.network.submit("flight-1", "load", ["science", 20.0, 2, false])
	check("power.off", f.study("record", ["wind"]).ok, false)
	f.network.submit("flight-1", "load", ["science", 20.0, 2, true])
	check("quick", f.study("profile", ["quick"]).ok, true)
	var a := f.study("record", ["wind"])
	check("fine", f.study("profile", ["fine"]).ok, true)
	var b := f.study("record", ["wind"])
	check("profile.idempotent", f.study("profile", ["fine"]).duplicate, true)
	var quick: Dictionary = f.network.state.observations[a.id]
	var fine: Dictionary = f.network.state.observations[b.id]
	check("cost.bits", fine.size_bytes, 64 * quick.size_bytes)
	check("cost.precision", fine.details.sigma * 8.0, quick.details.sigma, 1e-12)
	f.advance(1.0)
	check("cost.quick", quick.status, "received")
	check("cost.fine", fine.status, "sending")
	f.advance(20.0)
	check("cost.received", fine.status, "received")
	f.study("curate_all", [])
	check("degenerate.same", f.study("publish", ["forecast"]).ok, false)
	f.add()
	f.advance(339.0)
	check("aligned.energy", f.study("record", ["wind"]).ok, true)
	f.advance(20.0)
	f.study("curate_all", [])
	check("degenerate.half", f.study("publish", ["forecast"]).ok, false)
	f.study("profile", ["quick"])
	f.study("record", ["wind"])
	f.advance(5.0)
	f.study("curate_all", [])
	check("mixed_profile", f.study("publish", ["forecast"]).ok, true)
	_restore(f, "profiles")
	var bad := f.research.snapshot()
	bad.journal[0].id = "survey"
	_reject(f, "same_profile", bad)
	bad = f.research.snapshot()
	bad.journal[0].id = "fine"
	_reject(f, "profile_mismatch", bad)
	bad = f.research.snapshot()
	bad.journal[0].id = "unlisted"
	_reject(f, "missing_profile", bad)
	var start := 102.0 * 86400.0
	var later := Lab.Instruments.next_lull(f.research.inspect(f).model, f.clock_s + start)
	check("forecast.warp", later.wait_s, f.research.inspect(f).lull.wait_s, 1e-9)


func _sunlight() -> void:
	var f := Campaign.new()
	f.add()
	var ship: Vehicle = f.ships[0]
	var r := Vehicle.RADIUS + 150000.0
	ship.state.altitude_m = r - Vehicle.RADIUS
	ship.state.horizontal_mps = sqrt(Vehicle.MU / r)
	ship.state.phase = "orbit"
	f.network.track("flight-1", ship, null, 0)
	check("eclipse.now", f.network.inspect("flight-1").shadow, true)
	var shadow := f.study("record", ["light"])
	var alt := f.study("record", ["height"])
	var provenance := f.network.submit("flight-1", "observe", ["Cairn crosswind", 1400])
	check("initial.dark", f.network.state.observations[shadow.id].details.value, 0.0)
	check("initial.alt", f.network.state.observations[alt.id].details.value, 150000.0)
	f.advance(10)
	f.study("curate_all", [])
	check("generic.received", f.research.state.curated[provenance.id].sensor, "signal")
	check("generic.no_calibration", f.study("publish", ["forecast"]).ok, false)
	check("orbit.publish", f.study("publish", ["orbit"]).ok, true)
	check("eclipse.missing", f.study("publish", ["eclipse"]).ok, false)
	var rise: float = f.network.inspect("flight-1").next_s
	f.advance(rise + 1.0)
	check("eclipse.solar", f.network.inspect("flight-1").shadow, false)
	var lit := f.study("record", ["light"])
	check("eclipse.lit", lit.ok, true)
	check("eclipse.flux", f.network.state.observations[lit.id].details.value, 1300.0, 1.0)
	f.advance(TAU * sqrt(r * r * r / Vehicle.MU))
	f.study("curate_all", [])
	check("eclipse.publish", f.study("publish", ["eclipse"]).ok, true)
	check("eclipse.citations", f.research.state.publications.eclipse.proof.ids, [shadow.id, lit.id])
	_restore(f, "photometry")


func _field() -> void:
	var f := Campaign.new()
	f.add()
	var local: Sortie = f.sorties[0]
	local.route.state.phase = "surface"
	local.route.state.body = "skein"
	local.route.state.park = Route.Paths.orbit("skein", 330000.0, PI + 1.5, 0.0)
	f.network.track("flight-1", f.ships[0], local.route, 0)
	check("field.body", f.network.inspect("flight-1").position.body, "skein")
	check("field.remote_vane", f.study("record", ["wind"]).ok, false)
	f.site.surveys.append({"x": 12.0, "z": -5.0, "height_m": 1.0, "slope_deg": 2.5, "tick": 100})
	var radio := {"site": "Brine Cut", "method": "Surface altimetry", "x": 12.0, "z": -5.0,
		"height_m": 1.0, "slope_deg": 2.5}
	var new_reading: Dictionary = f.site.surveys[0].duplicate()
	new_reading.merge({"carrier": "flight-1", "epoch_s": 0.0})
	f.site.surveys.append(new_reading)
	for id in ["field/1", "field/2", "field/02", "field/3", "field/-1", "field/err", "generic/1"]:
		f.network.observe(id, "flight-1", "Terrain survey", radio)
	check("field.wait", f.study("curate", ["field/2"]).ok, false)
	check("field.occluded", f.network.inspect("flight-1").link.reason, "Behind Vela")
	# Test a different initial station orbit, above Cairn's horizon.
	var loom := Vehicle.new()
	loom.configure(Route.carrier())
	loom.state.altitude_m = 200000.0
	loom.state.angle_rad = 0.3
	loom.state.horizontal_mps = sqrt(Vehicle.MU / 1800000.0)
	f.network.track_loom(loom, 0.0)
	f.advance(90.0)
	var view := f.research.inspect(f)
	check("field.legacy", view.shelf.has("field/1"), false)
	check("field.order", view.shelf.keys(), ["field/2", "generic/1"])
	check("field.received", view.shelf["field/2"].available, true)
	check("field.relay", view.shelf["field/2"].source.path, ["flight-1", "loom", "cairn"])
	check("field.forger", view.shelf["generic/1"].source.sensor, "signal")
	check("field.generic", f.study("curate", ["generic/1"]).ok, true)
	check("field.fake_proof", f.study("publish", ["terrain"]).ok, false)
	check("field.curate", f.study("curate", ["field/2"]).ok, true)
	check("field.publish", f.study("publish", ["terrain"]).ok, true)
	check("field.altitude", f.research.state.publications.terrain.proof.result.height_m, 1.0)
	check("field.same_packet", f.study("publish", ["orbit"]).ok, true)
	_restore(f, "surface")
	for pair in [["carrier", "flight-9"], ["epoch_s", 1.0], ["slope_deg", 1.0],
			["height_m", 2.0], ["x", 10.1], ["z", -6]]:
		var v: Variant = new_reading[pair[0]]
		new_reading[pair[0]] = pair[1]
		_reject(f, "field_" + pair[0], f.research.snapshot())
		new_reading[pair[0]] = v
	new_reading.erase("carrier")
	_reject(f, "field_legacy", f.research.snapshot())
	new_reading["carrier"] = "flight-1"
	new_reading.erase("epoch_s")
	_reject(f, "field_no_time", f.research.snapshot())
	new_reading["epoch_s"] = 0.0

	var core := "core/flight-1/oxide"
	f.site.taken["oxide"] = 1.6
	local.trip = Ground.new()
	local.trip.state.samples["oxide"] = 1.6
	check("core.on_site", f.research.inspect(f).shelf[core].status, "In the field")
	check("core.awaiting", f.study("curate", [core]).ok, false)
	local.returned = local.trip.state.samples.duplicate()
	local.trip = null
	f.ships[0].state.phase = "landed"
	check("core.active_route", f.study("curate", [core]).ok, false)
	local.route.state.phase = "idle"
	f.ships[0].state.phase = "orbit"
	check("core.orbit", f.study("curate", [core]).ok, false)
	f.ships[0].state.phase = "crashed"
	check("core.crashed", f.study("curate", [core]).ok, false)
	f.ships[0].state.phase = "landed"
	check("core.curate", f.study("curate", [core]).ok, true)
	check("core.replay", f.study("curate", [core]).duplicate, true)
	check("core.publish", f.study("publish", ["core"]).ok, true)
	check("core.atlas", f.study("publish", ["atlas"]).ok, true)
	check("core.field_proof", f.research.state.publications.atlas.proof.ids, ["field/2", core])
	check("core.custody", local.returned, {"oxide": 1.6})
	check("core.site", f.site.taken, {"oxide": 1.6})
	check("core.radio_unchanged", f.network.state.observations.size(), 7)
	_restore(f, "returned")
	f.site.taken.oxide = 1.0
	_reject(f, "missing_sample", f.research.snapshot())
	f.site.taken.oxide = 1.6
	local.trip = Ground.new()
	local.trip.state.samples = local.returned
	local.returned = {}
	_reject(f, "not_returned", f.research.snapshot())
	local.returned = local.trip.state.samples
	local.trip = null
	f.add()
	f.sorties[1].returned["oxide"] = 1.6
	_reject(f, "double_custody", f.research.snapshot())
	f.sorties[1].returned.clear()
	var edited := f.research.snapshot()
	for e in edited.journal:
		if e.kind == "curate" and e.id == core:
			e.proof.recovery.tick += 1
	_reject(f, "future_recovery", edited)
	f.ships[0].command("launch")
	f.advance(1.0)
	_restore(f, "relaunch")


func _alternative() -> void:
	var f := Campaign.new()
	f.add()
	f.add()
	f.site.taken = {"glass": 1.2, "lace": 0.8}
	f.sorties[0].returned["glass"] = 1.2
	f.sorties[1].returned["lace"] = 0.8
	f.ships[0].state.phase = "landed"
	f.study("curate_all", [])
	check("atlas.insufficient", f.study("publish", ["atlas"]).ok, false)
	f.ships[1].state.phase = "landed"
	f.study("curate_all", [])
	check("atlas.two_cores", f.study("publish", ["atlas"]).ok, true)
	var proof: Dictionary = f.research.state.publications.atlas.proof
	check("atlas.two_flights", proof.ids, ["core/flight-1/glass", "core/flight-2/lace"])
	check("atlas.method", proof.result.method, "Two deposits")
	check("atlas.mass", proof.result.sample_kg, 2.0)
	_restore(f, "atlas")
	_reject(f, "wrong_type", true)
	_reject(f, "wrong_version", {"schema": "unknown", "journal": []})
	_reject(f, "absent_history", {"schema": Lab.SCHEMA, "journal": {}})
	_reject(f, "malformed_history", {"schema": Lab.SCHEMA, "journal": [null]})
	var old := Campaign.new()
	old.add()
	_restore(old, "migration")


func _initialize() -> void:
	_forecast()
	_profiles()
	_sunlight()
	_field()
	_alternative()
	print("DONE ", count)
	quit(1 if failed else 0)
