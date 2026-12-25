extends SceneTree

const Network = preload("res://core/relay/network.gd")
const Page = preload("res://client/relay/dashboard.gd")
const Vehicle = preload("res://core/flight/vehicle.gd")
const Yard = preload("res://core/yard/yard.gd")


class Fleet:
	var network := Network.new()
	var selected := -1
	var clock_s := 0.0

	func pod_tag(index: int) -> String:
		return "flight-%d" % (index + 1)

	func telemetry(kind: String, args: Array) -> Dictionary:
		return network.submit(pod_tag(selected), kind, args)


var world := Fleet.new()
var page := Page.new()
var pages := []
var notes := []
var failures := 0
var count := 0


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	if not ok:
		failures += 1
	count += 1
	print("CASE ", JSON.stringify({"id": "RELAY_UI." + id, "ok": ok, "expected": expected,
		"actual": actual, "tolerance": 0.0}))


func _initialize() -> void:
	run.call_deferred()


func _jump(seconds: float) -> void:
	world.clock_s += seconds
	world.network.advance_to(world.clock_s)
	page.present(world)


func click(id: String) -> void:
	var b := page.get_node(id) as Button
	if b.disabled or not b.is_visible_in_tree():
		check(id + ".unavailable", true, false)
		return
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = b.get_global_rect().get_center()
		event.pressed = down
		root.push_input(event, true)
		await process_frame


func inspect(id: String) -> void:
	await process_frame
	var seen := []
	var errors := []
	for child in page.get_children():
		if not child is Control or not child.is_visible_in_tree():
			continue
		var r: Rect2 = child.get_global_rect()
		if not Rect2(0, 72, 1280, 728).encloses(r):
			errors.append(child.name)
		if child.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			for other in seen:
				if r.intersects(other.get_global_rect()):
					errors.append("%s/%s" % [child.name, other.name])
			seen.append(child)
	check(id + ".layout", errors, [])
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		var capture := root.get_texture().get_image()
		check(id + ".visible", capture.get_pixel(30, 200).b > capture.get_pixel(20, 200).b, true)
		if "--preview" in OS.get_cmdline_user_args():
			capture.save_png("user://relay-" + id + ".png")


func run() -> void:
	root.add_child(page)
	page.navigate.connect(func(id: String): pages.append(id))
	page.message.connect(func(copy: String): notes.append(copy))
	page.jump.connect(_jump)
	page.present(world)
	await inspect("empty")
	await click("GoHome")
	world.selected = 0
	var ship := Vehicle.new()
	ship.configure(Yard.default_design())
	ship.state.altitude_m = 150000.0
	ship.state.horizontal_mps = sqrt(2.4e13 / 1750000.0)
	world.network.register("flight-1", ship, null, 0)
	page.present(world)
	var node: Dictionary = world.network.state.nodes["flight-1"]
	await inspect("eclipse")
	await click("GoRoutes")
	await click("GoFlight")
	check("navigation", pages, ["Home", "Routes", "Flight"])
	await click("Antenna")
	check("switch.off", page.get_node("Antenna").text, "○ Antenna")
	await click("Observe")
	check("offline.queued", node.queue, ["measurement/1"])
	await inspect("queued")
	await click("Antenna")
	check("switch.on", page.get_node("Antenna").text, "● Antenna")
	await click("Jump60")
	check("online.received", world.network.state.received, ["measurement/1"])
	check("online.elapsed", world.clock_s, 60.0)
	await click("Delay")
	await click("Loom")
	await click("Relay")
	check("delay", world.network.state.light_delay, false)
	check("loom", world.network.state.hubs.loom.radio.enabled, false)
	check("repeater", node.radio.repeater, true)
	page.get_node("RadioRate").text = "256"
	await click("SetRadio")
	check("rate", node.radio.rate_bps, 256000.0)
	page.get_node("Instrument").text = "Soil reading"
	page.get_node("Bytes").text = "1500"
	await click("Observe")
	await click("Jump60")
	check("custom", world.network.state.observations["measurement/2"].kind, "Soil reading")
	await click("PrevRecord")
	await click("NextRecord")
	await inspect("received")
	page.get_node("SolarW").text = "250"
	page.get_node("Capacity").text = "80"
	page.get_node("RankRadio").text = "0"
	page.get_node("WattsRadio").text = "15"
	var messages := notes.size()
	await click("SetPower")
	check("power.single_command", notes.size() - messages, 1)
	check("power.solar", node.solar_w, 250.0)
	check("power.battery", node.capacity_j, 80000.0)
	check("power.rank", node.loads.radio.priority, 0)
	check("power.radio", node.loads.radio.watts, 15.0)
	await click("LoadLife")
	check("power.switch", node.loads.life.enabled, false)
	await click("RemoteScience")
	await click("Jump600")
	check("remote.applied", node.loads.science.enabled, false)
	await inspect("sun")
	var snapshot := world.network.snapshot()
	page.get_node("WattsRadio").text = "-1"
	await click("SetPower")
	check("invalid.power", world.network.snapshot() == snapshot, true)
	page.get_node("Bytes").text = "0.5"
	await click("Observe")
	check("invalid.bytes", world.network.snapshot() == snapshot, true)
	_jump(0.5 * PI / sqrt(1.6e18 / (2e10 ** 3)) - world.clock_s)
	await inspect("quarter")
	check("notice", not notes.is_empty(), true)
	print("DONE ", count)
	quit(1 if failures else 0)
