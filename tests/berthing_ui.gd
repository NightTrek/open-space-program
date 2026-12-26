extends SceneTree
## The host owns the two physical hulls. Only signals may change them.
const Pair = preload("res://core/berthing/pair.gd")
const DISPLAY := "res://client/berthing/view.gd"
const Wire = preload("res://core/storage/wire.gd")
var pair
var page
var running := false
var actions := []
var closed := false
var count := 0
var failed := false


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	failed = failed or not ok
	count += 1
	print("CASE ", JSON.stringify({"id": "BERTH_UI." + id, "ok": ok, "actual": actual, "expected": expected}))


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	var phase := args[0] if args else "all"
	var available := ResourceLoader.exists(DISPLAY)
	check(phase+".entry",available,true)
	if available:
		page = load(DISPLAY).new()
		page.position = Vector2(0,76)
		page.size = Vector2(1280,724)
		root.add_child(page)
		page.command_requested.connect(command)
		page.play_requested.connect(play)
		page.advance.connect(step)
		page.back.connect(func():closed=true)
		await process_frame
		if phase in ["all","berthing_ui"]:
			await cameras()
			await controls()
		if phase in ["all","berthing_path"]:
			await path()
		if phase in ["all","berthing_pilot"]:
			await pilot()
	print("DONE ",count)
	quit(1 if failed else 0)


func refresh(issue := "") -> void:
	page.present(pair,running,issue)


func command(action: String, args: Dictionary) -> void:
	actions.append([action,args])
	var ok: bool = pair.command(action,args)
	refresh("" if ok else pair.reason)


func step(seconds: float) -> void:
	var ok: bool = pair.advance(seconds)
	refresh("" if ok else pair.reason)


func play(enabled: bool) -> void:
	running = enabled
	refresh()


func control(id: String) -> Control:
	return page.find_child(id,true,false)


func key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = down
	root.push_input(event,true)


func press(code: Key) -> void:
	key(code,true)
	key(code,false)


func mouse(at: Vector2, button: MouseButton, down: bool, twice := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = at
	event.button_index = button
	event.pressed = down
	event.double_click = twice
	root.push_input(event,true)


func center(id: String) -> Vector2:
	return control(id).get_global_rect().get_center()


func click(id: String) -> void:
	var at := center(id)
	mouse(at,MOUSE_BUTTON_LEFT,true)
	mouse(at,MOUSE_BUTTON_LEFT,false)


func drag(at: Vector2, by: Vector2, button := MOUSE_BUTTON_LEFT) -> void:
	mouse(at,button,true)
	var e := InputEventMouseMotion.new()
	e.position = at+by
	e.relative = by
	e.button_mask = 1 if button==MOUSE_BUTTON_LEFT else 2
	root.push_input(e,true)
	mouse(at+by,button,false)


func enter(id: String, text: String) -> void:
	var field: LineEdit = control(id)
	field.grab_focus()
	field.select_all()
	for token in text:
		for down in [true,false]:
			var e := InputEventKey.new()
			e.keycode = token.to_upper().unicode_at(0)
			e.unicode = token.unicode_at(0)
			e.pressed = down
			root.push_input(e,true)
	press(KEY_ESCAPE)


func jump(seconds: String) -> void:
	enter("Interval",seconds)
	click("Advance")
	await process_frame


func capture(tag: String) -> void:
	await process_frame
	if DisplayServer.get_name()=="headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image().get_region(Rect2i(page.get_global_rect()))
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("png."+tag,frame.save_png("res://reports/berth_"+tag+".png"),OK)
	for i in 2:
		var shades := {}
		var lights := 0
		var dark := 0
		for x in range(27 if not i else 927,889 if not i else 1250,4):
			for y in range(85,593,4):
				var color := frame.get_pixel(x,y)
				shades[color.to_rgba32()] = true
				var l := color.get_luminance()
				lights += int(l>0.46)
				dark += int(l<0.24)
		check("band."+tag+".%d"%i,lights>38 and dark>150 and shades.size()>110,true)


func cameras() -> void:
	pair = Pair.demo()
	var saved: Array = [pair.primary.snapshot(),pair.target.snapshot()]
	refresh()
	await process_frame
	check("mounted",page.is_visible_in_tree() and page.position==Vector2(0,76),true)
	check("exterior",page.camera_name(),"Exterior")
	check("ports",control("Ports")!=null,true)
	check("guide",control("Guide")!=null,true)
	check("clock",control("Advance")!=null,true)
	var eye = page.eye
	check("actors",eye.hulls.size(),2)
	for i in 2:
		var face: Dictionary = page.reading.a if not i else page.reading.b
		var actor = eye.hulls[i]
		var craft = pair.primary if not i else pair.target
		check("parts.%d"%i,actor.parts.size(),craft.state.parts.size())
		var a: Vector2 = eye.project(i)
		check("visible.%d"%i,Rect2(Vector2.ZERO,eye.size).has_point(a),true)
		var shell = actor.parts[face.id]
		check("hatch.%d"%i,shell.has_node("Hatch"),true)
		var pose: Vector3 = shell.global_position
		check("origin.%d"%i,pose.distance_to(eye.faces[i].origin)<shell.get_aabb().size.y,true)
	check("metres",absf(eye.faces[1].origin.length()-page.reading.distance_m)<0.00001,true)
	await capture("exterior")
	var initial: Vector2 = eye.project(1)
	var at := center("Observer")
	drag(at,Vector2(100,33))
	check("orbit",initial.distance_to(eye.project(1))>5.0,true)
	var rotated: Vector2 = eye.project(1)
	refresh()
	check("stable",rotated.is_equal_approx(eye.project(1)),true)
	drag(at,Vector2(40,24),MOUSE_BUTTON_RIGHT)
	check("pan",rotated.distance_to(eye.project(1))>5.0,true)
	mouse(at,MOUSE_BUTTON_WHEEL_UP,true)
	mouse(at,MOUSE_BUTTON_WHEEL_UP,false)
	check("zoom",eye.zoom>1.0,true)
	click("Fit")
	check("fit",initial.is_equal_approx(eye.project(1)),true)
	click("Port")
	check("optical",page.camera_name(),"Port")
	check("fixed",eye.camera.basis.z.dot(-eye.faces[0].basis.y)>0.99999,true)
	check("hidden_chaser",not eye.hulls[0].visible,true)
	check("boresight",eye.project(0).distance_to(eye.size*0.5)<0.01,true)
	await capture("optic")
	press(KEY_C)
	check("scope",page.camera_name(),"Instruments")
	check("readout",page.ui.labels.Gap.text,"40.00 m")
	check("brake_estimate",page.reading.braking_mps2>0.0,true)
	await capture("scope")
	press(KEY_C)
	check("chase",page.camera_name(),"Chase")
	check("both_visible",eye.project(0).is_finite() and eye.project(1).is_finite(),true)
	await capture("chase")
	press(KEY_C)
	check("cycle",page.camera_name(),"Exterior")
	check("passive",[pair.primary.snapshot(),pair.target.snapshot()]==saved,true)
	pair = Pair.demo(true)
	refresh()
	click("Ports")
	check("chooser",page.collars.visible,true)
	check("station",page.reading.prescribed,true)
	check("single",page.collars.get_node("ChaserNext").disabled,true)
	var current: int = page.reading.b.id
	click("TargetNext")
	check("selection_preview",page.reading.b.id,current)
	await capture("ports")
	click("UsePorts")
	check("requested",actions.back()[0],"ports")
	check("switched",page.reading.b.id!=current,true)
	check("real_collar",page.reading.b.side,"bottom")
	click("Ports")
	press(KEY_ESCAPE)
	check("escape_picker",not page.collars.visible and not closed,true)


func controls() -> void:
	pair = Pair.demo()
	refresh()
	check("manual",page.reading.mode,"manual")
	press(KEY_G)
	check("guide_command",page.reading.mode,"guide")
	enter("Gain","40")
	key(KEY_W,true)
	check("takeover",page.reading.mode,"manual")
	check("fraction",page.reading.controls.up,0.4)
	key(KEY_S,true)
	check("opposite",page.reading.controls.up,0.0)
	key(KEY_S,false)
	check("held",page.reading.controls.up,0.4)
	key(KEY_W,false)
	check("released",page.reading.controls.up,0.0)
	key(KEY_RIGHT,true)
	check("attitude",page.reading.controls.yaw,0.4)
	key(KEY_RIGHT,false)
	check("attitude_release",page.reading.controls.yaw,0.0)
	press(KEY_SPACE)
	check("play",running,true)
	mouse(center("In"),MOUSE_BUTTON_LEFT,true)
	check("live_pointer",page.reading.controls.forward,0.4)
	mouse(center("In"),MOUSE_BUTTON_LEFT,false)
	check("pointer_released",page.reading.controls.forward,0.0)
	click("Play")
	check("pause",running,false)
	click("Left")
	check("latched",page.reading.controls.right,-0.4)
	var fuel: float = page.reading.fuel_kg
	var speed: float = page.reading.right_mps
	await jump("0.5")
	check("elapsed",page.reading.elapsed_s,0.5)
	check("real_jet",page.reading.fuel_kg<fuel and page.reading.thrust_n>0.0,true)
	check("real_speed",page.reading.right_mps<speed,true)
	click("Zero")
	check("neutral",page.reading.controls,Pair.NEUTRAL)
	enter("StandOff","11.5")
	click("Hold")
	check("hold",page.reading.mode,"hold")
	check("hold_setpoint",page.reading.hold_m,11.5)
	press(KEY_B)
	check("brake",page.reading.mode,"brake")
	click("Retreat")
	check("retreat",page.reading.mode,"retreat")
	check("retreat_setpoint",page.reading.hold_m,11.5)
	var before := actions.size()
	enter("StandOff","bad")
	click("Hold")
	check("invalid_gap",actions.size(),before)
	await jump("-2")
	check("invalid_step",page.reading.elapsed_s,0.5)
	enter("Gain","105")
	click("In")
	check("invalid_authority",actions.size(),before)
	enter("Gain","70")
	key(KEY_A,true)
	press(KEY_SPACE)
	page.hide()
	check("hidden_pause",running,false)
	check("hidden_neutral",page.reading.controls,Pair.NEUTRAL)
	before = actions.size()
	press(KEY_G)
	check("hidden_keys",actions.size(),before)
	page.show()
	pair = Pair.demo()
	refresh()
	check("new_pair",control("Gain").text=="100" and control("StandOff").text.is_empty(),true)
	press(KEY_ESCAPE)
	check("return",closed,true)


func reload_pair(tag: String) -> void:
	var raw = Wire.decode(JSON.parse_string(JSON.stringify(Wire.encode(pair.snapshot()))))
	var next := Pair.new()
	check(tag+".read",next.restore(raw),true)
	if not next.primary:
		return
	var before: Dictionary = pair.view()
	pair = next
	refresh()
	check(tag+".detail",page.reading==before,true)
	check(tag+".actors",is_same(page.eye.hulls[0].rows,pair.primary.state.parts),true)


func path() -> void:
	pair = Pair.demo()
	refresh()
	check("fresh_controls",control("Gain").text=="100" and control("StandOff").text.is_empty(),true)
	click("Guide")
	await jump("12")
	check("guided",page.reading.mode,"guide")
	check("near",page.reading.gap_m>0.0 and page.reading.gap_m<40.0,true)
	check("power",page.reading.used_kg>0.0,true)
	check("steering",page.reading.lateral_m<page.reading.capture_m,true)
	check("jet_model",page.eye.hulls[0].jets.values().any(func(jet):return jet.visible),true)
	await capture("closing")
	reload_pair("guided_restore")
	click("Port")
	await jump("2.5")
	check("close",page.reading.gap_m>0.0 and page.reading.gap_m<0.25,true)
	check("aligned",page.reading.margin_m>0.0,true)
	check("coincident",page.eye.project(1).distance_to(page.eye.project(0))<1.0,true)
	check("release_disabled",control("Release").disabled,true)
	await capture("face")
	await jump("0.5")
	check("lock",page.reading.locked,true)
	check("burned",pair.primary.state.burned_kg>0.0,true)
	check("impulse",page.reading.impulse_ns>0.0,true)
	check("loss",page.reading.dissipated_j>0.0,true)
	check("lock_once",page.reading.events.filter(func(e):return e.kind=="Locked").size(),1)
	check("lock_controls",control("Guide").disabled and not control("Release").disabled,true)
	var before := actions.size()
	press(KEY_G)
	key(KEY_R,true)
	key(KEY_R,false)
	check("interlock",actions.size(),before)
	click("Exterior")
	await capture("locked")
	reload_pair("joint_restore")
	check("locked_restored",not control("Release").disabled and control("Guide").disabled,true)
	click("Ports")
	check("ports_locked",control("UsePorts").disabled,true)
	click("Close")
	var gap: float = page.reading.gap_m
	await jump("3.5")
	check("joint",absf(page.reading.gap_m-gap)<1e-6,true)
	var fuel: float = page.reading.fuel_kg
	click("Release")
	check("undock",page.reading.locked,false)
	check("separating",page.reading.closure_mps<0.0,true)
	check("memory",page.reading.events.back().kind,"Released")
	await jump("2")
	check("clear",page.reading.gap_m>0.0,true)
	check("release_budget",page.reading.fuel_kg,fuel)
	click("Return")
	check("back",closed,true)


func pilot() -> void:
	var start := {"gap_m":0.14,"yaw_deg":0.0,"pitch_deg":0.0,"roll_deg":0.0,
		"up_m":0.0,"right_m":0.0,"up_mps":0.0,"right_mps":0.0,"closure_mps":0.0}
	pair = Pair.demo(false,start)
	refresh()
	enter("Gain","50")
	click("In")
	await jump("0.25")
	check("manual_power",page.reading.mode=="manual" and page.reading.used_kg>0.0,true)
	check("manual_closure",page.reading.closure_mps>0.0,true)
	click("Zero")
	await jump("2.0")
	check("manual_lock",page.reading.locked,true)
	check("no_guide",page.reading.events.any(func(e):return e.kind=="Guide"),false)
	start.right_m = 2.2
	start.closure_mps = 0.35
	pair = Pair.demo(false,start)
	refresh()
	await jump("1")
	check("missed",page.reading.gap_m<0.0,true)
	check("no_hit",page.reading.impulse_ns,0.0)
	check("miss_event",page.reading.events.back().kind,"Missed")
	check("retry",page.ui.labels.Hint.text.contains("Retreat"),true)
	await capture("missed")
	enter("StandOff","3")
	click("Retreat")
	await jump("5")
	check("recovery",page.reading.mode,"retreat")
	check("ahead",page.reading.gap_m>0.0,true)
	press(KEY_G)
	await jump("12")
	check("second_attempt",page.reading.locked,true)
	check("second_once",page.reading.events.filter(func(e):return e.kind=="Locked").size(),1)

	start.right_m = 0.0
	start.gap_m = 0.10
	start.closure_mps = 3.0
	pair = Pair.demo(true,start)
	refresh()
	check("fast_warning",page.ui.labels.Hint.text.contains("stopping"),true)
	await jump("0.3")
	check("rebound",page.reading.status,"Rebounded")
	check("unlocked",page.reading.locked,false)
	check("momentum",page.reading.impulse_ns>0.0 and page.reading.closure_mps<0.0,true)
	pair = Pair.demo(false,{"activate":false})
	refresh()
	check("cold_cue",page.ui.labels.Hint.text.contains("activate"),true)
	pair = Pair.demo(false,{"fill":0.00005})
	refresh()
	click("Guide")
	await jump("0.25")
	check("dry_consumed",page.reading.fuel_kg,0.0)
	check("dry_warning",page.ui.labels.Hint.text.contains("monopropellant"),true)
	check("dry_recovery",page.ui.labels.Hint.text.contains("switch"),true)
	await capture("dry")
