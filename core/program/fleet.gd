extends RefCounted

const Yard = preload("res://core/yard/yard.gd")
const Vehicle = preload("res://core/flight/vehicle.gd")
const SCHEMA := "vela-fleet/1"

var draft: Dictionary = Yard.default_design()
var ships: Array = []
var plans: Array = []
var selected := -1
var clock_s := 0.0
var logbook: Array = []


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
	plans.append(design_data.duplicate(true))
	ships.append(craft)
	selected = ships.size() - 1
	note(selected, "Ready on deck")
	return true


func note(index: int, event: String) -> void:
	logbook.append({"ship": index, "event": event, "time": clock_s})


func command(id: String, value := 0.0) -> bool:
	if active() == null or not active().command(id, value):
		return false
	note(selected, id.capitalize())
	return true


func advance(seconds: float) -> void:
	if not is_finite(seconds) or seconds <= 0.0:
		return
	var end := clock_s + seconds
	if not is_finite(end):
		return
	var pending := []
	for i in ships.size():
		var ship = ships[i]
		var phase: String = ship.state.phase
		if phase in ["landed", "crashed"] or (phase == "pad" and ship.state.throttle == 0):
			continue
		var epoch: float = clock_s - ship.state.elapsed_s - ship.state.partial_tick / Vehicle.HZ
		ship.advance(seconds, func(event: String, elapsed: float):
			pending.append({"ship": i, "event": event, "time": clampf(epoch + elapsed, clock_s, end), "order": pending.size()}))
	# Keep equal-time events in the order emitted by the solver, then ship order.
	pending.sort_custom(func(a, b):
		return a.time < b.time if a.time != b.time else a.order < b.order)
	for record in pending:
		record.erase("order")
		logbook.append(record)
	clock_s = end


func snapshot() -> Dictionary:
	var vehicles := []
	for ship in ships:
		vehicles.append(ship.state.duplicate(true))
	return {"schema": SCHEMA, "clock_s": clock_s, "draft": draft.duplicate(true),
		"plans": plans.duplicate(true), "selected": selected, "ships": vehicles,
		"logbook": logbook.duplicate(true)}


static func _integer(x: Variant) -> bool:
	return (x is int or x is float) and is_finite(x) and int(x) == x


static func _time(x: Variant) -> bool:
	return (x is int or x is float) and is_finite(x) and x >= 0.0


func restore(data: Variant) -> bool:
	# Construct all candidate vessels off-line before changing the current fleet.
	if not data is Dictionary or not data.get("schema") is String or data.schema != SCHEMA:
		return false
	if not Yard.valid(data.get("draft")) or not Vehicle.new().configure(data.draft):
		return false
	if not data.get("plans") is Array or not data.get("ships") is Array or not data.get("logbook") is Array:
		return false
	if not _integer(data.get("selected")) or not _time(data.get("clock_s")):
		return false
	var n: int = data.ships.size()
	if data.plans.size() != n or data.selected >= n or data.selected < (-1 if n == 0 else 0):
		return false
	var candidates := []
	for i in n:
		var plan = data.plans[i]
		if not Yard.valid(plan) or plan.stages.is_empty() or not data.ships[i] is Dictionary:
			return false
		var ship := Vehicle.new()
		if not data.ships[i].get("design") is Dictionary or data.ships[i].design != plan:
			return false
		if not ship.restore(data.ships[i].duplicate(true)):
			return false
		# Allow drift below one tick from conversion of the floating world clock.
		if ship.state.elapsed_s - data.clock_s >= Vehicle.DT:
			return false
		candidates.append(ship)
	for record in data.logbook:
		if not record is Dictionary or not _integer(record.get("ship")) or not _time(record.get("time")):
			return false
		if record.ship < 0 or record.ship >= n or record.time > data.clock_s or not record.get("event") is String:
			return false
	ships = candidates
	plans = data.plans.duplicate(true)
	draft = data.draft.duplicate(true)
	clock_s = data.clock_s
	selected = int(data.selected)
	logbook = data.logbook.duplicate(true)
	return true
