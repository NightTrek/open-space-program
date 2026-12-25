extends "res://tests/program.gd"
## Run bay_build, bay_orbit and bay_return as separate Godot processes
## sharing one temporary HOME. All commands pass through production controls.

const Yard = preload("res://core/yard/yard.gd")
const Bay = preload("res://client/bay/view.gd")
const PHASES := ["bay_build", "bay_orbit", "bay_return"]
var bay: Bay


func select(index: int, kind: String) -> void:
	var point := bay.part_point(index, kind)
	for down in [true, false]:
		var mouse := InputEventMouseButton.new()
		mouse.button_index = MOUSE_BUTTON_LEFT
		mouse.position = point
		mouse.pressed = down
		root.push_input(mouse, true)
		await process_frame
	check("bay.pick." + kind, bay.kind, kind)


func blueprint() -> Dictionary:
	var draft := Yard.default_design()
	draft.stages[0] = Yard.make_stage(1, "anchor", "cistern")
	draft.cargo_id = "survey"
	draft.payload_kg = Yard.POD_KG + Yard.CARGO.survey.kg
	return draft


func build() -> void:
	await click("Nav/Yard")
	await click("Yard/Preset0")
	check("bay.page", app.page, "Yard")
	await click("Yard/Bay/Expand")
	check("bay.large", bay.expanded, true)
	await click("Yard/Bay/Spread")
	await select(0, "Engine")
	await click("Yard/Bay/Next")
	await select(0, "Tank")
	await click("Yard/Bay/Next")
	await select(-1, "Payload")
	await click("Yard/Bay/Next")
	check("bay.build", app.world.draft, blueprint())
	check("bay.empty_fleet", app.world.ships.size(), 0)
	await click("Yard/Bay/Mass")
	check("bay.mass", bay.layout.wet_kg, Yard.stats(blueprint()).wet_kg)
	await capture("bay_build")
	await click("Nav/Save")
	check("bay.record", FileAccess.file_exists(app.slot), true)


func archived_blueprint() -> Dictionary:
	# JSON decodes even whole-number fields as floats. Compare exactly
	# against the same representation after crossing a process boundary.
	return JSON.parse_string(JSON.stringify(blueprint(), "", true, true))


func orbit() -> void:
	await click("Nav/Restore")
	check("bay.read", app.world.draft, archived_blueprint())
	check("bay.no_launch", app.world.ships.size(), 0)
	await click("Nav/Yard")
	check("bay.compact", not bay.expanded and bay.is_visible_in_tree(), true)
	check("bay.import", [bay.layout.parts[0].id, bay.layout.parts[1].id, bay.layout.parts[-1].id],
		["anchor", "cistern", "survey"])
	await click("Yard/Launch")
	check("bay.flying", app.page == "Flight" and app.world.active() != null, true)
	if not app.world.active():
		return
	check("bay.vehicle", app.world.design(), archived_blueprint())
	check("bay.payload", app.world.active().state.design.payload_kg, 1200)
	await click("Flight/Jump")
	var state: Dictionary = app.world.active().state
	check("bay.orbit", state.phase, "orbit")
	check("bay.bound", state.periapsis_m > 0 and is_finite(state.apoapsis_m), true)
	check("bay.separation", state.stage, 1)
	await capture("bay_orbit")
	await click("Nav/Save")
	check("bay.backup", FileAccess.file_exists(app.slot + ".bak"), true)


func recover() -> void:
	await click("Nav/Restore")
	check("bay.fleet", app.world.ships.size(), 1)
	if not app.world.active():
		return
	check("bay.returning", app.world.active().state.phase, "orbit")
	check("bay.flight_read", app.world.design(), archived_blueprint())
	await click("Nav/Yard")
	await click("Yard/Preset1")
	check("bay.revision", app.world.draft, Yard.preset(1))
	check("bay.isolated", app.world.design(), archived_blueprint())
	await click("Nav/Flight")
	await click("Flight/Return")
	await click("Flight/Jump")
	check("bay.landed", app.world.active().state.phase, "landed")
	check("bay.arrived", app.world.active().state.design.payload_kg, 1200)
	check("bay.returning.plan", app.world.design(), archived_blueprint())
	await capture("bay_return")


func run() -> void:
	var args := OS.get_cmdline_user_args()
	var phase := args[0] if not args.is_empty() else ""
	if phase not in PHASES:
		check("bay.phase", phase, PHASES)
		quit(1)
		return
	app = load(ProjectSettings.get_setting("application/run/main_scene")).instantiate()
	app.slot = "user://test-bay-flight.json"
	root.add_child(app)
	await process_frame
	bay = app.get_node_or_null("Yard/Bay")
	if not bay or (phase != "bay_build" and not FileAccess.file_exists(app.slot)):
		check("bay.previous." + phase, false, true)
		quit(1)
		return
	match phase:
		"bay_build": await build()
		"bay_orbit": await orbit()
		"bay_return": await recover()
	print("DONE ", count)
	quit(1 if failed else 0)
