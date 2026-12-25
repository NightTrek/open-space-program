extends RefCounted

const Yard = preload("res://core/yard/yard.gd")
const Vehicle = preload("res://core/flight/vehicle.gd")
const Pair = preload("res://core/proximity/controller.gd")
const Planner = preload("res://core/navigation/planner.gd")
const Exchange = preload("res://core/trade/exchange.gd")
const PREVIOUS := "vela-fleet/1"
const SCHEMA := "vela-fleet/2"
const LOOM := -1

var approaches: Array = []
var notice := ""
var maneuvers: Array = []
var targets: Array = []
var exchange := Exchange.new()
var loom := station()

var draft: Dictionary = Yard.default_design()
var ships: Array = []
var plans: Array = []
var selected := -1
var clock_s := 0.0
var _clock_error := 0.0
var logbook: Array = []


static func station() -> Vehicle:
	var body := Vehicle.new()
	body.configure({"name": "Loom", "station_id": "loom", "stages": [], "payload_kg": 100000.0})
	var state := body.state.duplicate(true)
	state.phase = "orbit"
	state.altitude_m = 200000.0
	state.max_altitude_m = state.altitude_m
	state.angle_rad = 0.75
	state.horizontal_mps = sqrt(Vehicle.MU / (Vehicle.RADIUS + state.altitude_m))
	body.restore(state)
	return body


static func pod_tag(index: int) -> String:
	return "flight-%d" % (index + 1)


static func free_port(ship) -> String:
	return "cairn" if ship.state.phase in ["pad", "landed", "crashed"] else ""


static func paired_port(controller, target_id: int) -> bool:
	return target_id == LOOM and controller.active and controller.state.locked


func port(index: int) -> String:
	if paired_port(approaches[index], targets[index]):
		return "loom"
	return free_port(ships[index])


func pair():
	return approaches[selected] if selected >= 0 else null


func owner(index: int) -> int:
	for i in approaches.size():
		if approaches[i].active and (index == i or targets[i] == index):
			return i
	return -1


func begin_approach(guided := true) -> bool:
	notice = ""
	if not active():
		return false
	var other: int = targets[selected]
	if owner(selected) >= 0 or owner(other) >= 0:
		notice = "Port already engaged"
		return false
	if other >= 0 and maneuvers[other].pending():
		notice = "Target has scheduled burns"
		return false
	if not pair().begin(active(), target(), guided):
		notice = pair().reason
		return false
	cancel_plan()
	note(selected, "Final approach   /   " + target_name())
	return true


func proximity_command(id: String, value := 0.0, lateral := 0.0) -> bool:
	if not active() or not pair().active:
		return false
	if not pair().command(active(), target(), id, value, lateral):
		notice = pair().reason
		return false
	notice = ""
	update_port(selected)
	note(selected, "Port   /   " + id.capitalize())
	return true


func _instruction(prefix: String) -> String:
	# A replayed command may predate the current name generator.
	var number: int = exchange.state.revision
	while exchange.state.receipts.has(prefix + str(number)):
		number += 1
	return prefix + str(number)


func update_port(index: int) -> void:
	var tag := pod_tag(index)
	var destination := port(index)
	if destination != exchange.state.pods[tag].port:
		var moved := exchange.locate(_instruction("move/"), tag, destination)
		if not moved.ok:
			notice = "Cargo transfer pending • " + moved.reason


func trade(kind: String, args: Array) -> Dictionary:
	# Commissioning and physical transfers between locations belong to flight.
	if kind in ["bind", "locate", "lose"]:
		return {"ok": false, "reason": "fleet_command"}
	if kind in ["load", "deliver", "refill", "unload"]:
		for i in ships.size():
			var pod: Dictionary = exchange.state.pods[pod_tag(i)]
			if pod.lost or pod.port != port(i):
				return {"ok": false, "reason": "location"}
	var receipt := exchange.submit(_instruction("order/"), kind, args)
	if not receipt.ok:
		return receipt
	if kind in ["load", "deliver", "refill", "unload"]:
		for i in ships.size():
			var tag := pod_tag(i)
			var physical: Dictionary = ships[i].state
			var payload: float = Yard.POD_KG + exchange.cargo_g(tag) * 0.001
			var change: float = payload - physical.design.payload_kg
			if change == 0.0:
				continue
			if maneuvers[i].pending():
				maneuvers[i].cancel(ships[i])
				note(i, "Mass changed • Plan cancelled")
			physical.design.payload_kg = payload
			physical.mass_kg += change
			ships[i].restore(physical)
			note(i, "Freight   %+.3f kg" % change)
		# Freight in Loom's warehouse is part of the target's inertial mass.
		var mass := 100000.0 + exchange.port_mass_g("loom") * 0.001
		if loom.state.mass_kg != mass:
			loom.state.design.payload_kg = mass
			loom.state.mass_kg = mass
			loom.restore(loom.state)
	return receipt


func queue():
	return maneuvers[selected] if selected >= 0 else null


func target():
	if not active():
		return null
	var index: int = targets[selected]
	return loom if index == LOOM else ships[index]


func target_name() -> String:
	if selected == -1 or targets[selected] == LOOM:
		return "Loom   /   Station"
	var idx: int = targets[selected]
	return "%02d   /   %s" % [idx + 1, plans[idx].name]


func select_target(index: int) -> bool:
	if not active() or owner(selected) >= 0 or index == selected or index < LOOM or index >= ships.size():
		return false
	targets[selected] = index
	return true


func relative() -> Dictionary:
	return Planner.relative(active(), target())


func rendezvous() -> Dictionary:
	return Planner.solve_rendezvous(active(), target())


func schedule(nodes: Array) -> bool:
	if not active() or owner(selected) >= 0:
		return false
	if not queue().set_plan(active(), nodes):
		return false
	note(selected, "%d maneuvers planned" % nodes.size())
	return true


func cancel_plan() -> void:
	if active() and queue().pending():
		queue().cancel(active())
		note(selected, "Plan cancelled")


func active():
	return ships[selected] if selected >= 0 else null


func design() -> Dictionary:
	return plans[selected] if selected >= 0 else draft


func add(design_data: Dictionary) -> bool:
	if not Yard.valid(design_data) or design_data.stages.is_empty():
		return false
	var craft := Vehicle.new()
	if not craft.configure(design_data.duplicate(true)):
		return false
	if not exchange.bind(pod_tag(ships.size()), design_data.cargo_id).ok:
		return false
	approaches.append(Pair.new())
	maneuvers.append(Planner.new())
	targets.append(LOOM)
	plans.append(design_data.duplicate(true))
	ships.append(craft)
	selected = ships.size() - 1
	note(selected, "Ready on deck")
	return true


func note(index: int, event: String) -> void:
	logbook.append({"ship": index, "event": event, "time": clock_s})


func command(id: String, value := 0.0) -> bool:
	if active() == null or owner(selected) >= 0:
		return false
	if queue().pending() and id != "target":
		var probe = Planner.clone_ship(active())
		if not probe or not probe.command(id, value):
			return false
		cancel_plan()
	if not active().command(id, value):
		return false
	update_port(selected)
	note(selected, id.capitalize())
	return true


func advance(seconds: float) -> void:
	if not is_finite(seconds) or seconds <= 0.0:
		return
	# Compensated summation keeps 120 frames at 60 Hz on the same
	# whole-second market deadline as a single two-second time jump.
	var corrected := seconds - _clock_error
	var end := clock_s + corrected
	var carry := (end - clock_s) - corrected
	if not is_finite(end) or end < clock_s:
		return
	var attached := {}
	for i in ships.size():
		if approaches[i].active:
			attached[targets[i]] = i
	if not attached.has(LOOM):
		loom.advance(seconds)
	exchange.advance_to(floori(end))
	var pending := []
	for i in ships.size():
		if attached.has(i):
			continue
		var ship = ships[i]
		var phase: String = ship.state.phase
		if phase in ["landed", "crashed"] or (phase == "pad" and ship.state.throttle == 0 and not maneuvers[i].pending()):
			continue
		var epoch: float = clock_s - ship.state.elapsed_s - ship.state.partial_tick / Vehicle.HZ
		var observer := func(event: String, elapsed: float):
			pending.append({"ship": i, "event": event, "time": clampf(epoch + elapsed, clock_s, end), "order": pending.size()})
		if approaches[i].active:
			var partner = loom if targets[i] == LOOM else ships[targets[i]]
			approaches[i].advance(ship, partner, seconds, observer)
			if targets[i] != LOOM:
				update_port(targets[i])
		else:
			maneuvers[i].advance(ship, seconds, observer)
		update_port(i)
	# Keep equal-time events in the order emitted by the solver, then ship order.
	pending.sort_custom(func(a, b):
		return a.time < b.time if a.time != b.time else a.order < b.order)
	for record in pending:
		record.erase("order")
		logbook.append(record)
	clock_s = end
	_clock_error = carry


func snapshot() -> Dictionary:
	var vehicles := []
	for ship in ships:
		vehicles.append(ship.state.duplicate(true))
	return {"schema": SCHEMA, "clock_s": clock_s, "clock_error": _clock_error, "draft": draft.duplicate(true),
		"plans": plans.duplicate(true), "selected": selected, "ships": vehicles,
		"logbook": logbook.duplicate(true), "loom": loom.state.duplicate(true),
		"targets": targets.duplicate(), "exchange": exchange.snapshot(),
		"approaches": approaches.map(func(controller): return controller.snapshot()),
		"maneuvers": maneuvers.map(func(plan): return plan.snapshot())}


static func _integer(x: Variant) -> bool:
	return (x is int or x is float) and is_finite(x) and int(x) == x


static func _time(x: Variant) -> bool:
	return (x is int or x is float) and is_finite(x) and x >= 0.0


func restore(data: Variant) -> bool:
	# Construct all candidate vessels off-line before changing the current fleet.
	if not data is Dictionary or not data.get("schema") is String or data.schema not in [SCHEMA, PREVIOUS]:
		return false
	if not Yard.valid(data.get("draft")) or not Vehicle.new().configure(data.draft):
		return false
	if not data.get("plans") is Array or not data.get("ships") is Array or not data.get("logbook") is Array:
		return false
	if not _integer(data.get("selected")) or not _time(data.get("clock_s")):
		return false
	var carry = data.get("clock_error", 0.0)
	# A single IEEE-754 addition can lose less than one unit in its last place.
	if not (carry is float or carry is int) or not is_finite(carry):
		return false
	if absf(carry) > data.clock_s * 2.220446049250313e-16:
		return false
	var n: int = data.ships.size()
	if data.plans.size() != n or data.selected >= n or data.selected < (-1 if n == 0 else 0):
		return false
	var legacy: bool = data.schema == PREVIOUS
	# A broken version tag cannot turn an existing market into a fresh one.
	if legacy:
		for field in ["exchange", "loom", "approaches", "targets", "maneuvers"]:
			if data.has(field):
				return false
	var next_market := Exchange.new()
	var next_station = station()
	if legacy:
		next_station.advance(data.clock_s)
		next_market.advance_to(floori(data.clock_s))
	else:
		if not data.get("loom") is Dictionary or not data.loom.get("design") is Dictionary:
			return false
		if not data.loom.design.get("name") is String or data.loom.design.name != "Loom" or not data.loom.design.get("stages") is Array:
			return false
		if not data.loom.design.get("station_id") is String or data.loom.design.station_id != "loom":
			return false
		if not data.loom.design.stages.is_empty() or not next_station.restore(data.loom):
			return false
		if next_station.state.phase in Vehicle.TERMINAL or next_station.state.phase == "pad":
			return false
		if absf(next_station.state.elapsed_s - data.clock_s) >= Vehicle.DT:
			return false
		if not next_market.restore(data.get("exchange")) or next_market.state.clock_s != floori(data.clock_s):
			return false
		if next_market.state.pods.size() != n:
			return false
		if next_station.state.mass_kg != 100000.0 + next_market.port_mass_g("loom") * 0.001:
			return false
		for field in ["targets", "maneuvers", "approaches"]:
			if not data.get(field) is Array or data[field].size() != n:
				return false
	var candidates := []
	var next_plans := []
	var next_targets := []
	for i in n:
		var plan = data.plans[i]
		if not Yard.valid(plan) or plan.stages.is_empty() or not data.ships[i] is Dictionary:
			return false
		var ship := Vehicle.new()
		var tag := pod_tag(i)
		if legacy and not next_market.bind(tag, plan.cargo_id).ok:
			return false
		if not next_market.state.pods.has(tag) or not data.ships[i].get("design") is Dictionary:
			return false
		if next_market.state.pods[tag].lost:
			return false
		var expected: Dictionary = plan.duplicate(true)
		var carried := Yard.POD_KG + next_market.cargo_g(tag) * 0.001
		if carried != expected.payload_kg:
			expected.payload_kg = carried
		# A round trip through JSON represents integer quantities as floats.
		var payload = data.ships[i].design.get("payload_kg")
		if not _time(payload) or payload != carried:
			return false
		expected.payload_kg = payload
		if data.ships[i].design != expected:
			return false
		if not ship.restore(data.ships[i].duplicate(true)):
			return false
		# Allow drift below one tick from conversion of the floating world clock.
		if ship.state.elapsed_s - data.clock_s >= Vehicle.DT:
			return false
		var destination := free_port(ship)
		if legacy and destination != "cairn":
			if not next_market.locate("migration/" + tag, tag, destination).ok:
				return false
		var curs = LOOM if legacy else data.targets[i]
		var track := Planner.new()
		if not _integer(curs) or curs < LOOM or curs >= n or curs == i:
			return false
		if not legacy and not track.restore(data.maneuvers[i], ship):
			return false
		next_plans.append(track)
		next_targets.append(int(curs))
		candidates.append(ship)
	var next_pairs := []
	var attached := {}
	for i in n:
		var pair_controller := Pair.new()
		var cursor: int = next_targets[i]
		var partner = next_station if cursor == LOOM else candidates[cursor]
		if not legacy and not pair_controller.restore(data.approaches[i], candidates[i], partner):
			return false
		if pair_controller.active:
			if attached.has(i) or attached.has(cursor) or next_plans[i].pending():
				return false
			if cursor != LOOM and next_plans[cursor].pending():
				return false
			attached[i] = true
			attached[cursor] = true
		var destination := "loom" if paired_port(pair_controller, cursor) else free_port(candidates[i])
		if next_market.state.pods[pod_tag(i)].port != destination:
			return false
		next_pairs.append(pair_controller)
	for record in data.logbook:
		if not record is Dictionary or not _integer(record.get("ship")) or not _time(record.get("time")):
			return false
		if record.ship < 0 or record.ship >= n or record.time > data.clock_s or not record.get("event") is String:
			return false
	approaches = next_pairs
	notice = ""
	loom = next_station
	exchange = next_market
	maneuvers = next_plans
	targets = next_targets
	ships = candidates
	plans = data.plans.duplicate(true)
	draft = data.draft.duplicate(true)
	clock_s = data.clock_s
	_clock_error = carry
	selected = int(data.selected)
	logbook = data.logbook.duplicate(true)
	return true
