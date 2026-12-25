extends RefCounted
## A research journal derived from the campaign's radio and custody ledgers.
## No command can spend credits, move inventory, change guidance or advance time.

const Evidence = preload("res://core/research/evidence.gd")
const Instruments = preload("res://core/research/instruments.gd")
const Papers = preload("res://core/research/papers.gd")
const Values = preload("res://core/storage/values.gd")
const SCHEMA := "cairn-lab/1"

var state := _blank()


static func _blank() -> Dictionary:
	return {"profile": "survey", "journal": [], "recorded": {}, "latest": {},
		"curated": {}, "publications": {}}


static func _error(why: String) -> Dictionary:
	return {"ok": false, "reason": why, "id": ""}


static func _ok(id: String, why: String, duplicate := false) -> Dictionary:
	return {"ok": true, "reason": why, "id": id, "duplicate": duplicate}


static func _key(tag: String, sensor: String, profile: String) -> String:
	return tag + "/" + sensor + "/" + profile


static func _append(book: Dictionary, epoch: float, kind: String, id: String, proof: Dictionary) -> Dictionary:
	var event := {"serial": book.journal.size() + 1, "epoch_s": epoch, "kind": kind,
		"id": id, "proof": proof.duplicate(true)}
	book.journal.append(event)
	match kind:
		"profile":
			book.profile = id
		"record":
			book.recorded[id] = event.proof
			book.latest[_key(proof.tag, proof.details.instrument, book.profile)] = id
		"curate":
			book.curated[id] = event.proof
		"publish":
			# Preserve the sources and citations. On reload recompute derived
			# numbers, such as small variances that JSON can round differently.
			book.publications[id] = event.duplicate(true)
			event.proof.erase("result")
	return event


static func _station(world) -> Dictionary:
	if world.selected < 0 or world.selected >= world.ships.size():
		return {}
	var tag: String = world.pod_tag(world.selected)
	var info: Dictionary = world.network.inspect(tag)
	if info.is_empty():
		return {}
	var science: Dictionary = world.network.state.nodes[tag].loads.science
	return {"tag": tag, "body": info.position.body, "altitude_m": info.position.altitude_m,
		"angle_rad": info.position.angle_rad, "epoch_s": world.clock_s, "sunlit": not info.shadow,
		"online": science.enabled and info.granted.science >= science.watts,
		"link": info.link.ok, "queued": info.queue_size}


func _record(world, sensor: String) -> Dictionary:
	if not Instruments.SENSORS.has(sensor):
		return _error("Select an instrument.")
	var p := _station(world)
	if p.is_empty():
		return _error("Select a carrier first.")
	var key := _key(p.tag, sensor, state.profile)
	if state.latest.has(key):
		var last: Dictionary = state.recorded[state.latest[key]]
		if last.epoch_s == world.clock_s:
			return _ok(last.id, "Already recorded at this time.", true)
	if not p.online:
		return _error("Check the science load and available power in Relay.")
	var detail := Instruments.measure(sensor, state.profile, p)
	if detail.is_empty():
		return _error("The vane measures Cairn from Vela. Try another instrument.")
	var id := "instrument/%d" % (state.recorded.size() + 1)
	if world.network.state.observations.has(id):
		return _error("Instrument and relay histories disagree.")
	var title: String = Instruments.SENSORS[sensor].title
	var result: Dictionary = world.network.observe(id, p.tag, title, detail)
	if not result.ok:
		return _error(result.reason)
	var acquisition := Evidence.acquisition(world.network.state.observations[id])
	_append(state, world.clock_s, "record", id, acquisition)
	return _ok(id, title + " recorded. Advance time to transmit.")


func _shelf(world) -> Dictionary:
	return Evidence.shelf(world.network, world.site, world.sorties, world.ships, state.recorded)


static func _touchdown(world, tag: String) -> Dictionary:
	var craft: Dictionary = world.ships[int(tag.trim_prefix("flight-")) - 1].state
	return {"phase": craft.phase, "tick": craft.tick, "burned_kg": craft.burned_kg,
		"impact_mps": craft.impact_mps}


func _curate(world, id: String, row: Dictionary) -> Dictionary:
	if state.curated.has(id):
		return _ok(id, "Already in the collection.", true)
	if not row.get("available", false):
		return _error("Wait for radio reception or a safe return to Vela.")
	var source: Dictionary = row.source.duplicate(true)
	if source.type == "core":
		source["recovery"] = _touchdown(world, source.tag)
	_append(state, world.clock_s, "curate", id, source)
	return _ok(id, source.title + " curated.")


func submit(world, kind: String, args: Array) -> Dictionary:
	if world.clock_s != world.network.state.clock_s:
		return _error("The ship and lab clocks disagree.")
	if kind == "curate_all" and args.is_empty():
		var shelf := _shelf(world)
		var total := 0
		var last := ""
		for id in shelf:
			if not state.curated.has(id) and shelf[id].available:
				_curate(world, id, shelf[id])
				last = id
				total += 1
		return _ok(last, "Curated %d new records." % total, total == 0)
	if args.size() != 1 or not args[0] is String or args[0].is_empty():
		return _error("Choose one research item.")
	var id: String = args[0]
	match kind:
		"record":
			return _record(world, id)
		"profile":
			if not Instruments.PROFILES.has(id):
				return _error("Select a calibrated profile.")
			if state.profile == id:
				return _ok(id, "Profile is already active.", true)
			_append(state, world.clock_s, kind, id, {})
			return _ok(id, id.capitalize() + " selected.")
		"curate":
			return _curate(world, id, _shelf(world).get(id, {}))
		"publish":
			if state.publications.has(id):
				return _ok(id, "Already published.", true)
			var finding := Papers.evaluate(id, state.curated, state.publications)
			if not finding.ready:
				return _error(finding.reason)
			_append(state, world.clock_s, kind, id, finding)
			return _ok(id, Papers.TOPICS[id].title + " published.")
	return _error("Unknown research action.")


func inspect(world) -> Dictionary:
	var shelf := _shelf(world)
	var waiting := 0
	var fresh := 0
	for id in shelf:
		var row: Dictionary = shelf[id]
		row.curated = state.curated.has(id)
		if row.curated:
			row.status = "Curated"
			row.source = state.curated[id].duplicate(true)
		elif row.available:
			fresh += 1
		else:
			waiting += 1
	var projects := {}
	for id in Papers.TOPICS:
		var done: bool = state.publications.has(id)
		var finding: Dictionary = state.publications[id].proof.duplicate(true) if done else \
			Papers.evaluate(id, state.curated, state.publications)
		finding.published = done
		finding.merge(Papers.TOPICS[id])
		projects[id] = finding
	var model: Dictionary = projects.forecast.result if projects.forecast.published else {}
	return {"station": _station(world), "profile": state.profile, "projects": projects,
		"model": model, "lull": Instruments.next_lull(model, world.clock_s),
		"shelf": shelf, "fresh": fresh, "waiting": waiting,
		"journal": state.journal.duplicate(true), "curated": state.curated.size(),
		"published": state.publications.size()}


func snapshot() -> Dictionary:
	return {"schema": SCHEMA, "journal": state.journal.duplicate(true)}


# Campaign restore validates network, site, sorties and ships before calling
# this layer. Rebuild on a temporary book. No event is resent or paid.
func restore(data: Variant, network, site: Dictionary, sorties: Array, ships: Array, epoch_s: float) -> bool:
	if not data is Dictionary or not data.get("schema") is String or data.schema != SCHEMA \
			or not data.get("journal") is Array or not Values.nonnegative(epoch_s):
		return false
	if network.state.clock_s != epoch_s or sorties.size() != ships.size():
		return false
	var acquisitions := {}
	for id in network.state.observations:
		if id.begins_with("instrument/"):
			var m: Dictionary = network.state.observations[id]
			var profile: Variant = m.details.get("profile")
			if not profile is String or not Evidence.verified(m, profile):
				return false
			acquisitions[id] = Evidence.acquisition(m)
	var shelf := Evidence.shelf(network, site, sorties, ships, acquisitions)
	var candidate := _blank()
	var cursor := 0.0
	for event in data.journal:
		if not event is Dictionary or not Values.number(event.get("epoch_s")) \
				or event.epoch_s < cursor or event.epoch_s > epoch_s:
			return false
		if not event.get("kind") is String or not event.get("id") is String or not event.get("proof") is Dictionary:
			return false
		cursor = event.epoch_s
		var proof: Variant = _rebuild(candidate, event, acquisitions, shelf, ships)
		if not proof is Dictionary:
			return false
		var rebuilt := _append(candidate, cursor, event.kind, event.id, proof)
		if not Values.same(rebuilt, event):
			return false
	if acquisitions.size() != candidate.recorded.size():
		return false
	state = candidate
	return true


static func _rebuild(book: Dictionary, event: Dictionary, acquisitions: Dictionary,
		shelf: Dictionary, ships: Array) -> Variant:
	var id: String = event.id
	match event.kind:
		"profile":
			if Instruments.PROFILES.has(id) and id != book.profile:
				return {}
		"record":
			if id != "instrument/%d" % (book.recorded.size() + 1) or not acquisitions.has(id):
				return null
			var item: Dictionary = acquisitions[id]
			if event.epoch_s != item.epoch_s or book.profile != item.details.profile:
				return null
			var key := _key(item.tag, item.details.instrument, book.profile)
			if book.latest.has(key) and book.recorded[book.latest[key]].epoch_s == event.epoch_s:
				return null
			return item
		"curate":
			if book.curated.has(id) or not shelf.has(id):
				return null
			var source: Dictionary = shelf[id].source.duplicate(true)
			if source.type == "radio":
				if not shelf[id].available or source.received_s > event.epoch_s:
					return null
				if id.begins_with("instrument/") and not book.recorded.has(id):
					return null
			else:
				# After a subsequent launch the current flight phase can differ.
				var landed: Variant = event.proof.get("recovery")
				var craft: Dictionary = ships[int(source.tag.trim_prefix("flight-")) - 1].state
				if not shelf[id].returned or not _recovered(landed, craft):
					return null
				source["recovery"] = landed
			return source
		"publish":
			if not book.publications.has(id):
				var proof := Papers.evaluate(id, book.curated, book.publications)
				if proof.ready:
					return proof
	return null


static func _recovered(landing: Variant, craft: Dictionary) -> bool:
	if not landing is Dictionary or landing.size() != 4 or not landing.get("phase") is String or landing.phase != "landed":
		return false
	if not Values.integer(landing.get("tick")) or landing.tick < 0 or landing.tick > craft.tick:
		return false
	if not Values.nonnegative(landing.get("burned_kg")) or landing.burned_kg > craft.burned_kg:
		return false
	if not Values.nonnegative(landing.get("impact_mps")):
		return false
	return landing.tick < craft.tick or (landing.burned_kg == craft.burned_kg and landing.impact_mps == craft.impact_mps)
