extends RefCounted

const UI = preload("res://client/program/palette.gd")
const COLORS := [Color("79f0cf"), Color("65b9f1"), Color("b0a5f8"), Color("ffc071"), Color("e78e8c")]
const PARTS := ["hull_mcr", "engine_mcr", "tank_mcr", "fuel_mcr", "supplies_mcr"]
const LABELS := ["Capsule", "Engines", "Tank shells", "Propellant", "Initial supplies"]


static func bill(view: Control, price: Dictionary, area: Rect2) -> void:
	var x := area.position.x
	for i in PARTS.size():
		var length: float = area.size.x * price[PARTS[i]] / price.standard_mcr
		if length > 0.0:
			view.draw_rect(Rect2(x, area.position.y, length, area.size.y), COLORS[i])
		x += length


static func progress(view: Control, area: Rect2, fraction: float, color: Color) -> void:
	view.draw_style_box(UI.box(Color("1d394f"), 4), area)
	var length := clampf(fraction, 0.0, 1.0) * area.size.x
	if length > 0.0:
		view.draw_style_box(UI.box(color, 4), Rect2(area.position, Vector2(length, area.size.y)))


static func balance(view: Control, area: Rect2, entries: Array) -> void:
	var low := 0
	var high := 0
	for entry in entries:
		low = mini(entry.after_mcr, low)
		high = maxi(entry.after_mcr, high)
	var range_mcr := maxf(1.0, float(high) - float(low))
	var zero := area.position.y + area.size.y * float(high) / range_mcr
	view.draw_style_box(UI.box(Color("071929"), 7), area.grow(6.0))
	for i in 5:
		var y := area.position.y + area.size.y * i / 4.0
		view.draw_line(Vector2(area.position.x, y), Vector2(area.end.x, y), UI.EDGE)
	view.draw_dashed_line(Vector2(area.position.x, zero), Vector2(area.end.x, zero), UI.SUB, 1.0, 4.0)
	var path := PackedVector2Array()
	for i in entries.size():
		var x := area.position.x + area.size.x * i / maxf(1.0, entries.size() - 1.0)
		var y := zero - area.size.y * float(entries[i].after_mcr) / range_mcr
		if i:
			path.append(Vector2(x, path[-1].y))
		path.append(Vector2(x, y))
	if path.size() < 2:
		path.append(Vector2(area.end.x, path[0].y))
	var color := UI.SEA if entries.back().after_mcr >= 0 else UI.RED
	view.draw_polyline(path, color, 2.4, true)
	view.draw_circle(path[-1], 4.0, color, true, -1.0, true)


static func compass(view: Control, center: Vector2) -> void:
	for i in 3:
		view.draw_circle(center, 20.0 + i * 18.0, Color("315369"), false, 1.0, true)
	view.draw_circle(center, 12.0, Color("377a84"), true, -1.0, true)
	view.draw_circle(center + Vector2(-4, -3), 7.0, UI.SEA, true, -1.0, true)
	view.draw_arc(center, 38.0, -0.5 * PI, 0.78 * PI, 56, UI.SEA, 2.0, true)
	view.draw_arc(center, 56.0, -1.08 * PI, -0.1 * PI, 56, UI.SUN, 2.0, true)
	view.draw_circle(center + Vector2.from_angle(0.78 * PI) * 38, 4.0, UI.SEA, true, -1.0, true)
	view.draw_circle(center + Vector2.from_angle(-0.1 * PI) * 56, 4.0, UI.SUN, true, -1.0, true)
