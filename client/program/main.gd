extends Control
const Airfield = preload("res://client/program/airfield.gd")
const Pilot = preload("res://client/aviation/cockpit.gd")
const Relay = preload("res://client/relay/dashboard.gd")
const CrewPanel = preload("res://client/crew/panel.gd")
const Lab = preload("res://client/research/lab.gd")
const Timetable = preload("res://client/service/panel.gd")
const Budget = preload("res://client/campaign/desk.gd")
const Separation = preload("res://client/separation/panel.gd")
const Progress = preload("res://client/program/progress.gd")
const UI = preload("res://client/program/palette.gd")
const Fleet = preload("res://core/program/fleet.gd")
const Archive = preload("res://client/program/archive.gd")
const Log = preload("res://client/program/log.gd")
const Outlook = preload("res://client/expeditions/window.gd")
const RouteDesk = preload("res://client/expeditions/routes.gd")
const Ground = preload("res://client/surface/surface.gd")
const Home = preload("res://client/program/home.gd")
const Shipyard = preload("res://client/yard/yard.gd")
const FlightView = preload("res://client/flight_art/view.gd")
const Cockpit = preload("res://client/program/cockpit.gd")
const ExchangeView = preload("res://client/trade/exchange.gd")
const Port = preload("res://client/navigation/port.gd")
const Desk = preload("res://client/navigation/planner.gd")
const MapView = preload("res://client/program/orbit_map.gd")
const Trainer = preload("res://client/main.tscn")
const Workspaces = preload("res://client/workspaces/registry.gd")
var spaces := Workspaces.new()

var world := Fleet.new()
var slot := "user://program.json"
var page := "Home"
var progress := Progress.new()
var air_trade := false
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
	add_page("Routes", RouteDesk.new())
	panels.Routes.navigate.connect(show_page)
	panels.Routes.message.connect(toast)
	add_page("Trade", ExchangeView.new())
	panels.Trade.navigate.connect(func(id: String):
		if air_trade and id in ["Flight", "Map"]:
			id = "Air" if id == "Flight" else "Airfield"
		show_page(id))
	panels.Trade.message.connect(toast)
	panels.Home.prepare.connect(prepare)
	add_page("Yard", Shipyard.new())
	add_page("Flight", Cockpit.new())
	add_page("Map", MapView.new())
	add_page("Port", Port.new())
	panels.Port.navigate.connect(show_page)
	panels.Port.message.connect(toast)
	panels.Port.jump.connect(jump)
	panels.Port.rate_changed.connect(set_rate)
	add_page("Plan", Desk.new())
	panels.Plan.navigate.connect(show_page)
	panels.Plan.message.connect(toast)
	panels.Plan.paused.connect(set_rate.bind(0.0))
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
	progress.name = "Progress"
	add_child(progress)
	progress.visibility_changed.connect(_modal_input)
	panels.Routes.advance_clock = advance_clock
	panels.Plan.advance_clock = advance_clock
	# Include lazy legacy pages so a module cannot accidentally take a name
	# that has no Control until its first visit.
	spaces.discover(self, panels.keys() + ["Nav", "Progress", "Airfield", "Air", "Separation",
		"Campaign", "Crew", "Research", "Services", "Relay", "Window", "Surface"])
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
	var here := 192
	for item in [["Home", "Program", 88], ["Yard", "Shipyard", 90], ["Flight", "Flight", 68],
		["Map", "Map", 58], ["Routes", "Routes", 78], ["Trade", "Trade", 66], ["Log", "Log", 53], ["Training", "Training", 84]]:
		buttons[item[0]] = UI.button(bar, item[0], Rect2(here, 14, item[2], 44), item[1], show_page.bind(item[0]))
		here += item[2] + 4
	UI.button(bar, "Save", Rect2(1054, 14, 88, 44), "Save", write_save)
	UI.button(bar, "Restore", Rect2(1152, 14, 106, 44), "Restore", read_save.bind(false))
	status = UI.text(bar, Rect2(810, 13, 233, 46), "", 15, UI.SEA, true)


func toast(copy: String) -> void:
	toast_until = Time.get_ticks_msec() + 3600
	status.text = copy
	status.tooltip_text = copy


func show_page(id: String) -> void:
	if progress.visible:
		return
	var section := spaces.lookup(id)
	if section:
		id = section.prepare(id, world)
		if not panels.has(id) or spaces.lookup(id) != section or section.views.get(id) != panels[id]:
			toast("Workspace could not open this page.")
			return
	air_trade = id == "Trade" and (page in ["Airfield", "Air"] or (page == "Trade" and air_trade))
	if id == "Air" and not world.air.active():
		id = "Airfield"
	if id == "Airfield" and not panels.has(id):
		add_page(id, Airfield.new())
		panels.Airfield.navigate.connect(show_page)
		panels.Airfield.message.connect(toast)
	if id == "Air":
		if not panels.has(id):
			add_page(id, Pilot.new())
			panels.Air.request.connect(air_request)
			panels.Air.advanced.connect(func(seconds: float): world.advance(seconds, -1, world.air.selected))
			panels.Air.changed.connect(func(): world.update_air_port(world.air.selected))
			panels.Air.can_skip = func(): return world.services.can_coast(world)
		bind_plane()
	if id == "Separation":
		if not world.active():
			toast("Choose a vessel first")
			return
		rate = 0.0
		if not panels.has(id):
			add_page(id, Separation.new())
			panels.Separation.command_requested.connect(command)
			panels.Separation.flight.connect(show_page.bind("Flight"))
			panels.Separation.advance.connect(jump)
	if id == "Campaign" and not panels.has(id):
		add_page(id, Budget.new())
		panels.Campaign.navigate.connect(show_page)
		panels.Campaign.message.connect(toast)
		panels.Campaign.jump.connect(jump)
	if id == "Crew" and not panels.has(id):
		add_page(id, CrewPanel.new())
		panels.Crew.desk.connect(show_page.bind("Home"))
		panels.Crew.command.connect(personnel)
	if id == "Research" and not panels.has(id):
		add_page(id, Lab.new())
		panels.Research.navigate.connect(show_page)
		panels.Research.message.connect(toast)
		panels.Research.jump.connect(jump)
	if id == "Services" and not panels.has(id):
		add_page(id, Timetable.new())
		panels.Services.desk.connect(show_page.bind("Home"))
		panels.Services.command.connect(service)
		panels.Services.advance.connect(jump)
	if id == "Relay" and not panels.has(id):
		add_page(id, Relay.new())
		panels.Relay.navigate.connect(show_page)
		panels.Relay.message.connect(toast)
		panels.Relay.jump.connect(jump)
	if id in ["Flight", "Map", "Log", "Plan", "Port"] and not world.active():
		toast("Launch a vehicle first")
		return
	if id in ["Flight", "Map", "Plan", "Port"] and world.route().active():
		id = "Surface" if id == "Flight" and world.trip() else "Routes"
	if id == "Window" and not panels.has("Window"):
		add_page("Window", Outlook.new())
		panels.Window.navigate.connect(show_page)
		panels.Window.advance_clock = advance_clock
		move_child($Nav, -1)
	if id == "Surface":
		if not world.trip():
			id = "Routes"
		else:
			if not panels.has("Surface"):
				add_page("Surface", Ground.new())
				panels.Surface.pilot = func(seconds: float, axes: Vector2, trim: float):
					return world.pilot_surface(seconds, axes, trim)
				panels.Surface.changed.connect(_field_change)
				move_child($Nav, -1)
			panels.Surface.bind_expedition(world.trip())
	if id in ["Flight", "Plan"] and world.owner(world.selected) >= 0:
		world.selected = world.owner(world.selected)
		id = "Port"
	if id == "Port" and not world.pair().active:
		if not world.begin_approach():
			toast(world.notice)
			return
		rate = 0.0
	move_child($Nav, -1)
	move_child(progress, -1)
	page = id
	var active_tab := "Routes" if page == "Window" else "Flight" if page in ["Port", "Surface"] else "Map" if page == "Plan" else page
	for key in panels:
		panels[key].visible = key == page
	for key in buttons:
		UI.paint(buttons[key], Color("1e474c") if key == active_tab else Color("091829"),
			UI.SEA if key == active_tab else UI.SUB)
		buttons[key].disabled = key in ["Flight", "Map", "Log", "Plan", "Port"] and not world.active()
	art.visible = page in ["Home", "Flight"]
	art.interactive = page == "Flight"
	if section:
		section.present(id)
	elif page == "Home":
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
	elif page == "Window":
		rate = 0.0
		panels.Window.present(world)
	elif page == "Routes":
		rate = 0.0
		panels.Routes.present(world)
	elif page == "Plan":
		rate = 0.0
		panels.Plan.present(world)
	elif page == "Trade":
		panels.Trade.present(world, world.air.tag(world.air.selected) if air_trade else "")
	elif page == "Airfield":
		panels.Airfield.present(world)
	elif page == "Crew":
		world.crew.sync(world.context())
		panels.Crew.present(world.crew, world.context())
	elif page == "Research":
		world.network.refresh(world)
		panels.Research.present(world)
	elif page == "Services":
		world.services.sync(world)
		panels.Services.present(world, world.services)
	elif page == "Campaign":
		world.campaign.sync(world)
		panels.Campaign.present(world)
	elif page == "Relay":
		world.network.refresh(world)
		panels.Relay.present(world)
	elif page == "Log":
		panels.Log.present(world)
	elif page == "Training":
		if panels.Training.panel.visible:
			panels.Training.get_node("Panel/Retreat").grab_focus()
		else:
			panels.Training.primary.grab_focus()
	update_flight()


func personnel(action: String, person: String, target_tag: String, item: String) -> void:
	world.personnel(action, person, target_tag, item)
	panels.Crew.present(world.crew, world.context())
	panels.Crew.set_notice(world.notice)


func service(action: String, args: Dictionary) -> void:
	world.service(action, args)
	panels.Services.present(world, world.services)
	panels.Services.set_notice(world.notice)


func bind_plane() -> void:
	panels.Air.bind_aircraft(world.air.active())
	panels.Air.set_fleet(world.air.selected, world.aircraft.size())


func air_request(action: String) -> void:
	match action:
		"desk":
			show_page("Airfield")
		"new":
			if world.create_plane():
				bind_plane()
		"prev", "next":
			var i := world.air.selected + (1 if action == "next" else -1)
			if i >= 0 and i < world.aircraft.size():
				world.air.selected = i
				bind_plane()
		"deliver", "recover", "jettison":
			var receipt := world.air_operation(action)
			var result := "Check cargo and contact in the flight desk"
			if receipt.ok:
				result = {"deliver": "Transferred to deck stores", "recover": "Supplies on rescue tender",
					"jettison": "Lab released   •   Supplies retained"}[action]
				if receipt.has("paid_mcr"):
					result = "Delivered   •   %.2f credits received" % (receipt.paid_mcr * 0.001)
			panels.Air.set_notice(result)
			panels.Air.refresh()


func _field_change() -> void:
	if not world.trip():
		return
	world.update_port(world.selected)
	world.receive_surveys()
	var body: Dictionary = world.trip().state
	var change := "Brine Cut  /  %s  •  %.2f kg samples" % [body.phase.capitalize(), body.sample_kg]
	world.note(world.selected, change)
	if body.phase == "departed":
		toast("Routes • Rejoin carrier")


func focus_on_map(index: int) -> void:
	world.selected = index
	show_page("Map")


func focus_ship(index: int) -> void:
	world.selected = index
	show_page("Flight")


func prepare() -> void:
	if not world.add(world.draft):
		toast("Choose a ship in the yard")
		return
	rate = 0.0
	show_page("Trade")
	toast("On deck   •   Ready to load")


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
	elif id == "guide" and world.active().state.elapsed_s == 0.0:
		rate = 1.0
		toast("Guidance engaged")
	elif id == "target":
		toast("Target   " + UI.distance(value))
	update_flight()


func set_rate(value: float) -> void:
	rate = value
	update_flight()


func _modal_input() -> void:
	# Camera drag handlers run before Control hit testing. Suspending their
	# views prevents a press on Pause from turning the vehicle instead.
	for panel in panels.values():
		if panel.visible:
			panel.process_mode = PROCESS_MODE_DISABLED if progress.visible else PROCESS_MODE_INHERIT


func advance_clock(seconds: float, after: Callable) -> void:
	rate = 0.0
	progress.begin(world, seconds, after)


func jump(seconds: float) -> void:
	var start := world.clock_s
	advance_clock(seconds, func():
		update_flight()
		if page == "Relay":
			panels.Relay.present(world)
		elif page == "Research":
			panels.Research.present(world)
		elif page == "Campaign":
			panels.Campaign.present(world)
		elif page == "Services":
			panels.Services.present(world, world.services)
			panels.Services.set_notice(world.services.reason)
		toast("+%d s   •   Paused" % (world.clock_s - start)))


func update_flight() -> void:
	if page == "Flight":
		panels.Flight.present(world, rate)
		art.present(world.active().state)
	elif page == "Separation":
		panels.Separation.present(world.active())
	elif page == "Map":
		panels.Map.present(world)
	elif page == "Port":
		if world.pair().active:
			panels.Port.present(world, rate)
		else:
			show_page("Flight")


func _physics_process(delta: float) -> void:
	if Time.get_ticks_msec() >= toast_until:
		var section := spaces.lookup(page)
		if section and section.separate_checkpoint():
			status.text = section.caption()
		else:
			var body: String = world.route().state.body if world.active() else "vela"
			status.text = "Training has its own checkpoint" if page == "Training" else body.to_upper() + "   /   " + UI.clock(world.clock_s)
	if page in ["Flight", "Map", "Port"] and rate > 0:
		world.advance(delta * rate)
		update_flight()


func write_save() -> void:
	var section := spaces.lookup(page)
	if section and section.separate_checkpoint():
		toast(section.checkpoint_label() + " saved" if section.write(slot) else "Save failed • Existing file kept")
		return
	if page == "Training":
		panels.Training.save_game()
		toast(panels.Training.notice)
		return
	toast("Program saved" if Archive.write(slot, world.snapshot()) else "Save failed • Existing file kept")


func read_save(backup: bool) -> void:
	var section := spaces.lookup(page)
	if section and section.separate_checkpoint():
		var destination := section.read(slot, backup)
		if destination.is_empty():
			toast("No valid %s • Unchanged" % section.checkpoint_label().to_lower())
		else:
			show_page(destination)
			toast(section.checkpoint_label() + " restored   •   Paused")
		return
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
