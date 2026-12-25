extends RefCounted
## One launch owns the hardware that leaves the pad, including every released
## stage. Selection lives outside this aggregate. Watching a booster never
## stops the payload's guidance program or advances the shared clock twice.
const Craft = preload("res://core/rigid/craft.gd")
const Computer = preload("res://core/autopilot/computer.gd")
const Plan = preload("res://core/drafting/plan.gd")

var blueprint := {}
var epoch_s := 0.0
var bodies: Array = []
var events: Array = []
var pilot := Computer.new()
var reason := ""


func _reject(text: String) -> bool:
	reason = text
	return false


func launch(blueprint_data: Dictionary, epoch: float) -> bool:
	if not bodies.is_empty():
		return _reject("Start a separate flight for a new launch.")
	var plan := Plan.new()
	if not plan.restore(blueprint_data):
		return _reject(plan.reason)
	if plan.selected == 0:
		return _reject("Add hardware before rolling out.")
	var craft := Craft.new()
	if not craft.configure(plan.resolved()):
		return _reject(craft.reason)
	blueprint = plan.snapshot()
	epoch_s = epoch
	bodies.append(craft)
	_record("On runway" if plan.bay == "horizontal" else "On pad", 0.0, 0)
	return true


static func precedes(a: Dictionary, b: Dictionary) -> bool:
	return a.time < b.time if a.time != b.time else a.body < b.body


func _record(kind: String, time: float, body: int) -> void:
	var event := {"body": body, "time": time, "kind": kind}
	# A single step can include events from bodies simulated one after the
	# other. Preserve source order for simultaneous events on a single body.
	if events.is_empty() or not precedes(event, events.back()):
		events.append(event)
	else:
		events.insert(events.bsearch_custom(event, precedes, false), event)


func guide(target_m: float) -> bool:
	if not pilot.engage(bodies[0], target_m):
		return _reject(pilot.reason)
	_record(pilot.status, bodies[0].state.elapsed_s, 0)
	reason = ""
	return true


func _stage(piece: int) -> bool:
	var body: Craft = bodies[piece]
	var event: int = body.state.stage
	if event < 0:
		return _reject("No remaining stage actions.")
	var out: Array = body.stage()
	_record("Stage %d" % event, body.state.elapsed_s, piece)
	for fragment in out:
		fragment.command("secure_on_contact", 1.0)
		_record("Separated", fragment.state.elapsed_s, bodies.size())
		bodies.append(fragment)
	return true


func command(piece: int, id: String, value: float) -> bool:
	var craft: Craft = bodies[piece]
	reason = ""
	if id == "manual" and piece == 0:
		pilot.cancel(craft)
		_record("Manual control", craft.state.elapsed_s, piece)
		return true
	if id == "stage":
		if not _stage(piece):
			return false
	elif not craft.command(id, value):
		return _reject(craft.reason)
	if piece == 0 and pilot.active() and id != "analysis":
		# Only a successful manual control input takes over. The computer's
		# own stage callback bypasses this public command path.
		pilot.cancel()
		_record("Manual control", craft.state.elapsed_s, piece)
	return true


func advance(seconds: float) -> bool:
	var existing := bodies.size()
	var target: float = bodies[0].state.elapsed_s + seconds
	var piece := 0
	while piece < bodies.size():
		var craft: Craft = bodies[piece]
		var observer := _record.bind(piece)
		if piece == 0 and pilot.active():
			if not pilot.advance(craft, seconds, observer, _stage.bind(0)):
				return _reject(pilot.reason)
		else:
			# Released bodies start at their exact separation instant. They
			# receive only the remainder of this step, even during time warp.
			var interval := seconds if piece < existing else maxf(0.0, target - craft.state.elapsed_s)
			if not craft.advance(interval, observer):
				return _reject(craft.reason)
		piece += 1
	reason = ""
	return true


func snapshot() -> Dictionary:
	return {"blueprint": blueprint.duplicate(true), "epoch_s": epoch_s, "pilot": pilot.snapshot(),
		"bodies": bodies.map(func(craft): return craft.snapshot()), "events": events.duplicate(true)}
