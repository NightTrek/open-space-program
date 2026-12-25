extends SceneTree

const Network = preload("res://core/relay/network.gd")
const Route = preload("res://core/routes/route.gd")
const Vehicle = preload("res://core/flight/vehicle.gd")
const Yard = preload("res://core/yard/yard.gd")

var count := 0
var failures := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = is_finite(actual) and absf(actual - expected) <= tolerance
	if not ok:
		failures += 1
	count += 1
	print("CASE ", JSON.stringify({"id": "RELAY." + id, "ok": ok, "expected": expected,
		"actual": actual, "tolerance": tolerance}))


func _initialize() -> void:
	blackout()
	priorities()
	shadows()
	relay_paths()
	disconnected()
	receipts()
	coasts()
	rejections()
	commands()
	warp_route()
	reacquire()
	atomic_power()
	remote_warp()
	archives()
	print("DONE ", count)
	quit(1 if failures else 0)


func ship(angle: float, altitude := 150000.0) -> Vehicle:
	var craft := Vehicle.new()
	craft.configure(Yard.default_design())
	var s := craft.state.duplicate(true)
	s.altitude_m = altitude
	s.max_altitude_m = altitude
	s.horizontal_mps = sqrt(Vehicle.MU / (Vehicle.RADIUS + altitude))
	s.angle_rad = angle
	s.phase = "orbit"
	craft.restore(s)
	return craft


func blackout() -> void:
	var n := Network.new()
	check("solar.bind", n.register("A", ship(0.0), Route.new(), 0.0), true)
	var current := n.inspect("A")
	check("solar.eclipse", current.shadow, true)
	check("solar.demand", current.demand_w, 100.0)
	check("solar.forecast", current.empty_in_s, 360.0)
	check("solar.coast", n.advance_to(359.75), true)
	check("solar.before", n.state.nodes.A.charge_j, 25.0, 1e-8)
	n.advance_to(360.0)
	check("solar.empty", n.state.nodes.A.charge_j, 0.0)
	check("solar.shed", n.inspect("A").granted.radio, 0.0)


func disk(value: Variant) -> Variant:
	return JSON.parse_string(JSON.stringify(value, "", true, true))


func setup(angle := 0.0) -> Network:
	var n := Network.new()
	n.register("A", ship(angle), Route.new(), 0.0)
	return n


func priorities() -> void:
	var n := setup(PI)
	check("priority.empty", n.submit("A", "battery", [0.0]).ok, true)
	check("priority.solar", n.submit("A", "array", [55.0]).ok, true)
	var allocation: Dictionary = n.inspect("A").granted
	check("priority.command", allocation.command, 20.0)
	check("priority.life", allocation.life, 25.0)
	check("priority.radio", allocation.radio, 10.0)
	check("priority.science", allocation.science, 0.0)
	check("priority.radio_low", n.inspect("A").online, false)
	n.submit("A", "array", [9.0])
	check("priority.tie_command", n.inspect("A").granted.command, 4.0, 1e-8)
	check("priority.tie_life", n.inspect("A").granted.life, 5.0, 1e-8)
	n.submit("A", "load", ["radio", 8.0, -1, true])
	check("priority.promote", n.inspect("A").online, true)
	n.submit("A", "load", ["science", 20.0, 0, false])
	check("priority.disabled", n.inspect("A").demand_w, 53.0)
	n.advance_to(10)
	check("priority.unserved", n.state.nodes.A.unserved_j, 440.0, 1e-8)
	n.submit("A", "battery", [36000.0])
	check("priority.no_free_charge", n.state.nodes.A.charge_j, 0.0)
	n.submit("A", "array", [153.0])
	n.advance_to(410.0)
	check("priority.full", n.state.nodes.A.charge_j, 36000.0, 1e-8)
	check("priority.curtailed", n.state.nodes.A.curtailed_j, 4000.0, 1e-8)


func shadows() -> void:
	var n := setup()
	var vela_rate := sqrt(2.4e13 / 1750000.0 ** 3)
	var planet_rate := sqrt(1.6e18 / 2.0e10 ** 3)
	var dawn := asin(1600000.0 / 1750000.0) / (vela_rate - planet_rate)
	check("shadow.vela_exit", n.inspect("A").next_s, dawn, 1e-8)
	n.advance_to(dawn - 0.01)
	check("shadow.before", n.inspect("A").shadow, true)
	n.advance_to(dawn + 1.0)
	check("shadow.after", n.inspect("A").shadow, false)
	check("shadow.one_second", n.state.nodes.A.charge_j, 80.0, 1e-7)
	check("shadow.sunrise", n.inspect("A").online, true)
	var moon := Route.new()
	moon.state.phase = "parking"
	moon.state.body = "skein"
	moon.state.park = Route.Paths.orbit("skein", 330000.0, 0.0, 0.0)
	check("shadow.moon_track", n.register("B", ship(0.0), moon, n.state.clock_s), true)
	var moon_rate := sqrt(1.35e11 / 330000.0 ** 3)
	var half_night := asin(300000.0 / 330000.0) / (moon_rate - planet_rate)
	check("shadow.moon_night", n.inspect("B").dark_s, 2 * half_night, 1e-7)
	check("shadow.moon_body", n.inspect("B").position.body, "skein")
	check("shadow.unknown", n.inspect("none"), {})


func relay_paths() -> void:
	var n := setup(0.65)
	n.track_loom(ship(0.35, 200000.0), 0.0)
	var link: Dictionary = n.inspect("A").link
	check("path.relay", link.path, ["A", "loom", "cairn"])
	check("path.rate", link.rate_bps, 64000.0, 1e-7)
	check("path.light", link.light_s, link.distance_m / 299792458.0, 1e-12)
	n.submit("A", "loom", [false])
	check("path.blocked", n.inspect("A").link.ok, false)
	check("path.body", n.inspect("A").link.reason, "Behind Vela")
	n.register("B", ship(0.35, 200000.0), Route.new(), 0.0)
	n.submit("B", "radio", [true, true, true, 6e10, 128000.0, "X"])
	check("path.peer", n.inspect("A").link.path, ["A", "B", "cairn"])
	n.submit("A", "loom", [true])
	check("path.tie", n.inspect("A").link.path, ["A", "B", "cairn"])
	n.submit("B", "radio", [true, true, true, 6e10, 8000, "X"])
	check("path.fast", n.inspect("A").link.path, ["A", "loom", "cairn"])
	n.submit("A", "radio", [true, false, true, 5.0, 128000.0, "X"])
	check("path.range", n.inspect("A").link.reason, "Out of range")
	n.submit("A", "radio", [true, false, true, 6e10, 128000.0, "S"])
	check("path.band", n.inspect("A").link.reason, "Incompatible band")
	n.submit("A", "radio", [true, false, false, 6e10, 128000.0, "X"])
	check("path.point", n.inspect("A").link.reason, "Antenna unpointed")
	n.submit("A", "radio", [true, false, true, 6e10, 128000.0, "X"])
	n.submit("A", "delay", [false])
	check("path.instant_light", n.inspect("A").link.light_s, 0.0)


func disconnected() -> void:
	var n := setup()
	var data := {"site": "Brine Cut", "sample_kg": 0.8, "method": "Probe", "size_bytes": 32000}
	check("outage.observe", n.observe("site/a", "A", "Field data", data).ok, true)
	check("outage.repeated", n.observe("site/a", "A", "Field data", data).duplicate, true)
	check("outage.conflict", n.observe("site/a", "A", "Other").ok, false)
	n.advance_to(0.75)
	var record: Dictionary = n.state.observations["site/a"]
	check("outage.progress", record.remaining_bits, 160000.0, 1e-7)
	n.submit("A", "radio", [false, false, true, 6e10, 128000.0, "X"])
	n.advance_to(20.0)
	check("outage.hold", record.remaining_bits, 160000.0)
	check("outage.queued", record.status, "queued")
	var restored := Network.new()
	check("outage.restore", restored.restore(disk(n.snapshot()), 20.0), true)
	check("outage.one", restored.state.nodes.A.queue.size(), 1)
	restored.submit("A", "radio", [true, false, true, 6e10, 128000.0, "X"])
	restored.advance_to(21.25)
	var m: Dictionary = restored.state.observations["site/a"]
	check("outage.light", m.status, "in_flight")
	check("outage.sent", m.sent_s, 21.25, 1e-8)
	var copy := Network.new()
	check("outage.in_flight_restore", copy.restore(disk(restored.snapshot()), 21.25), true)
	copy.submit("A", "radio", [false, false, true, 6e10, 128000.0, "X"])
	copy.advance_to(22.0)
	check("outage.received", copy.state.received, ["site/a"])
	check("outage.contents", copy.state.observations["site/a"].details.sample_kg, 0.8)
	check("outage.retry", copy.observe("site/a", "A", "Field data", data).duplicate, true)
	copy.advance_to(10000.0)
	check("outage.no_duplicate", copy.state.received, ["site/a"])


func receipts() -> void:
	var a := setup(-0.65)
	a.submit("A", "loom", [false])
	a.submit("A", "observe", ["Atmosphere", 16000])
	a.submit("A", "observe", ["Radio", 16000])
	check("receipt.mask", a.inspect("A").link.ok, false)
	var b := Network.new()
	b.restore(a.snapshot(), 0.0)
	a.advance_to(300.0)
	for i in 300:
		b.advance_to(i + 1.0)
	check("receipt.count", a.state.received.size(), 2)
	check("receipt.order", a.state.received, ["measurement/1", "measurement/2"])
	check("receipt.same", a.state.received, b.state.received)
	for id in a.state.received:
		var direct: Dictionary = a.state.observations[id]
		var split: Dictionary = b.state.observations[id]
		check("receipt." + id + ".delay", direct.arrival_s > direct.sent_s, true)
		check("receipt." + id + ".sent", direct.sent_s, split.sent_s, 1e-7)
		check("receipt." + id + ".received", direct.received_s, split.received_s, 1e-7)


func coasts() -> void:
	for case in [[0.0, 36000.0], [130.0, 500.0], [500.0, 72000.0], [75.0, 900000.0], [108.0, 0.0]]:
		var fast := setup(0.46)
		fast.submit("A", "array", [case[0]])
		fast.submit("A", "battery", [case[1]])
		var fine := Network.new()
		fine.restore(fast.snapshot(), 0.0)
		fast.advance_to(36000.0)
		for i in 360:
			fine.advance_to(100.0 * (i + 1))
		for key in ["charge_j", "generated_j", "consumed_j", "curtailed_j", "unserved_j"]:
			check("coast.%d.%s" % [case[0], key], fast.state.nodes.A[key], fine.state.nodes.A[key], 1e-5)
	var remote := setup()
	remote.submit("A", "radio", [false, false, true, 6e10, 128000.0, "X"])
	remote.observe("far", "A", "Signal")
	check("coast.warp", remote.advance_to(1.0e12), true)
	check("coast.held", remote.state.nodes.A.queue, ["far"])
	check("coast.replay", Network.new().restore(disk(remote.snapshot()), 1e12), true)


func rejections() -> void:
	var n := setup()
	n.observe("record", "A", "Science")
	var original := n.snapshot()
	check("bad.duplicate", n.register("A", ship(0.0), null, 0.0), false)
	check("bad.stale", n.track("A", ship(0.0), null, 1.0), false)
	check("bad.unknown", n.submit("B", "observe", ["Scan", 1]).ok, false)
	check("bad.watts", n.submit("A", "array", [-1.0]).ok, false)
	check("bad.capacity", n.submit("A", "battery", [NAN]).ok, false)
	check("bad.power", n.submit("A", "load", ["life", INF, 3, true]).ok, false)
	check("bad.delay", n.submit("A", "delay", [5]).ok, false)
	check("bad.bits", n.submit("A", "observe", ["Scan", -5]).ok, false)
	check("bad.time", n.advance_to(-1.0), false)
	check("bad.nan", n.advance_to(NAN), false)
	check("bad.epoch", n.restore(original, 1.0), false)
	for key in original:
		var bad := original.duplicate(true)
		bad[key] = null
		check("bad." + key, n.restore(bad, 0.0), false)
	var bad := original.duplicate(true)
	bad.nodes.A.charge_j += 1
	check("bad.energy", n.restore(bad, 0.0), false)
	bad = original.duplicate(true)
	bad.nodes.A.queue.append("record")
	check("bad.redundant", n.restore(bad, 0.0), false)
	bad = original.duplicate(true)
	bad.observations.record.remaining_bits = -1
	check("bad.negative", n.restore(bad, 0.0), false)
	bad = original.duplicate(true)
	bad.nodes.A.track[0].primary = "unknown"
	check("bad.body", n.restore(bad, 0.0), false)
	check("bad.atomic", n.snapshot() == original, true)


func commands() -> void:
	var n := setup()
	var cmd := n.submit("A", "remote", [false, 1.0])
	check("command.sent", cmd.ok, true)
	check("command.in_transit", n.state.commands[cmd.id].status, "in_flight")
	check("command.origin", n.state.commands[cmd.id].path, ["cairn", "A"])
	check("command.no_early", n.state.nodes.A.loads.science.enabled, true)
	var copy := Network.new()
	check("command.restore", copy.restore(disk(n.snapshot()), 0.0), true)
	copy.advance_to(1.0)
	check("command.applied", copy.state.commands[cmd.id].status, "applied")
	check("command.disabled", copy.state.nodes.A.loads.science.enabled, false)
	check("command.demand", copy.inspect("A").demand_w, 80.0)
	check("command.closed", copy.state.pending, [])
	copy.submit("A", "radio", [false, false, true, 6e10, 128000.0, "X"])
	var missed := copy.submit("A", "remote", [true, 20.0])
	check("command.held", copy.state.commands[missed.id].status, "queued")
	copy.advance_to(30.0)
	copy.submit("A", "radio", [true, false, true, 6e10, 128000.0, "X"])
	check("command.expiry", copy.state.commands[missed.id].status, "expired")
	check("command.no_late", copy.state.nodes.A.loads.science.enabled, false)
	check("command.saved", Network.new().restore(disk(copy.snapshot()), 30.0), true)
	var brief := copy.submit("A", "remote", [true, 30.001])
	copy.advance_to(31.0)
	check("command.expired_in_transit", copy.state.commands[brief.id].status, "expired")
	check("command.untouched", copy.state.nodes.A.loads.science.enabled, false)
	check("command.bad_time", copy.submit("A", "remote", [true, 31.0]).ok, false)


func warp_route() -> void:
	var n := Network.new()
	var vehicle := ship(0.75)
	var route := Route.new()
	check("route.begin", route.begin(vehicle, "orra", 0), true)
	check("route.bind", n.register("orbiter", vehicle, route, 0), true)
	var plan: Dictionary = route.state.plan
	var remote := Network.new()
	remote.restore(n.snapshot(), 0.0)
	remote.submit("orbiter", "radio", [true, false, true, 10.0, 100000.0, "X"])
	remote.observe("wait", "orbiter", "Scan")
	check("route.unreachable_wait", remote._next(0.0, plan.arrival_s).end, plan.segments.front().end_s)
	var midpoint: float = plan.departure_s + 0.5 * plan.travel_s
	check("route.travel", n.advance_to(midpoint), true)
	var projected: Dictionary = n.inspect("orbiter").position
	var point := route.position(midpoint, "vela")
	check("route.position_x", projected.x_m, point.x_m, 0.001)
	check("route.position_y", projected.y_m, point.y_m, 0.001)
	check("route.star", projected.body, "star")
	check("route.sun", n.inspect("orbiter").shadow, false)
	var restored := Network.new()
	check("route.mid_restore", restored.restore(disk(n.snapshot()), midpoint), true)
	check("route.arrival", restored.advance_to(plan.arrival_s), true)
	check("route.end", restored.inspect("orbiter").position.body, "orra")
	check("route.archive", Network.new().restore(disk(restored.snapshot()), plan.arrival_s), true)
	var x := setup()
	x.submit("A", "radio", [true, false, true, 10.0, 100000.0, "X"])
	x.observe("far", "A", "Scan")
	check("route.limited_range", x.advance_to(1e12), true)
	check("route.untouched", x.state.nodes.A.queue, ["far"])


func reacquire() -> void:
	var n := setup()
	n.submit("A", "battery", [100.0])
	n.submit("A", "loom", [false])
	n.submit("A", "delay", [false])
	n.observe("record", "A", "Sun", {"size_bytes": 32000})
	n.advance_to(300.0)
	check("dark.one_second", n.state.observations.record.remaining_bits, 128000.0, 1e-5)
	check("dark.interrupted", n.state.observations.record.status, "queued")
	n.advance_to(3600.0)
	check("dark.waiting", n.state.received, [])
	# Reduce loads so sunlight can fill the battery, then restore a larger
	# capacity. The online transmitter resumes at the next visible pass.
	n.submit("A", "battery", [36000.0])
	n.submit("A", "load", ["radio", 10.0, 0, true])
	n.submit("A", "load", ["life", 0.0, 0, false])
	n.submit("A", "load", ["science", 0.0, 0, false])
	n.submit("A", "load", ["command", 0.0, 0, false])
	n.advance_to(10000.0)
	check("dark.return", n.state.received, ["record"])
	check("dark.once", n.state.nodes.A.queue, [])


func atomic_power() -> void:
	var n := setup(PI)
	var settings: Dictionary = n.state.nodes.A.loads.duplicate(true)
	settings.life.watts = -1.0
	var before := n.snapshot()
	check("bundle.invalid", n.submit("A", "power", [240, 1500, settings]).ok, false)
	check("bundle.after_error", n.snapshot() == before, true)
	settings.life.watts = 32.0
	settings.radio.priority = -2
	check("bundle.valid", n.submit("A", "power", [240, 1500, settings]).ok, true)
	settings.radio.priority = 12
	check("bundle.detach", n.state.nodes.A.loads.radio.priority, -2)
	check("bundle.demand", n.inspect("A").demand_w, 107.0)
	check("bundle.solar", n.inspect("A").generation_w, 240.0)
	check("bundle.charge", n.state.nodes.A.charge_j, 1500.0)
	check("bundle.removed", n.state.nodes.A.removed_j, 34500.0)
	check("bundle.replay", Network.new().restore(disk(n.snapshot()), 0), true)


func remote_warp() -> void:
	var n := Network.new()
	var vehicle := ship(0.75)
	var route := Route.new()
	route.begin(vehicle, "orra", 0)
	n.register("A", vehicle, route, 0)
	var plan: Dictionary = route.state.plan
	var start: float = plan.departure_s + 0.1 * plan.travel_s
	n.advance_to(start)
	check("far.occultation", n.inspect("A").link.reason, "Behind Vela")
	check("far.forecast", n.inspect("A").event, "Arc end")
	n.observe("far", "A", "Spectrograph")
	var split := Network.new()
	check("far.restore", split.restore(disk(n.snapshot()), start), true)
	n.advance_to(plan.arrival_s)
	check("far.delivered", n.state.received, ["far"])
	var r: Dictionary = n.state.observations.far
	check("far.delay", r.arrival_s > r.sent_s + 1, true)
	check("far.transport", r.path, ["A", "loom", "cairn"])
	check("far.enter", r.sent_s > start, true)
	split.advance_to(r.sent_s - 7.0)
	check("far.interrupted", split.state.observations.far.status, "queued")
	check("far.part", split.state.observations.far.remaining_bits < 524288.0, true)
	split.advance_to(r.sent_s - 0.1)
	check("far.progress", split.state.observations.far.status, "sending")
	check("far.final_bits", split.state.observations.far.remaining_bits, 6400.0, 0.1)
	split.advance_to(plan.arrival_s)
	check("far.partition", split.state.observations.far.received_s, r.received_s, 1e-6)
	n.submit("A", "radio", [true, false, true, 10.0, 100000.0, "X"])
	n.observe("stay", "A", "Scan")
	check("far.limited_range", n.advance_to(1e12), true)
	check("far.held", n.state.nodes.A.queue, ["stay"])


func archives() -> void:
	var n := Network.new()
	n.register("received", ship(0.0), null, 0)
	n.observe("log", "received", "Probe", {"site": "Skein • Salt Ward", "technique": ["pulse", 10]})
	var cmd := n.submit("received", "remote", [false, 0.5])
	var before := n.snapshot()
	check("archive.open", Network.new().restore(disk(before), 0.0), true)
	var bad := before.duplicate(true)
	bad.nodes.received.queue.clear()
	bad.received.append("log")
	check("archive.distinct_queues", n.restore(bad, 0.0), false)
	bad = before.duplicate(true)
	bad.commands[cmd.id].path = ["cairn", "nonexistent", "received"]
	check("archive.uplink_ghost", n.restore(bad, 0.0), false)
	bad = before.duplicate(true)
	bad.commands[cmd.id].path = ["cairn", "loom", "loom", "received"]
	check("archive.uplink_loop", n.restore(bad, 0.0), false)
	bad = before.duplicate(true)
	bad.hubs.cairn.loads = {}
	check("archive.fake_power", n.restore(bad, 0.0), false)
	bad = before.duplicate(true)
	bad.observations.log.status = "sending"
	check("archive.ghost_sender", n.restore(bad, 0.0), false)
	bad = before.duplicate(true)
	bad.nodes.received.track[0].primary = []
	check("archive.track_type", n.restore(bad, 0.0), false)
	check("archive.atomic", n.snapshot() == before, true)
	var reloaded := Network.new()
	bad = before.duplicate(true)
	bad.next_id = 1
	reloaded.restore(bad, 0.0)
	var other := reloaded.submit("received", "remote", [true, 2.0])
	check("archive.preserve_uplink", cmd.id != other.id, true)
	check("archive.unique_command", reloaded.state.commands.size(), 2)
