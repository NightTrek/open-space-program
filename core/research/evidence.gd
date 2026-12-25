extends RefCounted
## Assemble the shelf from authoritative receipts. The shelf itself is
## transient. A curator copies the immutable source data into the journal.
const Values = preload("res://core/storage/values.gd")
const Instruments = preload("res://core/research/instruments.gd")


static func acquisition(obs: Dictionary) -> Dictionary:
	# Radio routing and delivery times can change while a reading is queued.
	var record := {}
	for key in ["id", "tag", "kind", "details", "epoch_s", "body", "angle_rad",
			"altitude_m", "sunlit", "science_w", "size_bytes"]:
		record[key] = obs[key]
	return record.duplicate(true)


static func verified(obs: Dictionary, profile: String) -> bool:
	var sensor: Variant = obs.details.get("instrument")
	if not sensor is String or not Instruments.SENSORS.has(sensor):
		return false
	var detail := Instruments.measure(sensor, profile, obs)
	return obs.kind == Instruments.SENSORS[sensor].title and not detail.is_empty() \
		and obs.size_bytes == detail.size_bytes and Values.same(obs.details, detail)


static func _field(obs: Dictionary, surveys: Array) -> bool:
	var number: String = obs.id.trim_prefix("field/")
	if not number.is_valid_int():
		return false
	var n := int(number)
	if n < 1 or n > surveys.size() or str(n) != number:
		return false
	var row: Dictionary = surveys[n - 1]
	# An anonymous observation from a previous save cannot be credited to
	# whichever craft happens to be visiting this site today.
	if not row.get("carrier") is String or row.carrier != obs.tag:
		return false
	if not Values.nonnegative(row.get("epoch_s")) or row.epoch_s != obs.epoch_s:
		return false
	if obs.body != "skein" or obs.kind != "Terrain survey":
		return false
	var expected := {"site": "Brine Cut", "method": "Surface altimetry"}
	for key in ["x", "z", "height_m", "slope_deg"]:
		if not Values.number(row.get(key)):
			return false
		expected[key] = row[key]
	return Values.same(obs.details, expected)


static func _radio(obs: Dictionary, surveys: Array) -> Dictionary:
	var source := acquisition(obs)
	source.merge({"type": "radio", "sensor": "signal", "title": obs.kind,
		"value": obs.altitude_m, "sigma": 0.0, "unit": "m", "received_s": obs.received_s,
		"path": obs.path.duplicate(), "sent_s": obs.sent_s})
	if obs.id.begins_with("instrument/"):
		for key in ["unit", "sigma", "value"]:
			source[key] = obs.details[key]
		source.sensor = obs.details.instrument
	elif obs.id.begins_with("field/"):
		if not _field(obs, surveys):
			return {}
		source.sensor = "terrain"
		source.value = obs.details.height_m
	return source


static func _core(tag: String, deposit: String, kg: float) -> Dictionary:
	return {"type": "core", "sensor": "core", "title": deposit.capitalize() + " core",
		"id": "core/" + tag + "/" + deposit, "tag": tag, "body": "skein",
		"details": {"site": "Brine Cut", "deposit": deposit, "method": "Sample return"},
		"value": kg, "unit": "kg", "sigma": 0.0}


static func _add_cores(shelf: Dictionary, site: Dictionary, sorties: Array, ships: Array) -> void:
	var owners := {}
	for i in sorties.size():
		var sortie = sorties[i]
		var landed: bool = ships[i].state.phase == "landed" and not sortie.route.active()
		var tag := "flight-%d" % (i + 1)
		var cargo := [sortie.returned]
		if sortie.trip:
			cargo.append(sortie.trip.state.samples)
		for j in cargo.size():
			var keys: Array = cargo[j].keys()
			keys.sort()
			for deposit in keys:
				if owners.has(deposit):
					# Reject both claimants if custody is ambiguous.
					shelf.erase(owners[deposit])
					continue
				var kg: float = cargo[j][deposit]
				if kg <= 0.0 or site.taken.get(deposit) != kg:
					continue
				var item := _core(tag, deposit, kg)
				owners[deposit] = item.id
				var available := j == 0 and landed
				shelf[item.id] = {"source": item, "available": available, "returned": j == 0,
					"status": "Recovered" if available else ("In the field" if j else "Return to Vela")}


static func shelf(network, site: Dictionary, sorties: Array, ships: Array, recorded: Dictionary) -> Dictionary:
	var shelf_data := {}
	_add_cores(shelf_data, site, sorties, ships)
	var observations: Dictionary = network.state.observations
	var received := {}
	for id in network.state.received:
		received[id] = true
	var ids: Array = observations.keys()
	ids.sort_custom(func(a, b):
		if observations[a].epoch_s != observations[b].epoch_s:
			return observations[a].epoch_s < observations[b].epoch_s
		return a.naturalnocasecmp_to(b) < 0 if a.to_lower() != b.to_lower() else a < b)
	for id in ids:
		if id.begins_with("core/"):
			continue
		var m: Dictionary = observations[id]
		if id.begins_with("instrument/") and (not recorded.has(id) or not Values.same(recorded[id], acquisition(m))):
			continue
		var source := _radio(m, site.surveys)
		if not source.is_empty():
			var available: bool = m.status == "received" and received.has(id)
			shelf_data[id] = {"source": source, "available": available, "status": m.status.capitalize()}
	return shelf_data
