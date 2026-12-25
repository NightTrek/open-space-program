extends SceneTree

const Page = preload("res://client/campaign/desk.gd")
const Cases = preload("res://tests/campaign.gd")

var world := Cases.Cooperative.new()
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
	print("CASE ", JSON.stringify({"id": "CAMPAIGN_UI." + id, "ok": ok, "expected": expected,
		"actual": actual, "tolerance": 0.0}))


func _initialize() -> void:
	run.call_deferred()


func _jump(seconds: float) -> void:
	world.advance_service(seconds)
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


func type_in(id: String, digits: String) -> void:
	var field := page.get_node(id) as LineEdit
	field.grab_focus()
	await process_frame
	field.select_all()
	for c in digits:
		for down in [true, false]:
			var event := InputEventKey.new()
			event.pressed = down
			event.unicode = c.unicode_at(0)
			event.keycode = event.unicode as Key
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
			capture.save_png("user://campaign-" + id + ".png")


func run() -> void:
	root.add_child(page)
	page.navigate.connect(func(id: String): pages.append(id))
	page.message.connect(func(copy: String): notes.append(copy))
	page.jump.connect(_jump)
	page.present(world)
	await inspect("open")
	await click("GoHome")
	await click("GoYard")
	check("no_flight", page.get_node("GoFlight").disabled, true)
	await type_in("Opening", "500.123")
	await click("Start")
	check("start", world.campaign.state.started, true)
	check("capital", world.campaign.state.cash_mcr, 500123)
	await inspect("no_ship")
	await click("FirstBuild")
	await click("Order")
	check("shortfall", world.campaign.state.cash_mcr, -223977)
	await inspect("building")
	await click("JumpReady")
	check("time", world.fleet.clock_s, 450.0)
	check("ready", page.get_node("Collect").visible, true)
	await click("Collect")
	check("commission", world.fleet.ships.size(), 1)
	check("settled", world.campaign.state.committed_mcr, 0)
	await click("Order")
	await click("CancelOrder")
	check("refund", world.campaign.state.cash_mcr, -223977)
	await click("PrevBuild")
	check("order_prev", page._order_id, "build/1")
	await click("NextBuild")
	check("order_next", page._order_id, "build/2")
	await click("ToServices")
	await click("Book")
	check("book", world.campaign.state.jobs.size(), 1)
	await inspect("service")
	await click("NextOffer")
	await click("NoDeadline")
	await activate("Book")
	check("open_contract", world.campaign.state.jobs["service/2"].deadline_s, -1.0)
	await click("PrevJob")
	check("job_prev", page._job_id, "service/1")
	await click("GoFlight")
	await click("GoRoutes")
	check("navigation", pages, ["Home", "Yard", "Flight", "Routes"])
	world.command("launch")
	world.advance_service(500)
	page.present(world)
	check("paid", world.campaign.state.jobs["service/1"].status, "paid")
	await click("ViewReceipt")
	check("timeline", page._tab, "Timeline")
	check("receipt", world.campaign.state.journal[page._entry - 1].id, "close/service/1")
	await inspect("receipt")
	await click("NextEntry")
	check("history_wrap", page._entry, 1)
	await click("PrevEntry")
	check("history_back", page._entry, world.campaign.state.journal.size())
	await click("Row1")
	check("history_pick", page._entry, world.campaign.state.journal.size() - 1)
	await click("Accounts")
	await type_in("Advance", "20.005")
	await click("Loan")
	check("principal", world.campaign.state.debt_mcr, 20005)
	await type_in("Advance", "3.015")
	await click("Repay")
	check("repayment", world.campaign.state.debt_mcr, 16990)
	check("inspect_away", page.get_node("Inspect").disabled, true)
	world.command("return")
	world.advance_service(4000)
	page.present(world)
	await inspect("inspection")
	await click("Inspect")
	check("inspect_paid", world.campaign.state.rebates_mcr > 0, true)
	check("once", page.get_node("Inspect").disabled, true)
	check("restore", world.restored(), true)
	page.present(world)
	await click("NextOffer")
	await type_in("Deadline", "0.125")
	await click("Book")
	await click("JumpDeadline")
	check("inclusive", world.campaign.state.jobs["service/3"].status, "open")
	await click("JumpDeadline")
	check("expired", world.campaign.state.jobs["service/3"].status, "expired")
	await inspect("missed")
	await click("NextJob")
	check("job_next", page._job_id, "service/1")
	await click("PrevOffer")
	await click("Book")
	await click("Cancel")
	check("release", world.campaign.state.jobs["service/4"].status, "cancelled")
	await click("Enrollment")
	check("auto_off", world.campaign.state.enrolled, false)
	world.add(Cases.Yard.preset(1))
	page.present(world)
	await click("Adopt")
	check("charged", world.campaign.state.assets.has("flight-2"), true)
	await click("Enrollment")
	check("auto_on", world.campaign.state.enrolled, true)
	check("feedback", notes.size() > 10, true)
	print("DONE ", count)
	quit(1 if failures else 0)
