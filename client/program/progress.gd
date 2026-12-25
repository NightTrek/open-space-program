extends Control
## Keep the UI responsive while another vehicle still needs physical ticks.
## A stopped jump reaches a real, saveable point in the program.
const UI = preload("res://client/program/palette.gd")
const CHUNK := preload("res://client/aviation/cockpit.gd").CHUNK_SECONDS
var world
var start := 0.0
var goal := 0.0
var after: Callable
var title: Label
var clock: Label
var detail: Label
var fill: ColorRect


func _ready() -> void:
	size = Vector2(1280, 800)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var curtain := ColorRect.new()
	curtain.color = Color("030918bc")
	curtain.size = size
	add_child(curtain)
	UI.panel(self, Rect2(290, 248, 700, 312), UI.PANEL)
	title = UI.text(self, Rect2(326, 274, 630, 44), "Flying the fleet", 27)
	detail = UI.text(self, Rect2(326, 329, 630, 32), "", 17, UI.SEA)
	clock = UI.text(self, Rect2(326, 372, 630, 30), "", 16, UI.SUB)
	var base := ColorRect.new()
	base.position = Vector2(326, 422)
	base.size = Vector2(628, 5)
	base.color = UI.EDGE
	add_child(base)
	fill = ColorRect.new()
	fill.color = UI.SEA
	base.add_child(fill)
	UI.text(self, Rect2(326, 457, 389, 66), "You can stop and resume from this instant.\nAll ships and orders use the same clock.", 16, UI.SUB)
	UI.button(self, "Pause", Rect2(735, 462, 217, 51), "Pause here", finish, true, 18)
	hide()


func begin(fleet, seconds: float, callback: Callable) -> void:
	world = fleet
	after = callback
	start = world.clock_s
	goal = start + seconds
	if not world._epoch(goal) or seconds <= 0.0 or goal <= start:
		world.advance(seconds)
		finish()
		return
	if seconds <= CHUNK or world.services.can_coast(world, seconds):
		world.advance(seconds)
		finish()
		return
	show()
	$Pause.grab_focus()
	update_reading()


func update_reading() -> void:
	var flying := 0
	var current := ""
	for i in world.aircraft.size():
		var s: Dictionary = world.aircraft[i].state
		if not s.secured:
			flying += 1
			if not current:
				current = "P%02d    /    %s    /    %.1f m    /    %.1f m/s" % [i + 1, s.phase.capitalize(), s.altitude_m, s.ground_speed_mps]
	title.text = "Flying the fleet   /   %d active aircraft" % flying if flying else "Coasting to the next service"
	detail.text = current if flying else "All aircraft secured   •   Coasting"
	clock.text = "%s   elapsed       •       %s   remaining" % [UI.clock(world.clock_s - start), UI.clock(goal - world.clock_s)]
	fill.size = Vector2(628 * clampf((world.clock_s - start) / (goal - start), 0.0, 1.0), 5)


func finish() -> void:
	hide()
	var callback := after
	after = Callable()
	if callback.is_valid():
		callback.call()


func _physics_process(_delta: float) -> void:
	if not visible:
		return
	var before: float = world.clock_s
	var remaining: float = goal - before
	# Jump directly between scheduled events while all aircraft are
	# secured. Yield to input during an active flight or delegation.
	var step := minf(CHUNK, remaining)
	if world.services.can_coast(world, remaining):
		step = remaining
	elif world.air.secured():
		var event_s: float = world.services.next_epoch(world) - before
		if event_s > 0.0:
			step = minf(remaining, event_s)
	world.advance(step)
	if world.clock_s >= goal or world.clock_s <= before:
		finish()
	else:
		update_reading()


func _input(event: InputEvent) -> void:
	if not visible or not event is InputEventKey:
		return
	get_viewport().set_input_as_handled()
	if event.pressed and event.keycode in [KEY_ESCAPE, KEY_SPACE, KEY_ENTER]:
		finish()
