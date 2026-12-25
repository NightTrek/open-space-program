extends "res://core/relay/network.gd"
## Connect active physical vehicles to optional radio and power instruments.
## Surface records are measurements. Their transmission never moves a sample.


const FIELD_TICK := preload("res://core/surface/expedition.gd").DT
var survey_count := 0


func refresh(fleet) -> void:
	track_loom(fleet.loom, fleet.clock_s)
	for i in fleet.ships.size():
		var tag: String = fleet.pod_tag(i)
		var ship = fleet.ships[i]
		var route = fleet.sorties[i].route
		if not state.nodes.has(tag):
			register(tag, ship, route, fleet.clock_s)
		else:
			track(tag, ship, route, fleet.clock_s)


func import_fleet(raw: Variant, modern: bool, candidates: Array, epoch: float, site: Dictionary) -> bool:
	# All pre-existing rows retain their historical provenance, including
	# anonymous readings imported from an older fleet at the very same tick.
	survey_count = site.surveys.size()
	if not modern:
		for data in site.surveys:
			if data.has("carrier") or data.has("epoch_s"):
				return false
		return advance_to(epoch)
	if not restore(raw, epoch) or state.nodes.size() != candidates.size():
		return false
	for i in candidates.size():
		if not state.nodes.has("flight-%d" % (i + 1)):
			return false
	var linked := 0
	for i in survey_count:
		var id := "field/" + str(i + 1)
		var data: Dictionary = site.surveys[i]
		var mail: Dictionary = state.observations.get(id, {})
		if not data.has("carrier") and not data.has("epoch_s") and mail.is_empty():
			continue
		if mail.is_empty() or mail.kind != "Terrain survey" or mail.body != "skein":
			return false
		if data.get("carrier") != mail.tag or data.get("epoch_s") != mail.epoch_s:
			return false
		if data.tick * FIELD_TICK > mail.epoch_s + FIELD_TICK:
			return false
		if not Schema.same(mail.details, details(data)):
			return false
		linked += 1
	for id in state.observations:
		if id.begins_with("field/"):
			linked -= 1
	return linked == 0


static func details(data: Dictionary) -> Dictionary:
	return {"site": "Brine Cut", "method": "Surface altimetry", "x": data.x, "z": data.z,
		"height_m": data.height_m, "slope_deg": data.slope_deg}


func receive_surveys(fleet) -> void:
	if not fleet.trip():
		return
	var tag: String = fleet.pod_tag(fleet.selected)
	var source: Dictionary = fleet.trip().state
	var previous := survey_count
	survey_count = fleet.site.surveys.size()
	for i in range(previous, survey_count):
		var id := "field/" + str(i + 1)
		var data: Dictionary = fleet.site.surveys[i]
		if data.tick != source.tick or data.has("carrier"):
			continue
		var report := observe(id, tag, "Terrain survey", details(data))
		if report.ok:
			data.carrier = tag
			data.epoch_s = fleet.clock_s
