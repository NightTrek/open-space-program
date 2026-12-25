extends Control
## One chronological record per flight. Reading the record never advances time.
const UI = preload("res://client/program/palette.gd")
const Yard = preload("res://core/yard/yard.gd")
signal copy_design
signal choose(index: int)
signal navigate(id: String)
var events: Array = []
var fleet
var offset := 0
const ROWS := 10


func _ready() -> void:
	UI.button(self, "Previous", Rect2(52, 124, 52, 40), "←", shift_ship.bind(-1))
	UI.button(self, "Next", Rect2(447, 124, 52, 40), "→", shift_ship.bind(1))
	UI.button(self, "Copy", Rect2(54, 630, 443, 48), "Copy design to shipyard", copy_design.emit)
	UI.button(self, "Resume", Rect2(54, 694, 443, 48), "Flight controls    →", navigate.emit.bind("Flight"), true)
	UI.button(self, "Older", Rect2(941, 694, 129, 48), "←  Earlier", shift_events.bind(-1))
	UI.button(self, "Newer", Rect2(1088, 694, 132, 48), "Later  →", shift_events.bind(1))
	UI.text(self, Rect2(123, 123, 300, 42), "FLIGHT RECORD", 17, UI.SEA)
	UI.text(self, Rect2(578, 126, 400, 40), "Mission events", 26)
	UI.text(self, Rect2(577, 177, 270, 27), "PROGRAM TIME", 14, UI.SUB)
	UI.text(self, Rect2(779, 177, 359, 27), "ACTIVITY", 14, UI.SUB)
	UI.text(self, Rect2(578, 704, 317, 30), "Simulation suspended during review", 15, UI.SUB)


func shift_ship(delta: int) -> void:
	choose.emit(fleet.selected + delta)


func shift_events(direction: int) -> void:
	offset += direction * ROWS
	update_offset()


func update_offset() -> void:
	var last := maxi(0, floori((events.size() - 1) / float(ROWS)) * ROWS)
	offset = clampi(offset, 0, last)
	$Older.disabled = offset == 0
	$Newer.disabled = offset == last
	queue_redraw()


func present(world) -> void:
	fleet = world
	$Previous.disabled = world.selected <= 0
	$Next.disabled = world.selected + 1 >= world.ships.size()
	events = fleet.logbook.filter(func(entry): return entry.ship == fleet.selected)
	offset = events.size()
	update_offset()


func label(x: float, y: float, copy: String, size := 17, color := UI.TEXT, w := -1) -> void:
	draw_string(ThemeDB.fallback_font, Vector2(x, y), copy, HORIZONTAL_ALIGNMENT_LEFT, w, size, color)


func status_text() -> String:
	if fleet.route().active():
		var route = fleet.route()
		return route.state.body.capitalize() + "   •   " + route.state.phase.capitalize()
	var controller: int = fleet.owner(fleet.selected)
	if controller >= 0:
		return fleet.approaches[controller].state.advisory
	return fleet.active().state.advisory


func transferred_kg() -> float:
	# The blueprint stays unchanged when the carrier hands cargo to a station.
	var f: Dictionary = fleet.active().state
	return f.design.payload_kg - fleet.design().payload_kg


func _draw() -> void:
	if not fleet:
		return
	draw_style_box(UI.box(UI.PANEL, 10, UI.EDGE), Rect2(26, 98, 504, 675))
	draw_style_box(UI.box(UI.PANEL, 10, UI.EDGE), Rect2(550, 98, 703, 675))
	var f: Dictionary = fleet.active().state
	var original: Dictionary = Yard.stats(fleet.design())
	label(52, 217, "%02d    /    %s" % [fleet.selected + 1, fleet.design().name], 28, UI.TEXT, 437)
	label(54, 254, status_text(), 16, UI.SUN, 438)
	var data := [
		["Flight time", UI.clock(f.elapsed_s)], ["Maximum altitude", UI.distance(f.max_altitude_m)],
		["Peak dynamic pressure", "%.2f kPa" % (f.peak_pressure_pa / 1000.0)],
		["Contact speed", "%.2f m/s" % f.impact_mps if f.phase in ["landed", "crashed"] else "—"],
		["Launch mass", "%.1f kg" % original.wet_kg], ["Propellant spent", "%.1f kg" % f.burned_kg],
		["Stages released", "%.1f kg" % f.dropped_kg], ["Net transfers", "%+.3f kg" % transferred_kg()],
		["Current mass", "%.1f kg" % f.mass_kg]]
	for i in data.size():
		var y := 298 + i * 34
		label(54, y, data[i][0], 16, UI.SUB)
		draw_string(ThemeDB.fallback_font, Vector2(280, y), data[i][1], HORIZONTAL_ALIGNMENT_RIGHT, 217, 17)
		if i == 3:
			draw_line(Vector2(55, y + 13), Vector2(497, y + 13), UI.EDGE)
	var bar_x := 54.0
	var accounted: float = f.burned_kg + f.dropped_kg + f.mass_kg
	for part in [[f.burned_kg, UI.SUN], [f.dropped_kg, UI.SUB], [f.mass_kg, UI.SEA]]:
		var width: float = part[0] / accounted * 443.0
		draw_rect(Rect2(bar_x, 595, width, 9), part[1])
		bar_x += width
	label(1050, 153, "%d events" % events.size(), 16, UI.SUB)
	for row in mini(ROWS, events.size() - offset):
		var y := 243 + row * 46
		var e: Dictionary = events[row + offset]
		var ms := roundi(e.time * 1000)
		var time := "%s.%03d" % [UI.clock(ms / 1000.0), ms % 1000]
		draw_line(Vector2(578, y - 28), Vector2(1218, y - 28), UI.EDGE)
		label(578, y, time, 17, UI.SUB)
		draw_circle(Vector2(756, y - 6), 4, UI.SUN if e.event == "Crashed" else UI.SEA)
		label(779, y, e.event, 18, UI.TEXT, 437)
