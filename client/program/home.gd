extends Control
const UI = preload("res://client/program/palette.gd")
const Yard = preload("res://core/yard/yard.gd")

signal choose(index: int)
signal navigate(page: String)
signal prepare
signal start
signal open_backup

var title: Label
var payload: Label
var mass: Label
var delta: Label
var ratio: Label
var clock: Label

var start_button: Button
var list_offset := 0
var world
var overview: Label


func _ready() -> void:
	UI.panel(self, Rect2(28, 110, 357, 530))
	UI.text(self, Rect2(52, 130, 300, 30), "01    /    VELA   •   SEA LAUNCH", 14, UI.SEA)
	title = UI.text(self, Rect2(50, 176, 314, 54), "", 38)
	payload = UI.text(self, Rect2(52, 232, 300, 32), "", 17, UI.SUB)
	for row in [["Launch mass", 300], ["Ideal Δv", 346], ["Thrust / weight", 392]]:
		UI.text(self, Rect2(52, row[1], 148, 34), row[0], 16, UI.SUB)
	mass = UI.text(self, Rect2(188, 300, 174, 34), "", 19, UI.TEXT, true)
	delta = UI.text(self, Rect2(188, 346, 174, 34), "", 19, UI.TEXT, true)
	ratio = UI.text(self, Rect2(188, 392, 174, 34), "", 19, UI.TEXT, true)
	start_button = UI.button(self, "Launch", Rect2(52, 446, 308, 53), "Launch vehicle   →", start.emit, true, 19)
	UI.button(self, "Edit", Rect2(52, 570, 308, 47), "Edit in shipyard", navigate.emit.bind("Yard"), false, 18)
	UI.button(self, "Prepare", Rect2(52, 509, 308, 50), "Load cargo on deck", prepare.emit, false, 17)
	UI.panel(self, Rect2(916, 110, 336, 530))
	UI.text(self, Rect2(940, 135, 120, 26), "FLEET", 15, UI.SEA)
	clock = UI.text(self, Rect2(1054, 135, 173, 26), "", 16, UI.SUB, true)
	UI.button(self, "Prev", Rect2(940, 560, 136, 42), "←   Previous", move_list.bind(-1))
	UI.button(self, "Next", Rect2(1088, 560, 136, 42), "Next   →", move_list.bind(1))
	UI.panel(self, Rect2(28, 654, 1224, 125))
	UI.button(self, "Vertical", Rect2(47, 668, 187, 45), "Vertical bay", navigate.emit.bind("Vertical"), true, 16)
	UI.button(self, "Horizontal", Rect2(47, 722, 187, 41), "Aircraft bay", navigate.emit.bind("Horizontal"), false, 16)
	$Vertical.tooltip_text = "Design a new rocket with the complete catalog and fly it on the independent test range"
	$Horizontal.tooltip_text = "Build and test an aircraft on the coastal runway"
	var desks := [["Airfield", "Air freight"], ["Crew", "Crew and rescue"],
		["Services", "Supply services"], ["Research", "Research lab"], ["Relay", "Power and radio"]]
	for i in desks.size():
		var pair: Array = desks[i]
		UI.button(self, pair[0], Rect2(245 + i * 198, 668, 187, 45), pair[1], navigate.emit.bind(pair[0]), i == 0, 16)
	UI.button(self, "Range", Rect2(245, 722, 187, 41), "Test flights", navigate.emit.bind("Range"), false, 16)
	overview = UI.text(self, Rect2(443, 723, 187, 38), "", 14, UI.SEA)
	overview.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.button(self, "Campaign", Rect2(641, 722, 187, 41), "Campaign", navigate.emit.bind("Campaign"))
	UI.button(self, "Training", Rect2(839, 722, 187, 41), "Start training", navigate.emit.bind("Training"))
	UI.button(self, "Backup", Rect2(1037, 722, 187, 41), "Load previous save", open_backup.emit, false, 15)


func move_list(direction: int) -> void:
	list_offset += direction * 5
	present(world)


func present(fleet) -> void:
	world = fleet
	overview.text = "%d aircraft  •  %d crew\n%d lines  •  %d papers" % [
		fleet.aircraft.size(), fleet.crew.state.people.size(), fleet.services.state.routes.size(),
		fleet.research.state.publications.size()]
	var d: Dictionary = fleet.draft
	var stats := Yard.stats(d)
	title.text = d.name if not d.name.is_empty() else "Untitled"
	payload.text = "%s   /   %d stages" % [Yard.CARGO[d.cargo_id].name, d.stages.size()]
	mass.text = "%.2f t" % (stats.wet_kg / 1000.0)
	delta.text = "%.0f m/s" % stats.delta_v_mps
	ratio.text = "%.2f" % stats.twr
	start_button.disabled = d.stages.is_empty()
	$Prepare.disabled = start_button.disabled
	clock.text = "T+ " + UI.clock(fleet.clock_s)
	for node in get_children():
		if node.has_meta("entry"):
			remove_child(node)
			node.queue_free()
	var n: int = fleet.ships.size()
	list_offset = clampi(list_offset, 0, maxi(0, floori((n - 1) / 5.0) * 5))
	$Prev.disabled = list_offset == 0
	$Next.disabled = list_offset + 5 >= n
	if n == 0:
		var message := UI.text(self, Rect2(940, 184, 275, 286),
			"Ready for a first flight\n\nSend the Kestrel into orbit with automatic guidance, or take the controls yourself.\n\nFlights stay here when you switch vessels.", 18, UI.TEXT)
		message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		message.set_meta("entry", true)
	for i in range(list_offset, mini(list_offset + 5, n)):
		var ship = fleet.ships[i]
		var y := 185 + (i - list_offset) * 73
		var remote = fleet.sorties[i].route
		var place: String = (remote.state.body if remote.state.phase in ["parking", "surface"] else remote.state.phase) if remote.active() else ship.state.phase
		var copy := "%02d   %s   /   %s" % [i + 1, fleet.plans[i].name, place.capitalize()]
		var b := UI.button(self, "Ship%d" % i, Rect2(940, y, 284, 59), "", choose.emit.bind(i))
		b.clip_text = true
		b.text = copy
		b.tooltip_text = copy + "   " + UI.distance(ship.state.altitude_m)
		b.set_meta("entry", true)
		if i == fleet.selected:
			UI.paint(b, Color("174947"), UI.SEA)
