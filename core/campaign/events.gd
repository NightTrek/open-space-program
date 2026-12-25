extends "res://core/campaign/ledger.gd"
## Consume committed fleet events and physical port receipts. A time jump
## can span an arrival and a deadline. Use event times, not the end of the jump.

const EVENT_TOPICS := {
	"Orbit": "orbit", "Landed": "home", "Orra • Parking": "orra",
	"Berth at Loom": "loom", "Pod at Brine Cut": "skein",
}

var next_alarm_s := INF


func _alarms() -> void:
	next_alarm_s = INF
	for order in state.orders.values():
		if order.status == "building":
			next_alarm_s = minf(next_alarm_s, order.ready_s)
	for job in state.jobs.values():
		if job.status == "open" and job.deadline_s >= 0.0:
			next_alarm_s = minf(next_alarm_s, job.deadline_s)


func _until(epoch_s: float) -> void:
	if next_alarm_s > epoch_s:
		return
	var due := []
	for order in state.orders.values():
		if order.status == "building" and order.ready_s <= epoch_s:
			due.append({"id": order.id, "when": order.ready_s})
	for job in state.jobs.values():
		# Inclusive deadline. Evidence posted at exactly this epoch wins.
		if job.status == "open" and job.deadline_s >= 0.0 and job.deadline_s < epoch_s:
			due.append({"id": job.id, "when": job.deadline_s})
	due.sort_custom(func(a, b): return a.when < b.when if a.when != b.when else a.id < b.id)
	for item in due:
		if state.orders.has(item.id):
			var order: Dictionary = state.orders[item.id]
			order.status = "ready"
			_note(item.when, "ready", item.id, "Ready • " + order.design.name, 0)
		else:
			_close(state.jobs[item.id], "expired", item.when, "Deadline passed before matching evidence.")
	_alarms()


static func _earlier(a: Dictionary, b: Dictionary) -> bool:
	if a.epoch_s != b.epoch_s:
		return a.epoch_s < b.epoch_s
	if a.origin != b.origin:
		return a.origin < b.origin
	return a.seq < b.seq


func _sources(world, logs: int, revision: int) -> Array:
	var events := []
	var arrivals := {}
	for j in range(state.log_count, logs):
		var row: Dictionary = world.logbook[j]
		if row.event in ["Locked", "Orra • Parking"]:
			var destination := "loom" if row.event == "Locked" else "orra"
			arrivals[Terms.tag(int(row.ship)) + "/" + destination] = {"log": j + 1, "time": float(row.time)}
			continue
		if row.event not in ["Orbit", "Landed", "Crashed", "Ready on deck"] \
				and not row.event.begins_with("Lander fitted"):
			continue
		events.append({"origin": "flight", "seq": j, "id": "log/%d" % (j + 1),
			"ship": int(row.ship), "event": row.event, "epoch_s": float(row.time)})
	if state.revision < revision:
		for item in world.exchange.state.receipts.values():
			if item.revision <= state.revision or item.revision > revision or item.kind != "locate":
				continue
			var args: Array = world.exchange.request(item.id)[1]
			if not args[0].begins_with("flight-") or args[1] not in ["loom", "skein", "orra"]:
				continue
			var i := int(args[0].trim_prefix("flight-")) - 1
			if i < 0 or i >= world.ships.size() or Terms.tag(i) != args[0]:
				continue
			var event := {"origin": "port", "seq": item.revision, "id": "port/" + item.id,
				"ship": i, "event": "Pod at Brine Cut", "epoch_s": float(item.time_s)}
			if args[1] == "skein":
				if world.sorties[i].initial_dry_kg <= 0.0:
					continue
			else:
				# Use the solver's actual arrival, even when a long jump posts
				# the physical location at a much later market epoch.
				var key: String = args[0] + "/" + args[1]
				if not arrivals.has(key):
					continue
				event.event = "Berth at Loom" if args[1] == "loom" else "Orra • Parking"
				event.epoch_s = arrivals[key].time
				event["log"] = arrivals[key].log
				arrivals.erase(key)
			events.append(event)
	events.sort_custom(_earlier)
	return events


func _proof(world, entry: Dictionary) -> bool:
	var tag := Terms.tag(entry.ship)
	var time: float = entry.epoch_s
	if entry.event == "Ready on deck":
		var bind: Dictionary = world.exchange.state.receipts.get("bind/" + tag, {})
		if bind.is_empty() or bind.time_s != floori(time):
			return false
		return _register(world, entry.ship, time, false).ok
	if entry.event.begins_with("Lander fitted"):
		return _provision(world, entry.ship, time)
	if not state.assets.has(tag):
		return true
	var asset: Dictionary = state.assets[tag]
	if state.milestones.has(entry.id):
		return false
	var topic: String = EVENT_TOPICS.get(entry.event, "")
	if topic == "orbit":
		# Maneuvers can enter an orbit more than once. Qualify the initial
		# insertion and keep that evidence until the next real touchdown.
		if asset.orbit:
			return true
		if world.ships[entry.ship].state.max_altitude_m < world.ships[entry.ship].ATMOSPHERE_M:
			return false
		asset.orbit = entry.id
		asset.landing = ""
	var terminal: bool = entry.event in ["Crashed", "Landed"]
	if terminal:
		asset.landing = entry.id if topic == "home" and not asset.orbit.is_empty() else ""
		if asset.landing:
			entry["after_orbit"] = asset.orbit
		else:
			topic = ""
		asset.orbit = ""
	state.milestones[entry.id] = entry.duplicate(true)
	_note(time, "milestone", entry.id, entry.event, 0, tag, entry)
	for job in state.jobs.values():
		if job.ship != tag or job.status != "open":
			continue
		if topic == job.topic:
			# Market receipts have whole-second resolution. Their revision
			# disambiguates a booking and a later docking in that same second.
			var at := maxf(time, job.accepted_s)
			_close(job, "paid", at, "Verified • " + entry.event, entry)
		elif terminal:
			var why := "Carrier crashed." if entry.event == "Crashed" else "Flight ended before this milestone."
			_close(job, "failed", time, why, entry)
	return true


func _advance(world, epoch: float, logs: int, revision: int) -> bool:
	if epoch < state.clock_s or logs < state.log_count or revision < state.revision:
		return false
	if logs > world.logbook.size() or revision > world.exchange.state.revision or epoch > world.clock_s:
		return false
	if state.started and (logs > state.log_count or revision > state.revision):
		for item in _sources(world, logs, revision):
			if item.epoch_s > epoch:
				return false
			_until(item.epoch_s)
			if not _proof(world, item):
				return false
		_alarms()
	_until(epoch)
	state.clock_s = epoch
	state.log_count = logs
	state.revision = revision
	return true
