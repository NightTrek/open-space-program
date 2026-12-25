extends RefCounted

const Yard = preload("res://core/yard/yard.gd")
const Vehicle = preload("res://core/flight/vehicle.gd")
const Pair = preload("res://core/proximity/controller.gd")
const Planner = preload("res://core/navigation/planner.gd")
const Exchange = preload("res://core/trade/exchange.gd")
const Sortie = preload("res://core/program/sortie.gd")
const Route = Sortie.Route
const Expedition = Sortie.Expedition
const ORIGINAL := "vela-fleet/1"
const PREVIOUS := "vela-fleet/2"
const EXPEDITIONS := "vela-fleet/3"
const AIRLIFT := "vela-fleet/4"
const OPERATIONS := "vela-fleet/5"
const SCHEMA := "vela-fleet/6"
const Campaign = preload("res://core/campaign/campaign.gd")
const Manifest = preload("res://core/program/manifest.gd")
const Research = preload("res://core/research/research.gd")
const Schedule = preload("res://core/service/schedule.gd")
const Airwing = preload("res://core/program/airwing.gd")
const Telemetry = preload("res://core/program/telemetry.gd")
const LOOM := -1

var campaign := Campaign.new()
var crew := Manifest.new()
var research := Research.new()
var services := Schedule.new()
var air := Airwing.new()
var aircraft: Array:
	get: return air.models
var network := Telemetry.new()
var sorties: Array = []
var site: Dictionary = Expedition.new().site_snapshot()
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


func _init() -> void:
	exchange.configure(Airwing.add_ports(Exchange.defaults()))
	network.refresh(self)


func fund(kind: String, args: Array) -> Dictionary:
	return campaign.submit(self, kind, args)


func context() -> Dictionary:
	var layout := Manifest.Context.build(self)
	# Cargo exchange follows the pallet. Hatches follow the landing party.
	# Leaving a container in orbit does not strand a passenger on the ground.
	for i in sorties.size():
		var field = sorties[i].trip
		if field and field.state.phase in ["landed", "eva", "rover"]:
			layout.vessels[pod_tag(i)].port = "skein"
	return layout


func personnel(action: String, person: String, target_tag := "", item := "") -> bool:
	var bays := context()
	if not crew.sync(bays) or not crew.command(action, person, target_tag, bays, item):
		return _reject(crew.reason)
	crew.reconcile(self)
	crew.sync(context())
	notice = ""
	return true


func study(kind: String, args: Array) -> Dictionary:
	network.refresh(self)
	return research.submit(self, kind, args)


func service(action: String, args: Dictionary = {}) -> bool:
	if not services.command(self, action, args):
		return _reject(services.reason)
	notice = ""
	return true


func telemetry(kind: String, args: Array) -> Dictionary:
	if selected < 0:
		return {"ok": false, "reason": "Select a vessel."}
	network.refresh(self)
	if kind == "recharge" and args.is_empty():
		return network.recharge(exchange, pod_tag(selected), port(selected), _instruction("shore/"))
	return network.submit(pod_tag(selected), kind, args)


func receive_surveys() -> void:
	network.receive_surveys(self)
	crew.sync(context())


func create_plane(cargo := "survey", origin := "cairn", destination := "") -> bool:
	return air.create(exchange, clock_s, cargo, origin, destination)


func air_port(i: int) -> String:
	return air.port(i)


func update_air_port(i: int) -> void:
	var tag := Airwing.tag(i)
	var destination := air.port(i)
	if destination != exchange.state.pods[tag].port:
		var result := exchange.locate(_instruction("move/"), tag, destination)
		if not result.ok:
			notice = "Aircraft stores • " + result.reason


func air_operation(kind: String) -> Dictionary:
	var i := air.selected
	if i < 0:
		return Airwing.error("pod")
	var plane := air.active()
	var tag := air.tag(i)
	match kind:
		"jettison":
			return {"ok": plane.command(kind), "reason": plane.reason}
		"recover":
			return air.salvage(exchange)
		"deliver":
			for sale in air.orders(exchange, i):
				if sale.destination == air.port(i):
					return trade("deliver", [sale.id, 0])
			return trade("unload", [tag, 0])
	return Airwing.error("command")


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
	if sorties[index].route.active():
		return sorties[index].port()
	if paired_port(approaches[index], targets[index]):
		return "loom"
	return free_port(ships[index])


func route() -> Route:
	return sorties[selected].route if selected >= 0 else null


func trip() -> Expedition:
	return sorties[selected].trip if selected >= 0 else null


func cargo_kg(index: int) -> float:
	return exchange.cargo_g(pod_tag(index)) * 0.001


func _reject(text: String) -> bool:
	notice = text
	return false


func fit_lander(dry_kg := 600.0, fuel_kg := 640.0) -> bool:
	if not active():
		return _reject("Prepare a carrier on deck first.")
	if dry_kg < Expedition.Schema.HARDWARE_KG:
		return _reject("Include the mass of the pilot, rover and beacon.")
	if not route().fit_lander(active(), dry_kg, fuel_kg):
		return _reject(route().reason)
	sorties[selected].initial_dry_kg = dry_kg
	notice = "Lander fitted"
	note(selected, "%s • %.1f kg" % [notice, route().lander_kg()])
	campaign.sync(self)
	return true


func depart(destination: String, skip_windows := 0) -> bool:
	if not active():
		return _reject("Launch a carrier first.")
	if owner(selected) >= 0:
		return _reject("Leave the docking controller to set a course.")
	if queue().pending():
		return _reject("Disarm or finish the planned maneuvers first.")
	if not route().begin(active(), destination, clock_s, skip_windows):
		return _reject(route().reason)
	notice = "Departure planned for " + destination.capitalize()
	note(selected, notice)
	update_port(selected)
	return true


func cancel_departure() -> bool:
	if not active():
		return _reject("Select a carrier.")
	if not route().cancel(active()):
		return _reject(route().reason)
	notice = "Departure cancelled"
	note(selected, notice)
	update_port(selected)
	return true


func descend(with_freight := true, span_s := 300.0) -> bool:
	if not active():
		return _reject("Select a carrier.")
	var local: Sortie = sorties[selected]
	if not local.descend(active(), with_freight, cargo_kg(selected), span_s):
		return _reject(local.reason)
	notice = "Lander released"
	note(selected, notice)
	update_port(selected)
	return true


func ascend(span_s := 300.0) -> bool:
	if not active():
		return _reject("Select the landing party.")
	var local: Sortie = sorties[selected]
	if not local.ascend(active(), site, cargo_kg(selected), span_s):
		return _reject(local.reason)
	notice = "Ascent to carrier"
	note(selected, notice)
	update_port(selected)
	return true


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
	if route().active() or (other != LOOM and sorties[other].route.active()):
		return _reject("Use local docking when both ships are orbiting Vela.")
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


func _trade_tag(kind: String, args: Array) -> String:
	if not Exchange._valid_args(kind, args):
		return ""
	match kind:
		"load":
			return args[1]
		"deliver":
			return exchange.state.contracts.get(args[0], {}).get("tag", "")
		"refill", "unload":
			return args[0]
	return ""


func _cargo_changed(i: int) -> void:
	var physical: Dictionary = ships[i].state
	var local: Sortie = sorties[i]
	var cargo := cargo_kg(i)
	local.handover(cargo)
	var payload := local.payload_kg(cargo)
	var change: float = payload - physical.design.payload_kg
	if change == 0.0:
		return
	if maneuvers[i].pending():
		maneuvers[i].cancel(ships[i])
		note(i, "Mass changed • Plan cancelled")
	physical.design.payload_kg = payload
	physical.mass_kg += change
	ships[i].restore(physical)
	note(i, "Freight   %+.3f kg" % change)


func trade(kind: String, args: Array) -> Dictionary:
	# Commissioning and physical transfers between locations belong to flight.
	if kind in ["bind", "locate", "lose", "shore"]:
		return {"ok": false, "reason": "fleet_command"}
	# Check the actual carrier before settlement. An unrelated trade must not
	# rewrite a remote vehicle's inertial mass midway through a transfer.
	var tag := _trade_tag(kind, args)
	var i := -1
	var airborne := tag.begins_with("air-")
	if exchange.state.pods.has(tag):
		var pod: Dictionary = exchange.state.pods[tag]
		if airborne:
			i = tag.trim_prefix("air-").to_int() - 1
			if i < 0 or i >= aircraft.size() or tag != Airwing.tag(i) or pod.lost or pod.port != air_port(i):
				return Airwing.error("location")
		else:
			i = tag.trim_prefix("flight-").to_int() - 1
			if i < 0 or i >= ships.size() or tag != pod_tag(i) or pod.lost or pod.port != port(i):
				return Airwing.error("location")
	var receipt := exchange.submit(_instruction("order/"), kind, args)
	if not receipt.ok:
		return receipt
	if i >= 0:
		if airborne:
			air.handover(i, exchange)
		else:
			_cargo_changed(i)
		_update_station_mass()
	campaign.sync(self)
	return receipt


func _update_station_mass() -> void:
	var mass := 100000.0 + exchange.port_mass_g("loom") * 0.001 + crew.supported_kg("loom")
	if loom.state.mass_kg != mass:
		loom.state.design.payload_kg = mass
		loom.state.mass_kg = mass
		loom.restore(loom.state)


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


func forecast_issue() -> String:
	if not active():
		return "Select a vessel."
	var index: int = targets[selected]
	if route().active() or (index != LOOM and sorties[index].route.active()):
		return "Interbody route active. Use Routes to inspect this flight. Local burn previews follow your own ship."
	if index != LOOM and maneuvers[index].pending():
		return "The target has scheduled burns. Local burn previews follow your own ship."
	if owner(index) >= 0:
		return "The target is in a docking operation. Local burn previews follow your own ship."
	return ""


func rendezvous() -> Dictionary:
	var reason := forecast_issue()
	if reason:
		return {"ok": false, "reason": reason}
	return Planner.solve_rendezvous(active(), target())


func schedule(nodes: Array) -> bool:
	if not active() or owner(selected) >= 0 or route().active():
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
	sorties.append(Sortie.new())
	approaches.append(Pair.new())
	maneuvers.append(Planner.new())
	targets.append(LOOM)
	plans.append(design_data.duplicate(true))
	ships.append(craft)
	selected = ships.size() - 1
	network.register(pod_tag(selected), craft, route(), clock_s)
	note(selected, "Ready on deck")
	campaign.sync(self)
	return true


func note(index: int, event: String) -> void:
	logbook.append({"ship": index, "event": event, "time": clock_s})


func command(id: String, value := 0.0) -> bool:
	if active() == null or owner(selected) >= 0 or route().active():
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
	campaign.sync(self)
	return true


func pilot_surface(seconds: float, axes: Vector2, trim: float) -> float:
	var party := trip()
	if not party:
		return 0.0
	if party.state.route == "sample" and axes.is_zero_approx():
		# Let the common clock resolve a race with any background crew.
		advance(seconds)
		return seconds
	var elapsed := party.advance(seconds, axes, trim)
	advance(elapsed, selected)
	return elapsed


func _contests(seconds: float, already_flown: int) -> Dictionary:
	var groups := {}
	var moved := {}
	for i in sorties.size():
		var party: Expedition = sorties[i].trip
		if i == already_flown or not party or party.state.route != "sample":
			continue
		var id: String = party.target().id
		if not site.taken.has(id):
			if not groups.has(id):
				groups[id] = []
			groups[id].append(i)
	for id in groups:
		var team: Array = groups[id]
		if team.size() < 2:
			continue
		# Resolve only competing claims in time order. Staggered fractional
		# ticks matter. An exact tie uses the immutable commissioning order.
		var spent := 0.0
		while spent < seconds and not site.taken.has(id):
			var step := minf(Expedition.DT, seconds - spent)
			for i in team:
				step = minf(step, Expedition.DT - sorties[i].trip.state.remainder_s)
			if step <= 0.0 or spent + step == spent:
				break
			for i in team:
				sorties[i].trip.advance(step)
			spent += step
		for i in team:
			sorties[i].trip.advance(seconds - spent)
			moved[i] = true
	return moved


func advance(seconds: float, surface_flown := -1, aircraft_flown := -1) -> void:
	if not is_finite(seconds) or seconds <= 0.0:
		return
	if not _epoch(clock_s + (seconds - _clock_error)):
		notice = "Time cannot be represented in flight ticks."
		return
	if surface_flown >= 0 or aircraft_flown >= 0 or services.state.routes.is_empty():
		_advance(seconds, surface_flown, aircraft_flown)
		if services.state.routes.is_empty():
			services.state.clock_s = exchange.state.clock_s
		else:
			services.sync(self)
	elif not services.advance(self, seconds, _advance):
		notice = services.reason
	campaign.sync(self)


func _advance(seconds: float, surface_flown := -1, aircraft_flown := -1) -> void:
	# Compensated summation keeps 120 frames at 60 Hz on the same
	# whole-second market deadline as a single two-second time jump.
	var corrected := seconds - _clock_error
	var end := clock_s + corrected
	var carry := (end - clock_s) - corrected
	if not _epoch(end) or end < clock_s:
		notice = "Time cannot be represented in flight ticks."
		return
	for i in ships.size():
		var remote: Route = sorties[i].route
		if remote.active() and not remote.can_advance(ships[i], end):
			notice = remote.reason
			return
	# Install the committed trajectories before crossing any launch windows.
	var fragment_epochs := ships.map(func(ship): return ship.fragment_time() + seconds)
	network.refresh(self)
	if not network.advance_to(end):
		notice = "Power ledger cannot represent the advance."
		return
	air.advance(end - clock_s, aircraft_flown)
	for i in aircraft.size():
		update_air_port(i)
	var traversed := _contests(end - clock_s, surface_flown)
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
		var local: Sortie = sorties[i]
		if local.route.active():
			var pre: String = local.route.state.phase
			var arrival := local.route.state.plan.get("arrival_s", end) as float
			if not local.step(ship, site, clock_s, end, surface_flown == i or traversed.has(i), cargo_kg(i) if local.freight_below else 0.0):
				notice = local.reason
				return
			if pre != local.route.state.phase:
				var next: String = local.route.state.phase
				var now: String = local.route.state.body.capitalize()
				var event := now + " • " + next.capitalize()
				if next == "idle":
					event = "Vela • Orbit restored"
				elif next == "transfer":
					event = "Departure • " + local.route.state.plan.destination.capitalize()
					arrival = local.route.state.plan.departure_s
				pending.append({"ship": i, "event": event, "time": clampf(arrival, clock_s, end), "order": pending.size()})
			update_port(i)
			continue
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
	# Fragments still travel after their carrier lands, docks or changes
	# reference frames. Advance to each vessel's own local target epoch once.
	for i in ships.size():
		ships[i].sync_fragments(fragment_epochs[i])
	# Keep equal-time events in the order emitted by the solver, then ship order.
	pending.sort_custom(func(a, b):
		return a.time < b.time if a.time != b.time else a.order < b.order)
	for record in pending:
		record.erase("order")
		logbook.append(record)
	clock_s = end
	_clock_error = carry
	network.refresh(self)
	crew.sync(context())
	campaign.sync(self)


func snapshot() -> Dictionary:
	crew.sync(context())
	campaign.sync(self)
	var vehicles := []
	for ship in ships:
		vehicles.append(ship.state.duplicate(true))
	return {"schema": SCHEMA, "clock_s": clock_s, "clock_error": _clock_error, "draft": draft.duplicate(true),
		"crew": crew.snapshot(), "research": research.snapshot(), "services": services.snapshot(),
		"campaign": campaign.snapshot(),
		"air": air.snapshot(), "network": network.snapshot(),
		"site": site.duplicate(true), "sorties": sorties.map(func(local): return local.snapshot()),
		"plans": plans.duplicate(true), "selected": selected, "ships": vehicles,
		"logbook": logbook.duplicate(true), "loom": loom.state.duplicate(true),
		"targets": targets.duplicate(), "exchange": exchange.snapshot(),
		"approaches": approaches.map(func(controller): return controller.snapshot()),
		"maneuvers": maneuvers.map(func(plan): return plan.snapshot())}


static func _integer(x: Variant) -> bool:
	return (x is int or x is float) and is_finite(x) and int(x) == x


static func _time(x: Variant) -> bool:
	return (x is int or x is float) and is_finite(x) and x >= 0.0


static func _epoch(x: Variant) -> bool:
	# No world clock can be committed if it would overflow the signed tick
	# counters of the orbiting lab, market and active vehicles.
	return _time(x) and x * float(Vehicle.HZ) < 9223372036854775808.0


func restore(data: Variant) -> bool:
	# Construct all candidate vessels off-line before changing the current fleet.
	if not data is Dictionary or not data.get("schema") is String or data.schema not in [SCHEMA, OPERATIONS, AIRLIFT, EXPEDITIONS, PREVIOUS, ORIGINAL]:
		return false
	if not Yard.valid(data.get("draft")) or not Vehicle.new().configure(data.draft):
		return false
	if not data.get("plans") is Array or not data.get("ships") is Array or not data.get("logbook") is Array:
		return false
	if not _integer(data.get("selected")) or not _epoch(data.get("clock_s")):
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
	var legacy: bool = data.schema == ORIGINAL
	# A broken version tag cannot turn an existing market into a fresh one.
	if legacy:
		for field in ["exchange", "loom", "approaches", "targets", "maneuvers"]:
			if data.has(field):
				return false
	var current: bool = data.schema in [OPERATIONS, SCHEMA]
	if data.schema != SCHEMA and data.has("campaign"):
		return false
	var next_crew := Manifest.new()
	if current:
		if not next_crew.restore(data.get("crew")):
			return false
	elif data.has("crew") or data.has("research") or data.has("services"):
		return false
	var modern: bool = data.schema == AIRLIFT or current
	if not modern and (data.has("air") or data.has("network")):
		return false
	var remote: bool = data.schema == EXPEDITIONS or modern
	if not remote and (data.has("sorties") or data.has("site")):
		return false
	var next_sorties := []
	var next_site := Expedition.new().site_snapshot()
	if remote:
		if not data.get("sorties") is Array or data.sorties.size() != n:
			return false
		if not Expedition.Schema.valid_site(data.get("site")):
			return false
		for observation in data.site.surveys:
			if observation.tick * Expedition.DT > data.clock_s + Expedition.DT:
				return false
		next_site = data.site.duplicate(true)
	var next_market := Exchange.new()
	var next_station = station()
	var next_air := Airwing.new()
	if legacy:
		next_market.configure(Airwing.add_ports(Exchange.defaults()))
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
		var ledger = data.get("exchange")
		if not modern:
			ledger = Airwing.upgrade(ledger)
		if not next_market.restore(ledger) or next_market.state.clock_s != floori(data.clock_s):
			return false
		if not next_market.state.ports.has_all(Airwing.DESTINATIONS.keys()):
			return false
		if modern and not next_air.restore(data.get("air"), next_market, data.clock_s, next_crew):
			return false
		if next_market.state.pods.size() != n + next_air.models.size():
			return false
		if next_station.state.mass_kg != 100000.0 + next_market.port_mass_g("loom") * 0.001 + next_crew.supported_kg("loom"):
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
		# The plan identifies the original manifest. A valid refill may
		# subsequently change both the cargo kind and its mass.
		var commission := next_market.request("bind/" + tag)
		if commission.is_empty() or commission[0] != "bind" or commission[1] != [tag, plan.cargo_id, "cairn", -1]:
			return false
		if next_market.state.pods[tag].lost:
			return false
		var expected: Dictionary = plan.duplicate(true)
		if not ship.restore(data.ships[i].duplicate(true)):
			return false
		var local := Sortie.new()
		next_crew.match_sortie(local, tag)
		var cargo := next_market.cargo_g(tag) * 0.001
		if remote and not local.restore(data.sorties[i], ship, data.clock_s, next_site, cargo):
			return false
		next_sorties.append(local)
		var carried := local.payload_kg(cargo)
		# A round trip through JSON represents integer quantities as floats.
		var payload = data.ships[i].design.get("payload_kg")
		if not _time(payload) or absf(payload - carried) > 1e-8:
			return false
		expected.payload_kg = payload
		if data.ships[i].design != expected:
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
		if local.route.active() and track.pending():
			return false
		next_plans.append(track)
		next_targets.append(int(curs))
		candidates.append(ship)
	# A deposit yields a single physical sample. After leaving the surface it
	# remains assigned to the returning lander, including after a splashdown.
	var samples := {}
	var parked_rovers := 0
	var deployed_beacons := 0
	for line in next_sorties:
		parked_rovers += int(not line.rover_aboard)
		deployed_beacons += int(not line.beacon_aboard)
		for batch in [line.returned, line.trip.state.samples if line.trip else {}]:
			for id in batch:
				if samples.has(id):
					return false
				samples[id] = batch[id]
	if samples.size() != next_site.taken.size() or parked_rovers != next_site.rovers.size() or deployed_beacons != next_site.beacons.size():
		return false
	var next_pairs := []
	var attached := {}
	for i in n:
		var pair_controller := Pair.new()
		var cursor: int = next_targets[i]
		var partner = next_station if cursor == LOOM else candidates[cursor]
		if not legacy and not pair_controller.restore(data.approaches[i], candidates[i], partner):
			return false
		if pair_controller.active:
			if next_sorties[i].route.active() or (cursor != LOOM and next_sorties[cursor].route.active()):
				return false
			if attached.has(i) or attached.has(cursor) or next_plans[i].pending():
				return false
			if cursor != LOOM and next_plans[cursor].pending():
				return false
			attached[i] = true
			attached[cursor] = true
		var destination := "loom" if paired_port(pair_controller, cursor) else free_port(candidates[i])
		if next_sorties[i].route.active():
			destination = next_sorties[i].port()
		if next_market.state.pods[pod_tag(i)].port != destination:
			return false
		next_pairs.append(pair_controller)
	for record in data.logbook:
		if not record is Dictionary or not _integer(record.get("ship")) or not _time(record.get("time")):
			return false
		if record.ship < 0 or record.ship >= n or record.time > data.clock_s or not record.get("event") is String:
			return false
	var next_network := Telemetry.new()
	if not next_network.import_fleet(data.get("network"), modern, candidates, data.clock_s, next_site):
		return false
	if not next_network.balanced(next_market):
		return false
	# Validate against a separate host with the candidate clocks, hatches,
	# joints and agreements. No partial roster or timetable escapes on failure.
	var stage = get_script().new()
	stage.ships = candidates
	stage.plans = data.plans.duplicate(true)
	stage.selected = int(data.selected)
	stage.approaches = next_pairs
	stage.targets = next_targets
	stage.air = next_air
	stage.clock_s = data.clock_s
	stage.exchange = next_market
	stage.sorties = next_sorties
	stage.site = next_site
	stage.loom = next_station
	stage.network = next_network
	if current:
		if not next_crew.restore(data.crew, stage.context()):
			return false
		if not stage.services.restore(data.get("services"), stage):
			return false
		if not stage.research.restore(data.get("research"), next_network, next_site, next_sorties, candidates, data.clock_s):
			return false
	else:
		if not next_crew.sync(stage.context()) or not stage.services.sync(stage):
			return false
	if data.schema == SCHEMA and not stage.campaign.restore(data.get("campaign"), {
			"clock_s": data.clock_s, "ships": candidates, "plans": data.plans,
			"sorties": next_sorties, "logbook": data.logbook, "exchange": next_market}):
		return false
	campaign = stage.campaign
	crew = next_crew
	services = stage.services
	research = stage.research
	air = next_air
	network = next_network
	site = next_site
	sorties = next_sorties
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
	network.refresh(self)
	return true
