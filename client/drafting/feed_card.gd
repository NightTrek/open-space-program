extends Control
## Compare the same motor in the assembly estimate and at a flight instant.
const Catalog := preload("res://core/parts/catalog.gd")
const UI := preload("res://client/program/palette.gd")


static func names(keys: Array) -> String:
	var labels := PackedStringArray()
	for id in keys:
		labels.append(Catalog.species_name(id))
	return " + ".join(labels)


static func bar(host: Control, rect: Rect2, part: float, total: float, color: Color) -> void:
	var fraction := clampf(part / total, 0.0, 1.0) if total > 0 else 0.0
	for front in [false, true]:
		var gauge := ColorRect.new()
		gauge.position = rect.position
		gauge.size = Vector2(rect.size.x * fraction, rect.size.y) if front else rect.size
		gauge.color = color if front else UI.EDGE
		gauge.mouse_filter = MOUSE_FILTER_IGNORE
		host.add_child(gauge)


func _value(id: String, y: int, title: String, value: String, color := UI.TEXT) -> void:
	UI.text(self, Rect2(0, y, 191, 30), title, 15, UI.SUB)
	var label := UI.text(self, Rect2(193, y, 311, 30), value, 15, color, true)
	label.name = id


func _line(index: int, species: String, data: Dictionary, planned: bool) -> void:
	var y := 84 + 82 * index
	var color := Catalog.species_color(species)
	var after: Dictionary = data.get("after_kg", data.stock_kg)
	var kg: float = after[species] if planned else data.stock_kg[species]
	var total: float = data.stock_kg[species] if planned else data.loaded_kg[species]
	var title := Catalog.species_name(species)
	var role: String = Catalog.PROPELLANTS.get(species, {}).get("role", "")
	if data.separate and role:
		title += "   ·   " + role.capitalize()
	UI.text(self, Rect2(0, y, 292, 27), title, 16, color).name = "Species%d" % index
	var rate: float = data.flow_kg_s.get(species, 0.0)
	var flow := ("%.4f" if rate > 0.0 and rate < 0.1 else "%.2f") % rate
	UI.text(self, Rect2(294, y, 210, 27), flow + " kg/s", 15, UI.TEXT, true).name = "Rate%d" % index
	var copy := "%.2f kg left of %.2f kg" % [kg, total] if planned else "%.2f / %.2f kg" % [kg, total]
	if data.shortages.has(species):
		var fault: Dictionary = data.shortages[species]
		var reason: String = fault.reason + (" " + fault.remedy if planned else "")
		UI.text(self, Rect2(0, y + 26, 504, 25), reason, 14, UI.SUN).name = "Reason%d" % index
	else:
		UI.text(self, Rect2(0, y + 26, 420, 25), copy, 14, UI.SUB).name = "Amount%d" % index
		var fraction := "%.1f%%" % (100.0 * kg / total) if total > 0 else "—"
		UI.text(self, Rect2(419, y + 26, 85, 25), fraction, 14, UI.SUB, true)
	bar(self, Rect2(0, y + 56, 504, 7), kg, total, color)


func present(id: int, info: Dictionary, forecast := {}) -> void:
	size = Vector2(504, 402)
	var planned := not forecast.is_empty()
	var problem := ""
	if not info.enabled:
		problem = "Engine isolated"
	elif info.missing:
		problem = "Needs " + names(info.missing)
	var title := "%s   #%d" % [info.name, id]
	UI.text(self, Rect2(0, 0, 352, 35), title, 20).name = "Title"
	UI.text(self, Rect2(344, 0, 160, 35), "%.2f kN" % (info.thrust_n * 0.001), 19, UI.SEA, true)
	var status := "In use" if info.thrust_n > 0.0 else ("Idle" if info.lit else "Awaiting ignition")
	if planned:
		status = "At first cutoff   ·   %.2f s" % forecast.cutoff_s
	if problem:
		status = problem
	var tint := UI.SUN if problem else UI.SEA
	UI.text(self, Rect2(0, 37, 391, 30), status, 16, tint).name = "Status"
	UI.text(self, Rect2(388, 37, 116, 30), "Stage %d" % info.stage, 14, UI.SUB, true)
	var species: Array = info.mixture.keys()
	for i in species.size():
		_line(i, species[i], info, planned)
	var ratio := PackedStringArray()
	for value in info.mixture.values():
		ratio.append(String.num(value))
	var caption: String = "Separate tanks" if info.separate else Catalog.PROPELLANTS[info.profile].name
	if species.size() > 1:
		caption += "   ·   " + " / ".join(ratio)
	_value("Profile", 247, "Mixture by mass", caption)
	_value("Usable", 282, "If used alone", "%.2f kg available" % info.available_kg)
	if planned:
		var first := names(forecast.limiting) if forecast.limiting else "No flow"
		var caution: bool = info.separate and forecast.limiting.size() == 1
		_value("Limiting", 317, "First depletion", first, UI.SUN if caution else UI.SEA)
	else:
		var first := names(info.limiting)
		var caution: bool = info.separate and info.limiting.size() == 1
		if info.separate and not caution and info.available_kg > 0.0:
			first = "Balanced   ·   " + first
		_value("Limiting", 317, "Limiting supply", first, UI.SUN if caution else UI.SEA)
	var note := "Connected tanks   ·   " + ", ".join(info.tanks.map(func(n): return "#%d" % n))
	if not info.enabled:
		note = "To use this motor, select it in the workshop and click Part isolated in Adjust."
	elif info.missing:
		note = "Both components must reach this motor. If either runs out, flow stops in both lines."
		if not info.separate:
			var fault: Dictionary = info.shortages[info.missing.front()]
			note = fault.reason + (" " + fault.remedy if planned else "")
	elif info.balance:
		var b: Dictionary = info.balance
		note = "This motor alone leaves %.2f kg %s. " % [b.left_kg, Catalog.species_name(b.surplus).to_lower()]
		if planned:
			note += "Add %.2f kg %s to balance the mixture." % [b.add_kg, Catalog.species_name(b.need).to_lower()]
		else:
			note += "Other motors may use the excess."
	elif not info.tanks:
		note = "No matching tanks connected."
	var footer := UI.text(self, Rect2(0, 354, 504, 46), note, 14, UI.SUB)
	footer.name = "Note"
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	footer.tooltip_text = note
