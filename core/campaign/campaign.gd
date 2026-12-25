extends "res://core/campaign/events.gd"
## Optional funded rocket operations. Synchronize after committing the fleet
## step. The account cannot issue steering commands or transfer physical goods.

const Exchange = preload("res://core/trade/exchange.gd")
const SCHEMA := "cairn-services/1"

var _steps := []


func _remember(kind: String, args: Array) -> void:
	_steps.append({"epoch_s": state.clock_s, "log_count": state.log_count,
		"revision": state.revision, "kind": kind, "args": args.duplicate(true)})


func sync(world) -> bool:
	if not state.started:
		return true
	var before: int = state.journal.size()
	if not _advance(world, world.clock_s, world.logbook.size(), world.exchange.state.revision):
		return false
	# Quiet frames and coasts need no durable commands.
	if state.journal.size() != before:
		_remember("sync", [_pickup] if _pickup else [])
	return true


func _collect(world, id: String) -> Dictionary:
	var order: Dictionary = state.orders.get(id, {})
	if order.is_empty() or order.status != "ready":
		return reject("Wait until this order is ready to collect.")
	# Fleet.add remains the only writer for commissioning and the free pod.
	# Its sync hook may already have consumed this order on return.
	_pickup = id
	var added: bool = world.add(order.design.duplicate(true))
	var updated := added and sync(world)
	_pickup = ""
	if not added:
		return reject("The fleet could not commission this design.")
	if not updated or order.status != "collected":
		return reject("Check the commissioning log.")
	return _ok(id, "Collected " + order.ship + " on the launch deck.")


func submit(world, kind: String, args: Array) -> Dictionary:
	if not sync(world):
		return reject("The service and fleet records disagree.")
	if not state.started:
		if kind != "start":
			return reject("Open a service account first.")
		if not _advance(world, world.clock_s, world.logbook.size(), world.exchange.state.revision):
			return reject("The opening epoch is invalid.")
	if kind == "collect" and args.size() == 1 and args[0] is String:
		return _collect(world, args[0])
	if kind == "order":
		if args.size() != 1:
			return reject("Choose one design.")
		var estimate := Terms.quote(args[0])
		if estimate.is_empty():
			return reject("Prepare a design with a stage in the shipyard.")
		args = [args[0], state.clock_s + estimate.lead_s]
	if kind == "inspect":
		if args.size() != 1 or not _vessel(world, args[0]):
			return reject("Select a returned capsule.")
		var vehicle: Dictionary = world.ships[args[0]].state
		if vehicle.phase != "landed" or world.sorties[args[0]].route.active():
			return reject("Inspection needs a safely landed vessel at Vela.")
		args = [args[0], float(vehicle.impact_mps)]
	var reply := _act(world, kind, args)
	if reply.ok and not reply.duplicate:
		_remember(kind, args)
		_alarms()
	return reply


func inspect(world) -> Dictionary:
	var view := state.duplicate(true)
	view["draft"] = Terms.quote(world.draft)
	view["next_s"] = next_alarm_s if is_finite(next_alarm_s) else -1.0
	view["asset"] = view.assets.get(Terms.tag(world.selected), {})
	view["selected"] = world.selected
	view["inspection"] = {}
	view["enroll_mcr"] = 0
	if world.selected >= 0:
		var s: Dictionary = world.ships[world.selected].state
		if view.asset.is_empty():
			var base: int = Terms.quote(world.plans[world.selected]).instant_mcr
			var extra := Terms.lander(world.sorties[world.selected])
			view.enroll_mcr = base + extra if Terms.fits(base, extra) else -1
		elif s.phase == "landed" and view.asset.landing and not view.asset.recovered:
			view.inspection = Terms.inspection(s.impact_mps)
	return view


func snapshot() -> Dictionary:
	# Compare the derived statement in the same representation as a saved
	# flight log. Godot can round a fractional second on its first JSON
	# round trip. Monetary amounts have already become exact decimal strings.
	var statement: Array = Exchange._wire(state.journal, true)
	return {"schema": SCHEMA, "steps": Exchange._wire(_steps, true),
		"ledger": JSON.parse_string(JSON.stringify(statement, "", true, true))}


# Never trust a balance, a forecast, or a cached mission state. Replay the
# operator's actions against the already validated logs, using the original
# cutoffs. Data earned after a booking cannot be backdated by an old save.
func restore(data: Variant, world) -> bool:
	if not data is Dictionary or data.size() != 3 or not data.get("schema") is String or data.schema != SCHEMA:
		return false
	if not data.get("steps") is Array or not data.get("ledger") is Array:
		return false
	var candidate = load("res://core/campaign/campaign.gd").new()
	for encoded in data.steps:
		var row: Variant = Exchange._wire(encoded, false)
		if not row is Dictionary or row.size() != 5 or not row.get("kind") is String or not row.get("args") is Array:
			return false
		if not Terms.number(row.get("epoch_s")) or not row.get("log_count") is int or not row.get("revision") is int:
			return false
		if not candidate._replay(world, row):
			return false
	if not candidate.sync(world) or not candidate._consistent(world):
		return false
	if not Terms.same(candidate.snapshot(), data):
		return false
	state = candidate.state
	_steps = candidate._steps
	next_alarm_s = candidate.next_alarm_s
	return true


func _consistent(world) -> bool:
	for asset in state.assets.values():
		var i: int = asset.index
		if not _vessel(world, i):
			return false
		var original: Array = world.exchange.request("bind/" + asset.tag)
		if original.is_empty() or original[0] != "bind" or original[1][0] != asset.tag \
				or original[1][1] != world.plans[i].cargo_id:
			return false
		if asset.lander == world.sorties[i].route.state.lander.is_empty():
			return false
		var craft: Dictionary = world.ships[i].state
		if asset.recovered and asset.landing == asset.inspection.source and craft.phase == "landed":
			if asset.inspection.impact_mps != craft.impact_mps:
				return false
	return true


func _replay(world, row: Dictionary) -> bool:
	var before: int = state.journal.size()
	if row.kind == "sync" and not row.args.is_empty():
		if row.args.size() != 1 or not row.args[0] is String or not state.orders.has(row.args[0]):
			return false
		_pickup = row.args[0]
		if state.orders[_pickup].status != "ready":
			return false
	if not _advance(world, row.epoch_s, row.log_count, row.revision):
		return false
	if row.kind == "sync":
		if state.journal.size() == before or (_pickup and state.orders[_pickup].status != "collected"):
			return false
	else:
		if state.journal.size() != before:
			return false
		var answer := _act(world, row.kind, row.args)
		if not answer.ok or answer.duplicate:
			return false
		_alarms()
	_remember(row.kind, row.args)
	_pickup = ""
	return true
