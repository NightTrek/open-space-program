extends Control
## Fleet outfit, course preview, launch windows, transfer and lander handoff.
const UI = preload("res://client/program/palette.gd")
const Atlas = preload("res://client/expeditions/atlas.gd")
const Route = preload("res://core/routes/route.gd")
const Vehicle = Route.Vehicle
signal navigate(id: String)
signal message(value: String)

var world
var advance_clock := Callable()
var chart := Atlas.new()
var plan := {}
var dest := "skein"
var fields := {}
var lines := []
var boxes := {}
var selected := -1
var freight := true


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.panel(self, Rect2(22, 94, 290, 682), UI.PANEL)
	UI.panel(self, Rect2(937, 94, 322, 682), UI.PANEL)
	UI.panel(self, Rect2(328, 654, 594, 122), UI.PANEL)
	chart.position = Vector2(328, 94)
	chart.size = Vector2(594, 544)
	chart.name = "Chart"
	add_child(chart)
	UI.text(self, Rect2(41, 106, 175, 33), "CARRIER", 15, UI.SEA)
	UI.button(self, "Prev", Rect2(205, 107, 39, 36), "←", shift_ship.bind(-1))
	UI.button(self, "Next", Rect2(251, 107, 39, 36), "→", shift_ship.bind(1))
	fields.name = UI.text(self, Rect2(40, 149, 252, 37), "", 24)
	fields.location = UI.text(self, Rect2(41, 192, 254, 30), "", 16, UI.SUN)
	for i in 3:
		UI.text(self, Rect2(41, 232 + i * 31, 120, 27), ["Carrier mass", "Propellant", "Freight"][i], 15, UI.SUB)
		fields[i] = UI.text(self, Rect2(150, 232 + i * 31, 142, 27), "", 16, UI.TEXT, true)
	UI.button(self, "Fly", Rect2(41, 337, 119, 43), "Flight", navigate.emit.bind("Flight"))
	UI.button(self, "Trade", Rect2(172, 337, 120, 43), "Trade", navigate.emit.bind("Trade"))
	UI.text(self, Rect2(41, 398, 238, 29), "OUTFIT   /   LANDER", 14, UI.SEA)
	UI.text(self, Rect2(41, 432, 117, 24), "Dry mass  /  kg", 14, UI.SUB)
	UI.text(self, Rect2(174, 432, 118, 24), "Fuel  /  kg", 14, UI.SUB)
	entry("Dry", Rect2(41, 463, 119, 38), "600")
	entry("Fuel", Rect2(172, 463, 120, 38), "640")
	UI.button(self, "Fit", Rect2(41, 514, 251, 43), "Fit on deck", fit)
	UI.text(self, Rect2(41, 576, 255, 24), "NEW   /   MERIDIAN", 14, UI.SEA)
	UI.text(self, Rect2(41, 607, 255, 25), "4 stages    •    200 kg of filters", 15, UI.SUB)
	UI.button(self, "SurveyShip", Rect2(41, 647, 251, 46), "Prepare with lander", commission.bind(true), true)
	UI.button(self, "Freighter", Rect2(41, 706, 251, 44), "Prepare freighter", commission.bind(false))
	UI.button(self, "Window", Rect2(1130, 105, 108, 36), "Window  →", navigate.emit.bind("Window"), false, 15)
	fields.header = UI.text(self, Rect2(957, 108, 171, 33), "PLOT A COURSE", 15, UI.SEA)
	for i in 3:
		var id: String = ["Vela", "Skein", "Orra"][i]
		UI.button(self, id, Rect2(957 + i * 96, 151, 89, 39), id, select.bind(id.to_lower()))
	fields.course = UI.text(self, Rect2(957, 205, 280, 38), "", 23)
	for i in 7:
		var y := 257 + i * 32
		lines.append([UI.text(self, Rect2(957, y, 132, 28), "", 15, UI.SUB),
			UI.text(self, Rect2(1088, y, 150, 28), "", 16, UI.TEXT, true)])
	fields.window = UI.text(self, Rect2(957, 485, 174, 38), "Skip windows", 15, UI.SUB)
	entry("Windows", Rect2(1135, 485, 103, 39), "0")
	entry("Span", Rect2(1135, 485, 103, 39), "300")
	UI.button(self, "Depart", Rect2(957, 540, 281, 46), "Set course", depart, true)
	UI.button(self, "Cancel", Rect2(957, 540, 281, 46), "Cancel departure", cancel)
	UI.button(self, "Cargo", Rect2(957, 599, 281, 43), "Freight   •   Take to surface", toggle_cargo)
	UI.button(self, "Descend", Rect2(957, 655, 281, 46), "Start descent", descend, true)
	UI.button(self, "Surface", Rect2(957, 599, 281, 46), "Open lander", navigate.emit.bind("Surface"))
	UI.button(self, "Rejoin", Rect2(957, 655, 281, 46), "Rendezvous with carrier", rejoin, true)
	UI.button(self, "Midway", Rect2(957, 599, 281, 43), "Advance to midpoint", midway)
	UI.button(self, "Arrive", Rect2(957, 655, 281, 46), "Advance to arrival", arrive, true)
	entry("Seconds", Rect2(957, 716, 127, 39), "60")
	UI.button(self, "Advance", Rect2(1096, 715, 142, 41), "Advance  /  s", jump)
	fields.title = UI.text(self, Rect2(348, 665, 551, 27), "", 16, UI.SEA)
	fields.note = UI.text(self, Rect2(348, 696, 554, 67), "", 16, UI.TEXT)
	fields.note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func entry(id: String, rect: Rect2, initial: String) -> void:
	var field := LineEdit.new()
	field.name = id
	field.position = rect.position
	field.size = rect.size
	field.text = initial
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.add_theme_stylebox_override("normal", UI.box(UI.DARK, 7, UI.EDGE))
	field.text_changed.connect(func(_value: String):
		if world and id in ["Windows", "Span"]:
			refresh())
	boxes[id] = field
	add_child(field)


func number(id: String) -> float:
	var raw: String = boxes[id].text.strip_edges()
	return raw.to_float() if raw.is_valid_float() and is_finite(raw.to_float()) else -1.0


func present(fleet) -> void:
	world = fleet
	if selected != world.selected:
		selected = world.selected
		freight = true
		$Windows.text = "0"
		$Span.text = "300"
		dest = "skein"
	refresh()


func shift_ship(change: int) -> void:
	world.selected += change
	present(world)


func select(next: String) -> void:
	dest = next
	refresh()


func fit() -> void:
	if not world.fit_lander(number("Dry"), number("Fuel")):
		message.emit(world.notice)
	else:
		message.emit("Lander aboard")
	refresh()


func commission(lander: bool) -> void:
	var template := Route.carrier()
	if lander:
		var candidate := Vehicle.new()
		candidate.configure(template)
		if number("Dry") < world.Expedition.Schema.HARDWARE_KG or not Route.new().fit_lander(candidate, number("Dry"), number("Fuel")):
			message.emit("Check lander masses")
			return
	if not world.add(template):
		message.emit("Could not prepare carrier")
		return
	if lander:
		world.fit_lander(number("Dry"), number("Fuel"))
	present(world)
	dest = "skein" if lander else "orra"
	message.emit("Meridian ready on deck")
	refresh()


func depart() -> void:
	if not world.depart(dest, int(number("Windows"))):
		message.emit(world.notice)
	else:
		$Windows.text = "0"
		message.emit("Course set")
	refresh()


func cancel() -> void:
	world.cancel_departure()
	message.emit(world.notice)
	refresh()


func toggle_cargo() -> void:
	freight = not freight
	refresh()


func descend() -> void:
	world.descend(freight, number("Span"))
	message.emit(world.notice)
	refresh()


func rejoin() -> void:
	world.ascend(number("Span"))
	message.emit(world.notice)
	refresh()


func midway() -> void:
	var departure: float = plan.departure_s
	var base: float = maxf(world.clock_s, departure)
	advance_to(base + (plan.arrival_s - base) * 0.5)


func arrive() -> void:
	advance_to(plan.arrival_s)


func jump() -> void:
	var seconds := number("Seconds")
	if seconds <= 0.0:
		message.emit("Enter a duration in seconds")
		return
	advance_to(world.clock_s + seconds)


func advance_to(epoch: float) -> void:
	var was_descending: bool = world.route() and world.route().state.phase == "descent"
	if advance_clock.is_valid():
		advance_clock.call(epoch - world.clock_s, advanced.bind(was_descending))
	else:
		world.advance(epoch - world.clock_s)
		advanced(was_descending)


func advanced(was_descending: bool) -> void:
	if was_descending and world.trip():
		navigate.emit("Surface")
		return
	refresh()


static func duration(seconds: float) -> String:
	if seconds < 86400:
		return UI.clock(seconds)
	return "%d d  %s" % [floori(seconds / 86400.0), UI.clock(fmod(seconds, 86400.0))]


func refresh() -> void:
	var ship = world.active()
	var route: Route = world.route()
	var phase: String = route.state.phase if ship else "idle"
	var here: String = route.state.body if ship else "vela"
	var moving: bool = phase in Route.BUSY
	var surface := phase == "surface"
	var local := phase == "parking" and here == "skein"
	var held: bool = ship and (world.owner(world.selected) >= 0 or world.queue().pending())
	if moving:
		dest = route.state.plan.destination
	elif here != "vela":
		dest = "vela"
	elif dest == here or dest == "surface":
		dest = "skein"
	$Prev.disabled = world.selected <= 0
	$Next.disabled = world.selected + 1 >= world.ships.size()
	fields.name.text = "%02d   /   %s" % [world.selected + 1, world.design().name] if ship else "No ship selected"
	fields.location.text = "%s   /   %s" % [here.capitalize(), (phase if route.active() else ship.state.phase).capitalize()] if ship else "Prepare a ship below"
	fields[0].text = "%.1f kg" % ship.state.mass_kg if ship else "—"
	fields[1].text = "%.1f kg" % ship.state.fuel_kg if ship else "—"
	fields[2].text = "%.3f kg" % world.cargo_kg(world.selected) if ship else "—"
	$Fit.disabled = not ship or not route.state.lander.is_empty() or ship.state.phase != "pad"
	$Fit.text = "Fit on deck"
	if ship and not route.state.lander.is_empty():
		var kit: Dictionary = route.state.lander
		$Fit.text = "Aboard   •   %.1f kg" % route.lander_kg() if kit.attached else "Lander detached"
	$Fly.disabled = not ship or (route.active() and not surface)
	$Fly.text = "Lander" if surface else "Flight"
	for id in ["vela", "skein", "orra"]:
		var control := get_node(id.capitalize()) as Button
		control.disabled = moving or surface or id == here or (here != "vela" and id != "vela")
		var aim: bool = id == dest
		UI.paint(control, Color("195154") if aim else UI.EDGE, UI.SEA if aim else UI.TEXT)
	$Window.disabled = not ship or surface or held or (not route.active() and ship.state.phase != "orbit")
	fields.header.text = "IN FLIGHT" if moving else "SURFACE PARTY" if surface else "PLOT A COURSE"
	fields.course.text = here.capitalize() + "   →   " + dest.capitalize()
	var ready: bool = ship and not held and (phase == "parking" or (phase == "idle" and ship.state.phase == "orbit"))
	var first := "Plan a voyage"
	var help := "Prepare a Meridian with a lander for Skein, or a freighter for Orra. Open Trade to arrange payment for the filters before launch."
	plan = {}
	var timing := number("Windows")
	if moving:
		plan = route.state.plan
		fields.course.text = plan.origin.capitalize() + "   →   " + plan.destination.capitalize()
		first = "%s   •   %s remaining" % [route.state.leg.capitalize(), duration(route.time_left())]
		help = "Midpoint skips the wait and stops during flight. Arrival advances the whole fleet. Save in transit to return to this course later."
		if plan.get("cancelled", false):
			help = "Course cancelled. Completing the parking maneuver returns the vessel to the local port."
		elif phase in ["ascent", "descent"]:
			help = "Powered flight to 90 m above Brine Cut. Take the controls for touchdown." if phase == "descent" else "The lander will match its carrier's motion. The rejoined vehicle can return to Vela."
	elif surface:
		var s: Dictionary = world.trip().state
		fields.course.text = "Brine Cut   /   " + s.phase.capitalize()
		first = "Skein   •   %.1f kg of samples" % s.sample_kg
		help = "Use Flight for the lander and surface crew. Trade can deliver cargo after touchdown. Lift off and climb to the handoff point to rejoin the carrier."
		if s.phase == "departed":
			var cargo: float = world.cargo_kg(world.selected) if world.sorties[world.selected].freight_below else 0.0
			cargo += world.sorties[world.selected].passengers_kg
			plan = route.preview_ascent(world.trip().mass_kg() - s.fuel_kg, s.fuel_kg, s.vertical_mps, s.y, s.vx, s.x, number("Span"), cargo)
			help = "Rejoin the orbiting carrier. The outbound flight keeps the mass of recovered samples and leaves deployed equipment behind."
	elif held:
		help = "Undock and leave approach, or finish any armed local maneuvers, before setting an interbody course."
	elif ready:
		if timing >= 0.0 and timing == floor(timing):
			plan = route.preview(ship, dest, world.clock_s, int(timing))
		else:
			plan = {"reason": "Specify a whole number of future departure windows."}
		first = "Forecast   •   " + ("Surface mission available" if local else "No fuel committed")
		if local:
			help = "Start descent with the lander or set a course for Vela. The forecast on the right is for the return transfer. Adjust powered flight duration below."
		elif phase == "parking":
			help = "Trade at Orra's orbital port or fly back to Vela. Loading and unloading change the fuel forecast."
		else:
			help = "The amber line shows the transfer and capture point. Choose the next window or skip one to see how the schedule changes."
	elif ship:
		first = "Depart from orbit"
		help = "Open Flight, choose Launch and advance 500 seconds. Repeat until in orbit. Come back here to select a destination." if ship.state.phase == "pad" else "Prepare another ship or reach a stable Vela orbit to plan the next leg."
	var warning: bool = plan.has("reason") and not plan.get("ok", false)
	if warning:
		help = plan.reason
	if local and route.lander_kg() > 0:
		var team: float = world.sorties[world.selected].passengers_kg
		var loaded: float = team + (world.cargo_kg(world.selected) if freight else 0.0)
		var descent: Dictionary = route.preview_descent(number("Span"), loaded)
		first = "Descent   •   %.1f kg aboard   /   %.1f kg crew and gear" % [loaded, team]
		if descent.ok:
			help = "Peak thrust %.0f of %.0f N. Expect %.1f kg fuel at handoff. The right panel shows the carrier’s return forecast." % [descent.max_thrust_n, Route.Lander.THRUST_N, descent.remaining_kg]
		else:
			help = "Engine %.0f N. %s" % [Route.Lander.THRUST_N, descent.reason]
			warning = true
	fields.title.text = first
	fields.note.text = help
	fields.note.tooltip_text = help
	fields.note.add_theme_color_override("font_color", UI.SUN if warning else UI.TEXT)
	var rows := []
	if plan.has("total_mps"):
		if moving:
			rows.append(["Time left", duration(route.time_left())])
		else:
			rows.append(["Wait for burn", duration(plan.wait_s)])
		rows.append_array([["Travel time", duration(plan.travel_s)], ["Departure", "%.1f m/s" % plan.depart_mps],
			["Capture", "%.1f m/s" % plan.capture_mps], ["Total Δv", "%.1f m/s" % plan.total_mps],
			["Δv margin", "%+.1f m/s" % plan.margin_mps],
			["Fuel after", "%.1f kg" % plan.remaining_kg if plan.has("remaining_kg") else "—"]])
	elif surface:
		var trip = world.trip()
		rows = [["Lander", "%.2f kg" % trip.mass_kg()], ["Fuel", "%.2f kg" % trip.state.fuel_kg],
			["Core case", "%.1f kg" % trip.state.sample_kg], ["Surveys", str(world.site.surveys.size())],
			["Samples taken", str(world.site.taken.size())], ["Beacons", str(trip.site_snapshot().beacons.size())],
			["Rovers", str(trip.site_snapshot().rovers.size())]]
	else:
		var site: Dictionary = world.site
		rows = [["Vela", "Launch platform"], ["Skein", "Brine Cut"], ["Orra", "Orbital port"],
			["Surveys", str(site.surveys.size())], ["Cores taken", str(site.taken.size())],
			["Beacons", str(site.beacons.size())], ["Rovers", str(site.rovers.size())]]
	for i in lines.size():
		lines[i][0].text = rows[i][0] if i < rows.size() else ""
		lines[i][1].text = rows[i][1] if i < rows.size() else ""
		lines[i][1].add_theme_color_override("font_color", UI.RED if i == 5 and plan.get("margin_mps", 0) < 0 else UI.TEXT)
	$Windows.visible = not moving and not surface and not local
	$Span.visible = not moving and (surface or local)
	fields.window.visible = not moving
	fields.window.text = "Powered leg  /  s" if $Span.visible else "Skip windows"
	$Depart.visible = not moving and not surface
	$Depart.disabled = not ready or not plan.get("ok", false)
	$Cancel.visible = phase == "waiting" and not plan.get("cancelled", false)
	$Cancel.disabled = not $Cancel.visible
	$Midway.visible = moving
	$Arrive.visible = moving
	$Descend.visible = local
	$Descend.disabled = not local or route.lander_kg() <= 0.0
	$Cargo.visible = local
	$Cargo.text = "Freight   •   Take to surface" if freight else "Freight   •   Leave in orbit"
	$Rejoin.visible = surface and world.trip().state.phase == "departed"
	$Rejoin.disabled = not plan.get("ok", false)
	$Surface.visible = surface
	chart.present(world, plan, dest)
