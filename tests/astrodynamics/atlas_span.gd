extends "res://tests/astrodynamics/atlas_delay.gd"
## A ruler press chooses a fraction of the edited forecast. Advance must
## keep that pin even when it takes keyboard focus from a numeric field.
const SPAN_ERROR := "Enter a positive forecast duration in seconds."
var span_field: LineEdit
var inspection: Label
var presses := 0


func check(id: String, actual: Variant, expected: Variant) -> void:
	super.check("span." + id, actual, expected)


func _aim(tag: String, control: Control) -> Vector2:
	var point := control.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = point
	move.global_position = point
	root.push_input(move, true)
	await process_frame
	check(tag + ".aim", control.is_visible_in_tree() and root.gui_get_hovered_control() == control
		and control.get_global_rect().get_center() == point, true)
	return point


func _midpoint(tag: String, span: float, notice: String) -> void:
	var delay := span / 2.0
	var stamp := "+1m 00s" if delay == 60.0 else "+12.0 s"
	check(tag + ".pin", [atlas.pinned, atlas.cursor_s, atlas.delay_s()], [true, delay, delay])
	check(tag + ".scale", [atlas.span_s, atlas.end_s, span_field.text, span_field.has_focus()],
		[span, span, String.num(span, 4), false])
	check(tag + ".visible", [delay_field.text, inspection.text, delay_field.has_focus(), advance.disabled],
		[String.num(delay, 4), "PIN    " + stamp, false, false])
	check(tag + ".warning", atlas.warning, notice)


func _scrub_span(tag: String) -> void:
	# Measure the controls from their own starting ticks even if an earlier
	# Advance moved the ship by the wrong amount.
	var ship = line.active()
	var tick: int = ship.state.tick
	var fuel: float = ship.state.fuel_kg
	var start := line.clock_s
	var before := var_to_bytes(app.session.snapshot())
	var offset := jumps.size()
	var clicked := presses
	await _replace(tag + ".full", PANEL + "Span", "120")
	await press(KEY_ENTER)
	await _pin(tag + ".prior", "8", 8.0)
	check(tag + ".start", [atlas.span_s, atlas.end_s, span_field.text, delay_field.text, atlas.warning],
		[120.0, 120.0, "120.0", "8.0", ""])

	var edit := "1e-" if tag == "invalid" else "24"
	var span := 120.0 if tag == "invalid" else 24.0
	var notice := SPAN_ERROR if tag == "invalid" else ""
	var submitted := tag == "enter"
	await _replace(tag + ".edit", PANEL + "Span", edit)
	if submitted:
		await press(KEY_ENTER)
	var at := await _aim(tag + ".ruler", atlas.console.get_node("Ruler"))
	check(tag + ".input", [span_field.has_focus(), span_field.text, atlas.span_s, atlas.end_s, atlas.delay_s(), atlas.warning],
		[not submitted, "24.0" if submitted else edit, 24.0 if submitted else 120.0, 24.0 if submitted else 120.0, 8.0, ""])
	for down in [true, false]:
		_edge(at, down)
		await process_frame
		_midpoint(tag + (".down" if down else ".up"), span, notice)
	check(tag + ".passive", jumps.size() == offset and not deck.busy() and deck.rate == 0.0
		and var_to_bytes(app.session.snapshot()) == before, true)
	if tag == "pending":
		await capture("atlas_span_midpoint")

	at = await _aim(tag + ".advance", advance)
	_edge(at, true)
	await process_frame
	_midpoint(tag + ".held", span, notice)
	check(tag + ".waiting", advance.is_pressed() and presses == clicked and jumps.size() == offset
		and not deck.busy() and deck.rate == 0.0 and var_to_bytes(app.session.snapshot()) == before, true)
	if tag == "pending":
		await capture("atlas_span_held")
	_edge(at, false)
	var delay := span / 2.0
	check(tag + ".request", [presses - clicked, jumps.slice(offset)], [1, [delay]])
	check(tag + ".goal", [deck.busy(), deck._goal - start, line.clock_s - start], [true, delay, 0.0])
	check(tag + ".release", [var_to_bytes(app.session.snapshot()) == before, atlas.warning], [true, ""])
	await _wait()
	await physics_frame
	await process_frame
	if tag == "pending":
		check(tag + ".clock", [line.clock_s, ship.state.tick], [432.0, 51840])
		await capture("atlas_span_settled")
	else:
		check(tag + ".clock", [line.clock_s - start, ship.state.tick - tick], [delay, int(delay * 120)])
	check(tag + ".once", [presses - clicked, jumps.slice(offset), ship.state.partial_tick, deck.rate, deck.busy()],
		[1, [delay], 0.0, 0.0, false])
	check(tag + ".flight", deck.pages.current == atlas and line.active() == ship and line.control_owner() == owner
		and ship.state.fuel_kg == fuel and not line.burns().active() and line.burns().snapshot() == schedule, true)


func _journey() -> void:
	await _parking()
	if failed or not await _chart("local"):
		return
	span_field = atlas.console.get_node("Span")
	delay_field = atlas.console.get_node("Time")
	inspection = atlas.console.get_node("Inspection")
	advance = atlas.console.get_node("Advance")
	check("ready", owner == "manual" and atlas.coast.pending_s == 0.0 and inspection.is_visible_in_tree()
		and delay_field.is_visible_in_tree() and atlas.advance.is_connected(Callable(deck, "advance")), true)
	atlas.advance.connect(func(seconds): jumps.append(seconds))
	advance.pressed.connect(func(): presses += 1)
	atlas.play_requested.connect(func(_on): commands.append("play"))
	atlas.plan_requested.connect(func(_epoch, _peer): commands.append("plan"))
	atlas.proposal_requested.connect(func(_proposal): commands.append("review"))
	for tag in ["pending", "enter", "invalid"]:
		await _scrub_span(tag)
	check("other_commands", commands, [])
