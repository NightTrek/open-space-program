extends Control
const UI = preload("res://client/program/palette.gd")
const Fleet = preload("res://core/program/fleet.gd")
const Archive = preload("res://client/program/archive.gd")
const Log = preload("res://client/program/log.gd")
const Home = preload("res://client/program/home.gd")
const Shipyard = preload("res://client/yard/yard.gd")
const FlightView = preload("res://client/flight_art/view.gd")
const Cockpit = preload("res://client/program/cockpit.gd")
const MapView = preload("res://client/program/orbit_map.gd")
const Trainer = preload("res://client/main.tscn")

var world := Fleet.new()
var slot := "user://program.json"
var page := "Home"
var rate := 1.0
var panels := {}
var buttons := {}
var art := FlightView.new()
var status: Label
var toast_until := 0


func _ready() -> void:
	get_window().title = "Open Orbit"
	var bg := ColorRect.new()
	bg.color = UI.DARK
	bg.size = size
	add_child(bg)
	add_page("View", art)
	add_page("Home", Home.new())
	add_page("Yard", Shipyard.new())
	add_page("Flight", Cockpit.new())
	add_page("Map", MapView.new())
	add_page("Log", Log.new())
	panels.Log.choose.connect(func(index: int):
		world.selected = index
		show_page("Log"))
	panels.Log.navigate.connect(show_page)
	panels.Log.copy_design.connect(func():
		world.draft = world.design().duplicate(true)
		panels.Yard.set_design(world.draft)
		show_page("Yard"))
	var training = Trainer.instantiate()
	training.set_anchors_preset(Control.PRESET_TOP_LEFT)
	add_page("Training", training)
	training.size = Vector2(1280, 800)
	training.scale = Vector2.ONE * 0.91
	training.position = Vector2(57.6, 72)
	panels.Home.choose.connect(focus_ship)
	panels.Home.navigate.connect(show_page)
	panels.Home.open_backup.connect(read_save.bind(true))
	panels.Home.start.connect(func(): launch(world.draft))
	panels.Yard.design_changed.connect(func(d: Dictionary): world.draft = d.duplicate(true))
	panels.Yard.launch_requested.connect(launch)
	panels.Map.focus.connect(focus_on_map)
	panels.Map.navigate.connect(show_page)
	panels.Flight.navigate.connect(show_page)
	panels.Flight.command.connect(command)
	panels.Flight.rate_changed.connect(set_rate)
	panels.Flight.jump.connect(jump)
	build_nav()
	show_page("Home")
	if "--self-test" in OS.get_cmdline_user_args():
		preload("res://client/program/checkride.gd").run(self)


func add_page(id: String, node: Control) -> void:
	node.name = id
	node.position = Vector2.ZERO
	node.size = Vector2(1280, 800)
	add_child(node)
	node.hide()
	panels[id] = node


func build_nav() -> void:
	var bar := ColorRect.new()
	bar.name = "Nav"
	bar.size = Vector2(1280, 72)
	bar.color = Color("091829")
	add_child(bar)
	var logo := Control.new()
	logo.size = Vector2(60, 72)
	logo.draw.connect(func():
		logo.draw_arc(Vector2(36, 36), 17, -1.2, 4.65, 50, UI.SEA, 2.5, true)
		logo.draw_circle(Vector2(36, 36), 7, UI.SEA)
		logo.draw_circle(Vector2(50, 25), 4, UI.SUN))
	bar.add_child(logo)
	UI.text(bar, Rect2(66, 12, 151, 46), "OPEN ORBIT", 20, UI.TEXT)
	var here := 213
	for item in [["Home", "Program", 105], ["Yard", "Shipyard", 107], ["Flight", "Flight", 84],
		["Map", "Map", 70], ["Log", "Log", 66], ["Training", "Training", 99]]:
		buttons[item[0]] = UI.button(bar, item[0], Rect2(here, 14, item[2], 44), item[1], show_page.bind(item[0]))
		here += item[2] + 4
	UI.button(bar, "Save", Rect2(1054, 14, 88, 44), "Save", write_save)
	UI.button(bar, "Restore", Rect2(1152, 14, 106, 44), "Restore", read_save.bind(false))
	status = UI.text(bar, Rect2(774, 13, 264, 46), "", 15, UI.SEA, true)


func toast(copy: String) -> void:
	toast_until = Time.get_ticks_msec() + 3600
	status.text = copy


func show_page(id: String) -> void:
	if id in ["Flight", "Map", "Log"] and not world.active():
		toast("Launch a vehicle first")
		return
	page = id
	for key in panels:
		panels[key].visible = key == page
	for key in buttons:
		UI.paint(buttons[key], Color("1e474c") if key == page else Color("091829"),
			UI.SEA if key == page else UI.SUB)
		buttons[key].disabled = key in ["Flight", "Map", "Log"] and not world.active()
	art.visible = page in ["Home", "Flight"]
	art.interactive = page == "Flight"
	if page == "Home":
		panels.Home.present(world)
		if not world.draft.stages.is_empty():
			var preview := Fleet.Vehicle.new()
			preview.configure(world.draft)
			art.set_design(world.draft)
			art.present(preview.state)
		else:
			art.hide()
	elif page == "Flight":
		art.set_design(world.design())
	elif page == "Log":
		panels.Log.present(world)
	elif page == "Training":
		if panels.Training.panel.visible:
			panels.Training.get_node("Panel/Retreat").grab_focus()
		else:
			panels.Training.primary.grab_focus()
	update_flight()


func focus_on_map(index: int) -> void:
	world.selected = index
	show_page("Map")


func focus_ship(index: int) -> void:
	world.selected = index
	show_page("Flight")


func launch(design: Dictionary) -> void:
	if not world.add(design):
		toast("No launch vehicle selected")
		return
	world.draft = design.duplicate(true)
	world.command("launch")
	rate = 1.0
	show_page("Flight")
	toast("Guidance engaged")


func command(id: String, value: float) -> void:
	if not world.command(id, value):
		toast("Unable to apply " + id)
	elif id == "target":
		toast("Target   " + UI.distance(value))
	update_flight()


func set_rate(value: float) -> void:
	rate = value
	update_flight()


func jump(seconds: float) -> void:
	world.advance(seconds)
	rate = 0.0
	update_flight()
	toast("Advanced %d seconds   •   Paused" % seconds)


func update_flight() -> void:
	if page == "Flight":
		panels.Flight.present(world, rate)
		art.present(world.active().state)
	elif page == "Map":
		panels.Map.present(world)


func _physics_process(delta: float) -> void:
	if Time.get_ticks_msec() >= toast_until:
		status.text = "Training has its own checkpoint" if page == "Training" else "VELA   /   " + UI.clock(world.clock_s)
	if page in ["Flight", "Map"] and rate > 0:
		world.advance(delta * rate)
		update_flight()


func write_save() -> void:
	if page == "Training":
		panels.Training.save_game()
		toast(panels.Training.notice)
		return
	toast("Program saved" if Archive.write(slot, world.snapshot()) else "Save failed • Existing file kept")


func read_save(backup: bool) -> void:
	if page == "Training" and not backup:
		panels.Training.restore_game()
		toast(panels.Training.notice)
		return
	if not world.restore(Archive.read(slot + (".bak" if backup else ""))):
		toast("No valid save • Program unchanged")
		return
	rate = 0.0
	panels.Yard.set_design(world.draft)
	show_page("Home")
	toast("Program restored   •   Paused")
