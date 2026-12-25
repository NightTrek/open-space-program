extends Control

const Mission = preload("res://core/mission.gd")
const Checkpoint = preload("res://client/checkpoint.gd")
const INK := Color("ebf6ff")
const MUTED := Color("a6bfd1")
const MINT := Color("78f3cd")
const GOLD := Color("ffbf72")
const LINE := Color("28425a")
const LABELS := ["Load filters", "Burn prograde", "Coast to rendezvous",
	"Match velocity", "Dock at Loom", "Hand over filters", "Fly again"]
const HELP := ["Take on 200 kg at the inner depot.", "Raise the far side of the orbit.",
	"Advance to the high point of the ellipse.", "Circularize at the outer port.",
	"Secure the tug to the receiving berth.", "Transfer custody for 600 credits.",
	"Receipt F01   /   200 kg accepted at Loom."]

var mission = Mission.new()
var slot := "user://freight.json"
var primary: Button
var notice := ""


func _ready() -> void:
	primary = button("Advance", 820, 610, 396, advance, true)
	button("Save", 820, 680, 190, save_game)
	button("Restore", 1026, 680, 190, restore_game)
	refresh()
	primary.grab_focus()


func button(id: String, x: int, y: int, w: int, callback: Callable, accent := false) -> Button:
	var b := Button.new()
	b.name = id
	b.text = id
	b.position = Vector2(x, y)
	b.size = Vector2(w, 52)
	var box := StyleBoxFlat.new()
	box.bg_color = MINT if accent else LINE
	box.set_corner_radius_all(8)
	b.add_theme_stylebox_override("normal", box)
	b.add_theme_color_override("font_color", Color("082238") if accent else INK)
	b.add_theme_font_size_override("font_size", 18)
	b.pressed.connect(callback)
	add_child(b)
	return b


func advance() -> void:
	notice = ""
	if mission.next_action() == "complete":
		mission = Mission.new()
	else:
		var result: String = mission.apply(mission.next_action())
		if result != "ok":
			notice = result
	refresh()


func save_game() -> void:
	notice = "Checkpoint saved" if Checkpoint.save_to(slot, mission) else "Save failed"
	refresh()


func restore_game() -> void:
	var restored = Checkpoint.read_from(slot)
	notice = "No valid save • Flight unchanged"
	if restored:
		mission = restored
		notice = "Checkpoint restored"
	refresh()


func refresh() -> void:
	primary.text = LABELS[mission.journal.size()]
	queue_redraw()


func label_at(x: float, y: float, value: String, size := 17, color := INK) -> void:
	draw_string(ThemeDB.fallback_font, Vector2(x, y), value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _draw() -> void:
	var step: int = mission.journal.size()
	draw_rect(Rect2(0, 0, 1280, 800), Color("081524"))
	draw_rect(Rect2(760, 0, 520, 800), Color("0d2032"))
	label_at(48, 52, "OPEN ORBIT     /     TRAINING    01", 16, MINT)
	label_at(48, 107, "First freight", 42)
	label_at(48, 145, "Cairn depot   →   Loom observatory", 20, MUTED)
	var center := Vector2(382, 450)
	var rng := RandomNumberGenerator.new()
	rng.seed = 34
	for i in 200:
		draw_circle(Vector2(rng.randf_range(24, 736), rng.randf_range(170, 735)), rng.randf_range(0.4, 1.5), MUTED)
	draw_circle(center, 170, Color("173a53"))
	draw_circle(center, 166, Color("112b40"))
	label_at(340, 458, "VELA", 26, MUTED)
	for radius in [195, 260]:
		draw_arc(center, radius, 0, TAU, 200, LINE, 2, true)
	var path := PackedVector2Array()
	for i in 121:
		var angle := PI * i / 120
		path.append(center + Vector2(227.5 * cos(angle) - 32.5, -sqrt(195.0 * 260) * sin(angle)))
	draw_polyline(path, MINT, 3, true)
	var target := center + Vector2.RIGHT.rotated(-mission.plan.lead) * 260
	draw_circle(target if step < 3 else path[-1], 10, GOLD)
	draw_circle(path[0], 7, MUTED)
	draw_circle(path[-1] if step >= 3 else path[0], 15, INK, false, 3, true)
	label_at(495, 492, "Cairn", 17)
	label_at(68, 492, "Arrival", 17)
	label_at(560, 280, "Loom at T+0", 16, GOLD)
	label_at(48, 759, "○  Tug      •  Port       /       Ideal transfer, pre-aligned orbits", 16, MUTED)
	label_at(820, 54, "FLIGHT PLAN     /     %02d OF 06" % step, 16, MINT)
	for i in 6:
		draw_rect(Rect2(820 + i * 67, 82, 60, 4), MINT if i < step else LINE)
	label_at(820, 144, LABELS[step] if step < 6 else "Delivery complete", 30)
	label_at(820, 182, HELP[step], 17, MUTED)
	var rows := [
		["Departure", "%.2f m/s" % mission.plan.departure],
		["Arrival", "%.2f m/s" % mission.plan.arrival],
		["Elapsed", "%.2f s" % mission.elapsed],
		["Fuel left", "%.2f kg" % mission.fuel],
		["Filters aboard", "%d kg" % mission.aboard],
		["Delivered", "%d kg" % mission.port],
		["Revenue", "%d cr" % mission.carrier]]
	for i in rows.size():
		var y := 245 + i * 47
		label_at(820, y, rows[i][0], 17, MUTED)
		label_at(1050, y, rows[i][1], 19)
		draw_line(Vector2(820, y + 13), Vector2(1216, y + 13), LINE)
	label_at(820, 580, notice, 16, GOLD)
