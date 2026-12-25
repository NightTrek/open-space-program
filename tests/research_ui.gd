extends SceneTree

const Page = preload("res://client/research/lab.gd")
const Cases = preload("res://tests/research.gd")

var world := Cases.Campaign.new()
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
	print("CASE ", JSON.stringify({"id": "RESEARCH_UI." + id, "ok": ok, "expected": expected,
		"actual": actual, "tolerance": 0.0}))


func _initialize() -> void:
	run.call_deferred()


func _jump(seconds: float) -> void:
	world.advance(seconds)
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


func activate(id: String) -> void:
	var button := page.get_node(id) as Button
	button.grab_focus()
	await process_frame
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = KEY_ENTER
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
			capture.save_png("user://research-" + id + ".png")


func run() -> void:
	root.add_child(page)
	page.navigate.connect(func(id: String): pages.append(id))
	page.message.connect(func(copy: String): notes.append(copy))
	page.jump.connect(_jump)
	page.present(world)
	await inspect("empty")
	check("no_ship", page.get_node("Record").disabled, true)
	await click("History")
	await inspect("blank")
	await click("History")
	await click("GoHome")
	world.add()
	page.present(world)
	await click("GoRelay")
	await click("GoFlight")
	check("navigation", pages, ["Home", "Relay", "Flight"])
	await click("Record")
	check("onboard", world.network.state.nodes["flight-1"].queue, ["instrument/1"])
	check("no_curation", page.get_node("Curate").disabled, true)
	await inspect("queued")
	await click("Record")
	check("duplicate", world.research.state.journal.size(), 1)
	await click("Jump60")
	await click("Curate")
	check("received", world.research.state.curated.keys(), ["instrument/1"])
	check("no_paper", page.get_node("Publish").disabled, true)
	await click("Record")
	await click("Jump60")
	await click("CurateAll")
	check("ready", page.get_node("Publish").disabled, false)
	await click("Publish")
	check("forecast", world.research.state.publications.has("forecast"), true)
	check("repeat", page.get_node("Publish").disabled, true)
	await inspect("forecast")
	await click("History")
	await inspect("citations")
	await click("NextCitation")
	check("source.second", page._citation, 1)
	await click("PrevCitation")
	await click("ShowEvidence")
	check("source.first", page._selected, "instrument/1")
	await click("Evidence1")
	check("source.row", page._selected, "instrument/2")
	await click("NextEvidence")
	check("source.wrap", page._selected, "instrument/1")
	check("persist", world.restore(world.research.snapshot()), true)
	page.present(world)
	var target: float = world.research.inspect(world).lull.at_s
	await click("JumpLull")
	check("at_lull", world.clock_s, target)
	check("ignition", world.ships.front().command("launch"), true)
	await click("Jump1")
	await click("Record")
	await click("Jump60")
	await click("CurateAll")
	await click("PaperTrial")
	await activate("Publish")
	check("launch_test", world.research.state.publications.has("trial"), true)
	await inspect("trial")
	await click("NextInstrument")
	check("instrument.light", page._sensor, "light")
	await click("NextProfile")
	check("profile.fine", world.research.state.profile, "fine")
	await click("Record")
	check("bytes", world.network.state.observations["instrument/4"].size_bytes, 262144)
	await click("PrevProfile")
	await click("NextInstrument")
	check("instrument.height", page._sensor, "height")
	await click("Record")
	check("five_records", world.research.state.recorded.size(), 5)
	check("source.page", page.get_node("Evidence0").get_meta("id"), "instrument/5")
	await click("PrevEvidence")
	check("source.page_back", page.get_node("Evidence0").get_meta("id"), "instrument/1")
	await click("History")
	check("latest", page._serial, 12)
	await click("NextHistory")
	check("earliest", page._serial, 1)
	await click("Entry1")
	check("history.row", page._serial, 3)
	await inspect("history")
	await click("PrevHistory")
	await click("ShowEvidence")
	check("source.follow", page._selected, "instrument/1")
	world.advance(1400.0)
	check("recovery.orbit", world.ships.front().state.phase, "orbit")
	check("recovery.deorbit", world.ships.front().command("return"), true)
	world.advance(4000.0)
	check("recovery.landed", world.ships.front().state.phase, "landed")
	world.site.taken["glass"] = 1.2
	world.sorties[0].returned["glass"] = 1.2
	page.present(world)
	await click("Evidence0")
	await click("Curate")
	await click("PaperCore")
	await click("Publish")
	check("core", world.research.state.publications.has("core"), true)
	await inspect("sample")
	await click("PaperForecast")
	await click("SeePaper")
	check("open_paper", page._serial, 5)
	await click("History")
	world.network.submit("flight-1", "load", ["science", 20.0, 0, false])
	page.present(world)
	check("unpowered", page.get_node("Record").disabled, true)
	check("feedback", notes.has("Cairn wind clock published."), true)
	print("DONE ", count)
	quit(1 if failures else 0)
