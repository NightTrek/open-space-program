extends Control
## A live renderer for the same trajectory used by the transfer desk.
const UI = preload("res://client/program/palette.gd")
const View = preload("res://client/window/view.gd")
const Routes = preload("res://client/expeditions/routes.gd")
signal navigate(id: String)
var world
var advance_clock := Callable()
var sky := View.new()
var clock: Label
var telemetry: Label
var mode: Label
var rate := 0.0
var state_id := -1


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(sky)
	sky.camera_changed.connect(view_changed)
	UI.panel(self, Rect2(22, 678, 1236, 105))
	clock = UI.text(self, Rect2(42, 688, 362, 33), "", 17, UI.SEA)
	telemetry = UI.text(self, Rect2(42, 725, 421, 37), "", 15)
	mode = UI.text(self, Rect2(474, 685, 529, 31), "", 15, UI.SUB)
	UI.button(self, "Camera", Rect2(473, 723, 145, 43), "Camera   /   C", cycle)
	UI.button(self, "Play", Rect2(629, 723, 84, 43), "Play", toggle)
	UI.button(self, "Step", Rect2(724, 723, 108, 43), "+ 10 s", step.bind(10.0))
	UI.button(self, "Warp", Rect2(843, 723, 119, 43), "Fast coast", warp)
	UI.button(self, "Event", Rect2(974, 723, 128, 43), "Next event", next)
	UI.button(self, "Desk", Rect2(1115, 723, 124, 43), "Routes  →", navigate.emit.bind("Routes"), true)
	visibility_changed.connect(func(): rate = 0.0)


func present(fleet) -> void:
	world = fleet
	rate = 0.0
	if state_id != world.selected:
		state_id = world.selected
		sky.set_camera("exterior")
	refresh()


func view_changed(value: String) -> void:
	mode.text = value.capitalize() + "   •   Drag to look   •   Scroll to zoom   •   Double-click to reset"


func cycle() -> void:
	sky.cycle_camera()


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or not event is InputEventKey or not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_C: cycle()
		KEY_SPACE: toggle()
		KEY_M: navigate.emit("Routes")
		_: return
	get_viewport().set_input_as_handled()


func toggle() -> void:
	rate = 1.0 if rate == 0.0 else 0.0
	refresh()


func warp() -> void:
	# A convenience for watching one leg unfold. Each step is clamped to
	# the next planned event. The desk also accepts an explicit time interval.
	var remaining: float = world.route().time_left()
	rate = maxf(1.0, remaining / 45.0) if remaining > 0 else 100.0
	refresh()


func next_time() -> float:
	var route = world.route()
	var end: float = world.clock_s + route.time_left()
	var here: float = world.clock_s
	for segment in route.state.plan.get("segments", []):
		if segment.end_s > here:
			end = minf(end, segment.end_s)
	return end


func next() -> void:
	step(next_time() - world.clock_s)


func step(seconds: float) -> void:
	rate = 0.0
	fly(seconds)


func fly(seconds: float) -> void:
	var route = world.route()
	if route.time_left() > 0:
		var wait: float = next_time() - world.clock_s
		if seconds >= wait:
			seconds = wait
			rate = 0.0
	if advance_clock.is_valid():
		if not world.air.secured() and seconds > 3.0:
			rate = 0.0
		advance_clock.call(seconds, advanced)
	else:
		world.advance(seconds)
		advanced()


func advanced() -> void:
	if world.trip():
		rate = 0.0
		navigate.emit("Surface")
		return
	refresh()


func _physics_process(delta: float) -> void:
	if is_visible_in_tree() and rate > 0.0 and world:
		fly(delta * rate)


func refresh() -> void:
	var route = world.route()
	sky.present(world.active().state, route, world.clock_s)
	view_changed(sky.mode)
	var motor := "%.1f×" % rate if rate > 0.0 else "Paused"
	clock.text = "%s   •   %s" % [Routes.duration(world.clock_s), motor]
	$Play.text = "Pause" if rate > 0.0 else "Play"
	$Event.disabled = route.time_left() <= 0.0
	if route.time_left() > 0.0:
		telemetry.text = "%s   •   %s to %s" % [route.state.leg.capitalize(),
			Routes.duration(route.time_left()), route.state.plan.destination.capitalize()]
	else:
		telemetry.text = "%s   •   %.1f kg fuel   •   %.2f kg freight" % [world.design().name, world.active().state.fuel_kg, world.cargo_kg(world.selected)]
