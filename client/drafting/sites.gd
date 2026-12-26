extends RefCounted
## A detached launch-site reading. The workshop session alone owns the
## selected identity. The component catalog owns motor performance curves.
const Catalog = preload("res://core/parts/catalog.gd")
const Review = preload("res://core/drafting/review.gd")
const Angles = preload("res://client/drafting/pad_angles.gd")
const UI = preload("res://client/program/palette.gd")


static func estimate(design: Dictionary, site: Dictionary) -> Dictionary:
	if site.is_empty():
		return Review.inspect(design)
	return Review.inspect(design, site.pressure_pa, site.density_kg_m3, site.gravity_mps2)


static func engine(part: Dictionary, site: Dictionary, throttle := 1.0) -> Dictionary:
	if site.is_empty():
		return Catalog.performance(part, Catalog.P0, throttle)
	return Catalog.performance(part, site.pressure_pa, throttle, 0.0, site.density_kg_m3)


static func ratio(reading: Dictionary) -> String:
	return "—" if reading.twr == null else "%.2f" % reading.twr


static func _quantity(value: float, digits: int) -> String:
	if value > 0.0 and value < 10.0 ** (-digits):
		return String.num(value, 9)
	return String.num(value, digits)


static func pressure(site: Dictionary) -> String:
	if site.pressure_pa == 0.0:
		return "0 Pa"
	if site.pressure_pa < 1000.0:
		return _quantity(site.pressure_pa, 3) + " Pa"
	return _quantity(site.pressure_pa * 0.001, 3) + " kPa"


static func gravity(site: Dictionary) -> String:
	return _quantity(site.gravity_mps2, 4) + " m/s²"


static func density(site: Dictionary) -> String:
	return _quantity(site.density_kg_m3, 4) + " kg/m³"


static func identity(site: Dictionary) -> String:
	var key: Dictionary = site.key
	return "%s   /   %s   ·   v%d" % [key.system_id, key.body_id, key.version]


static func description(site: Dictionary) -> String:
	var text := "%s   ·   %s\n%s    /    %s    /    %s" % [
		site.label, identity(site), gravity(site), pressure(site), density(site)]
	return text + "\n" + Angles.summary(site.pad) if site.has("pad") else text


static func card(button: Button, site: Dictionary, stats: Dictionary, current: bool, duplicate_label: bool) -> void:
	var name: String = site.label
	if duplicate_label:
		name += "   ·   " + identity(site)
	var note := "%.1f kN at launch    /    %.0f m/s ideal Δv" % [stats.thrust_n * 0.001, stats.dv_mps]
	var warning: bool = not stats.problems.is_empty()
	if warning:
		note = stats.problems[0]
	var state := "Selected" if current else "Choose   →"
	UI.paint(button, Color("153c41") if current else Color("152f44"))
	UI.text(button, Rect2(17, 7, 361, 29), name, 19, UI.SEA if current else UI.TEXT).name = "Name"
	UI.text(button, Rect2(382, 7, 126, 29), state, 15, UI.SEA, true).name = "State"
	var fields := [
		["Gravity", "Gravity", gravity(site)],
		["Pressure", "Pressure", pressure(site)],
		["Density", "Air density", density(site)],
		["Ratio", "Thrust / weight", ratio(stats)]]
	for i in fields.size():
		var x := 17 + 126 * i
		var field: Array = fields[i]
		UI.text(button, Rect2(x, 39, 121, 21), field[1], 13, UI.SUB)
		UI.text(button, Rect2(x, 60, 121, 25), field[2], 15).name = field[0]
	UI.text(button, Rect2(17, 89, 494, 27), note, 14, UI.SUN if warning else UI.SUB).name = "Note"
	button.tooltip_text = "%s\n%s" % [description(site), note]
	button.accessibility_name = "%s, %s. Thrust to weight %s. %s" % [state, description(site), ratio(stats), note]


## Keep keyboard focus inside the current page. The underlying assembly
## also contains buttons in these directions, including Roll out.
static func focus_order(controls: Array) -> void:
	for i in controls.size():
		var b: Control = controls[i]
		var previous := b.get_path_to(controls[i - 1])
		var next := b.get_path_to(controls[(i + 1) % controls.size()])
		b.focus_previous = previous
		b.focus_next = next
		b.focus_neighbor_top = previous
		b.focus_neighbor_bottom = next
		b.focus_neighbor_left = previous
		b.focus_neighbor_right = next
