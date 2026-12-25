extends RefCounted

const Instruments = preload("res://core/research/instruments.gd")
const Vehicle = preload("res://core/flight/vehicle.gd")
const TOPICS := {
	"forecast": {"title": "Cairn wind clock", "impact": "Predict the next lull with a timing uncertainty."},
	"trial": {"title": "Flight through a lull", "impact": "Compare flight data with the published prediction."},
	"orbit": {"title": "A view from above", "impact": "Document a high pass above Vela or another world."},
	"eclipse": {"title": "In and out of shadow", "impact": "Measure the power difference across an eclipse."},
	"terrain": {"title": "Relief of Brine Cut", "impact": "Map a measured point on the surface of Skein."},
	"core": {"title": "A stone from Skein", "impact": "Identify a returned specimen by mass and deposit."},
	"atlas": {"title": "Brine Cut atlas", "impact": "Combine field observations or compare two cores."},
}


static func _proved(rows: Array, claim: String, result := {}) -> Dictionary:
	return {"ready": true, "ids": rows.map(func(x): return x.id),
		"claim": claim, "result": result, "reason": ""}


static func _need(why: String) -> Dictionary:
	return {"ready": false, "ids": [], "reason": why}


static func _forecast(data: Array) -> Dictionary:
	var wind := data.filter(func(x): return x.sensor == "wind")
	var model := Instruments.fit(wind)
	if model.is_empty():
		return _need("Curate two Vela wind readings at different phases. Try a minute apart.")
	return _proved(wind, "The model predicts a %.2f m/s peak and a lull every %.0f s." % [
		model.amplitude_mps, Instruments.PERIOD_S * 0.5], model)


static func _trial(data: Array, publications: Dictionary) -> Dictionary:
	if not publications.has("forecast"):
		return _need("Publish a wind forecast to make a prediction before the test flight.")
	var paper: Dictionary = publications.forecast
	var model: Dictionary = paper.proof.result
	for row in data:
		if row.sensor != "wind" or row.epoch_s <= paper.epoch_s or row.altitude_m <= 0.0 \
				or row.altitude_m >= Vehicle.ATMOSPHERE_M:
			continue
		var reading := Instruments.predict(model, row.epoch_s)
		var residual: float = row.value - reading.value
		var error := sqrt(row.sigma * row.sigma + reading.sigma * reading.sigma)
		if absf(reading.value) <= reading.sigma and absf(residual) <= error:
			return _proved([row], "At %.1f m, wind differed from the forecast by %.3f m/s." % [
				row.altitude_m, residual], {"forecast": paper.serial, "residual_mps": residual,
				"combined_sigma": error, "altitude_m": row.altitude_m})
	return _need("Record wind while airborne in Vela’s atmosphere during a predicted lull.")


static func _eclipse(data: Array) -> Dictionary:
	var first := {}
	for row in data:
		if row.sensor != "light":
			continue
		if not first.has(row.body):
			first[row.body] = row
			continue
		var previous: Dictionary = first[row.body]
		if previous.sunlit != row.sunlit:
			var change := absf(previous.value - row.value)
			return _proved([previous, row], "Sun and shade differ by %.2f W/m² at %s." % [
				change, row.body.capitalize()], {"change_w_m2": change, "body": row.body})
	return _need("Curate a light reading in shadow and in sunlight at the same body.")


static func evaluate(id: String, curated: Dictionary, publications: Dictionary) -> Dictionary:
	# Use curation order, which the append-only journal reconstructs even
	# when a JSON serializer has reordered the keys of every dictionary.
	var data := curated.values()
	match id:
		"forecast":
			return _forecast(data)
		"trial":
			return _trial(data, publications)
		"orbit":
			for row in data:
				if row.type != "radio":
					continue
				var high: bool = row.body == "vela" and row.altitude_m >= Vehicle.ATMOSPHERE_M
				if high or (row.body in ["skein", "orra"] and row.altitude_m > 0.0):
					return _proved([row], "%s reported %.2f km above %s." % [
						row.tag.capitalize(), row.altitude_m / 1000.0, row.body.capitalize()],
						{"body": row.body, "altitude_m": row.altitude_m})
			return _need("Receive a signal above Vela’s atmosphere or in flight at Skein or Orra.")
		"eclipse":
			return _eclipse(data)
		"terrain":
			for row in data:
				if row.sensor == "terrain":
					return _proved([row], "At (%.1f, %.1f) m the slope measures %.1f°." % [
						row.details.x, row.details.z, row.details.slope_deg], row.details.duplicate())
			return _need("Survey Brine Cut on foot or by rover and receive its field report.")
		"core":
			for row in data:
				if row.type == "core":
					return _proved([row], "%s returned %.2f kg from the %s deposit." % [
						row.tag.capitalize(), row.value, row.details.deposit], {"sample_kg": row.value})
			return _need("Bring a core back from Skein and land the carrier safely on Vela.")
		"atlas":
			var cores := data.filter(func(x): return x.type == "core")
			var field := data.filter(func(x): return x.sensor == "terrain")
			if cores and field:
				return _proved([field[0], cores[0]], "The site record combines a measured slope and a returned core.",
					{"method": "Survey and return", "sample_kg": cores[0].value, "slope_deg": field[0].details.slope_deg})
			if cores.size() >= 2:
				var both: float = cores[0].value + cores[1].value
				return _proved([cores[0], cores[1]], "Two deposits supplied %.2f kg of samples." % both,
					{"method": "Two deposits", "sample_kg": both})
			return _need("Curate a core plus a field report, or two cores from different deposits.")
	return _need("Select a research question.")
