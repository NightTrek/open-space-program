extends SceneTree
## The scene can request an operation. The host alone runs commands and time.
const Desk = preload("res://client/maneuvers/desk.gd")
const Craft = preload("res://core/rigid/craft.gd")
const Queue = preload("res://core/maneuvers/queue.gd")
const F = Craft.F
const R := 1800000.0
const MU := 2.4e13
var checks := 0
var failures := 0
var desk
var ship: Craft
var target: Craft
var burns: Queue
var playing := false
var actions := []
var closed := false


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual==expected if tolerance==0.0 else absf(actual-expected)<=tolerance
	checks += 1
	failures += int(not ok)
	print("CASE ",JSON.stringify({"id":"BURNUI."+id,"ok":ok,"actual":actual,"expected":expected,"tolerance":tolerance}))


func vehicle(name: String, radius: float, phase: float) -> Craft:
	var parts := []
	for spec in [["pod",0.0],["carousel",-1.25],["flask",-2.25],["wren",-3.60]]:
		parts.append({"id":parts.size()+1,"parent":parts.size(),"part_id":spec[0],
			"transform":Transform3D(Basis.IDENTITY,Vector3.UP*spec[1]),"fill":1.0})
	var speed := sqrt(MU/radius)
	var initial := {"position_m":[0.0,radius*cos(phase),-radius*sin(phase)],
		"velocity_mps":[0.0,-speed*sin(phase),-speed*cos(phase)],
		"attitude_q":F.spin(F.IDENTITY,[-1.0,0.0,0.0],PI/2+phase)}
	var craft := Craft.new()
	if not craft.configure({"name":name,"parts":parts},initial):
		push_error(craft.reason)
	craft.stage()
	return craft


func refresh(note := "") -> void:
	desk.present(ship,burns,[ship,target],playing,note)


func command(action: String, args: Dictionary) -> void:
	actions.append(action)
	var ok := burns.command(ship,action,args)
	refresh("" if ok else burns.reason)


func step(seconds: float) -> void:
	var ok := burns.advance(ship,seconds)
	target.advance(seconds)
	refresh("" if ok else burns.reason)


func play(value: bool) -> void:
	playing = value
	refresh()


func mouse(at: Vector2, key: MouseButton, press: bool, twice := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = at+desk.global_position
	event.button_index = key
	event.pressed = press
	event.double_click = twice
	root.push_input(event,true)


func move(at: Vector2, delta := Vector2.ZERO) -> void:
	var e := InputEventMouseMotion.new()
	e.position = at+desk.global_position
	e.relative = delta
	root.push_input(e,true)


func click(at: Vector2) -> void:
	mouse(at,MOUSE_BUTTON_LEFT,true)
	mouse(at,MOUSE_BUTTON_LEFT,false)


func drag(at: Vector2, delta: Vector2, key := MOUSE_BUTTON_LEFT) -> void:
	mouse(at,key,true)
	move(at+delta,delta)
	mouse(at+delta,key,false)


func control(id: String) -> Control:
	return desk.find_child(id,true,false)


func tap(id: String) -> void:
	click(control(id).get_global_rect().get_center()-desk.global_position)


func enter(id: String, text: String) -> void:
	var field: LineEdit = control(id)
	field.grab_focus()
	field.select_all()
	for token in text:
		for down in [true,false]:
			var key := InputEventKey.new()
			key.keycode = token.to_upper().unicode_at(0)
			key.unicode = token.unicode_at(0)
			key.pressed = down
			root.push_input(key,true)
	field.release_focus()


func settle() -> void:
	await process_frame
	while desk.busy():
		await process_frame


func capture(tag: String) -> void:
	await settle()
	if DisplayServer.get_name()=="headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image().get_region(Rect2i(desk.get_global_rect()))
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("png."+tag,frame.save_png("res://reports/maneuver_"+tag+".png"),OK)
	var shades := {}
	var stars := 0
	var bright := 0
	for y in range(90,550,3):
		for x in range(32,849,3):
			var c := frame.get_pixel(x,y)
			bright += int(c.get_luminance()>0.37)
			stars += int(c.get_luminance()<0.15)
			shades[c.to_rgba32()] = true
	check("detail."+tag,shades.size()>250 and stars>70 and bright>50,true)


func editing() -> void:
	var original := ship.snapshot()
	var others := target.snapshot()
	refresh()
	await settle()
	check("catalog",ship.state.parts.size(),4)
	check("coast",desk.trace.ok,true)
	check("mass",desk.reading.usable_kg>0.0,true)
	check("companion",desk.peers.size(),1)
	check("idle",not burns.active(),true)
	check("fit",desk.plot.zoom,1.0)
	await capture("start")
	var path: Array = desk.trace.points
	var point: Dictionary = path[floori(path.size()*0.16)]
	var at: Vector2 = desk.plot.project(point.position_m)
	move(at+desk.plot.position)
	check("hover",desk.plot.probe.get("epoch_s",-100.0),point.epoch_s,0.1)
	click(at+desk.plot.position)
	check("pick",desk.editing.epoch_s,point.epoch_s,0.1)
	check("pick.draft",burns.view(ship).nodes.size(),0)
	enter("Forward","72.125")
	enter("Outward","-11.375")
	enter("Normal","30.79")
	await settle()
	check("typed.forward",desk.editing.forward_mps,72.125)
	check("typed.outward",desk.editing.outward_mps,-11.375)
	check("typed.normal",desk.editing.normal_mps,30.79)
	check("projected",desk.trace.orbit.apo_m>200000.0,true)
	check("fuel",desk.trace.fuel_kg>0.0,true)
	check("projection.no_commit",burns.view(ship).nodes.is_empty(),true)
	await capture("axes")
	for key in ["forward_mps","outward_mps","normal_mps"]:
		var handle: Dictionary = desk.plot.handle(key)
		var before: float = desk.editing[key]
		drag(handle.at+desk.plot.position,handle.unit*24.0)
		await settle()
		check("drag."+key,absf(desk.editing[key]-before)>0.1,true)
	check("drag.no_commit",burns.view(ship).nodes.size(),0)
	tap("Apply")
	await settle()
	check("add",actions.back(),"add")
	check("one",burns.view(ship).nodes.size(),1)
	var id: String = burns.view(ship).nodes[0].id
	check("identity",desk.selected_id,id)
	var before := burns.snapshot()
	enter("Epoch","invalid")
	tap("Apply")
	check("bad",before==burns.snapshot(),true)
	enter("Epoch","20.0")
	enter("Forward","12.5")
	enter("Normal","0")
	enter("Outward","0")
	tap("Apply")
	await settle()
	check("edit",actions.back(),"edit")
	check("retained",burns.view(ship).nodes[0].id,id)
	check("numeric",burns.view(ship).nodes[0].forward_mps,12.5)
	tap("NewBurn")
	enter("Epoch","42")
	enter("Forward","-4.25")
	tap("Apply")
	await settle()
	check("pair",burns.view(ship).nodes.size(),2)
	tap("Remove")
	check("remove",burns.view(ship).nodes.size(),1)
	tap("Undo")
	check("undo",burns.view(ship).nodes.size(),2)
	tap("Undo")
	await settle()
	check("revert",burns.view(ship).nodes.size(),1)
	check("precise",burns.view(ship).nodes[0].forward_mps,12.5)
	tap("Clear")
	check("clear",burns.view(ship).nodes.is_empty(),true)
	tap("Undo")
	check("recover",burns.view(ship).nodes.front().id,id)
	check("craft.unchanged",ship.snapshot()==original,true)
	check("target.unchanged",target.snapshot()==others,true)
	await capture("queued")


func ruler() -> void:
	var bar: Control = desk.ui.ruler
	var center: Vector2 = bar.get_global_rect().get_center()-desk.global_position
	var saved := burns.snapshot()
	click(center)
	check("ruler.half",desk.editing.epoch_s,0.5*desk.span_s,1e-8)
	check("ruler.new",desk.selected_id,"")
	var tick := Vector2(20.0/desk.span_s*(bar.size.x-26.0)+13.0,36.0)
	var origin: Vector2 = bar.global_position-desk.global_position
	drag(origin+tick,Vector2(70.0,0))
	check("ruler.move",desk.editing.epoch_s>20.0,true)
	check("ruler.original",desk.selected_id,burns.view(ship).nodes.front().id)
	check("ruler.pending",burns.snapshot()==saved,true)
	click(origin+tick)
	await settle()
	check("ruler.restore",desk.editing.epoch_s,20.0)
	check("ruler.clean",desk.dirty,false)


func cameras() -> void:
	var at := Vector2(446,286)
	var before: Vector2 = desk.plot.project(ship.state.position_m)
	drag(at,Vector2(95,-58))
	var moved: Vector2 = desk.plot.project(ship.state.position_m)
	check("turn",moved.distance_to(before)>10,true)
	drag(at,Vector2(19,22),MOUSE_BUTTON_RIGHT)
	check("pan",desk.plot.project(ship.state.position_m).distance_to(moved+Vector2(19,22))<0.7,true)
	mouse(at,MOUSE_BUTTON_WHEEL_UP,true)
	check("zoom",desk.plot.zoom>1.0,true)
	var current: Vector2 = desk.plot.project(ship.state.position_m)
	var old_id: String = desk.selected_id
	refresh()
	check("stable.camera",current.is_equal_approx(desk.plot.project(ship.state.position_m)),true)
	check("stable.selection",desk.selected_id,old_id)
	desk.hide()
	mouse(at,MOUSE_BUTTON_WHEEL_DOWN,true)
	check("hidden",desk.plot.zoom>1.0,true)
	desk.show()
	tap("Fit")
	check("restore.camera",desk.plot.zoom,1.0)
	tap("View")
	check("face",desk.plot.camera_name(),"Plane")
	await capture("plane")
	tap("View")
	check("edge",desk.plot.camera_name(),"Edge")
	tap("Fit")
	check("reset",desk.plot.camera_name(),"Orbit")


func rehearsal() -> void:
	var original := ship.snapshot()
	var queue := burns.snapshot()
	enter("Horizon","bad")
	tap("Preview")
	check("preview.invalid",desk.working(),false)
	enter("Horizon","60")
	tap("Preview")
	check("preview.started",desk.working(),true)
	tap("Preview")
	check("preview.cancel",desk.working(),false)
	check("preview.source",ship.snapshot()==original and burns.snapshot()==queue,true)
	tap("Preview")
	await settle()
	check("preview.ended",not desk.busy(),true)
	check("preview.finite",desk.physical,true)
	check("preview.cost",desk.trace.fuel_kg>0.0,true)
	check("preview.no_touch",ship.snapshot()==original and burns.snapshot()==queue,true)
	var cost: float = desk.trace.fuel_kg
	await capture("simulation")
	tap("Arm")
	check("arm",burns.active(),true)
	tap("Play")
	check("run",playing,true)
	var old_zoom: float = desk.plot.zoom
	step(2.0)
	check("live.no_work",desk.busy(),false)
	check("live.clock",ship.state.elapsed_s,2.0,1e-8)
	check("live.camera",desk.plot.zoom,old_zoom)
	tap("Play")
	check("pause",playing,false)
	tap("ToNode")
	check("time.node",ship.state.elapsed_s,20.0,1e-6)
	enter("Interval","0.25")
	tap("Advance")
	await settle()
	var live: Dictionary = desk.reading.progress
	check("time.burn",live.get("started_s",-1.0)>=0.0 and live.get("achieved_mps",0.0)>0.0,true)
	if live:
		var remaining: float = live.left_mps
		var budget: float = ship.state.mass_kg * (1.0-exp(-remaining/desk.reading.exhaust_mps))
		check("live.remaining",remaining<12.5 and remaining>0.0,true)
		check("live.estimate",desk.trace.fuel_kg,budget,1e-8)
		check("live.budget",desk.ui.labels.budget.text.contains("%.2f m/s"%remaining),true)
		check("live.hint",desk.ui.labels.hint.text.contains("firing"),true)
		var checkpoint := burns.snapshot()
		var firing := ship.snapshot()
		tap("NewBurn")
		enter("Epoch","90")
		enter("Forward","2.25")
		await settle()
		check("live.draft",desk.trace.fuel_kg,budget,1e-8)
		tap("Preview")
		await settle()
		check("live.preview",desk.physical,true)
		check("live.rest",desk.trace.fuel_kg,cost-ship.state.burned_kg,1e-8)
		check("live.unchanged",burns.snapshot()==checkpoint and ship.snapshot()==firing,true)
		desk.pick_node(live.id)
	enter("Interval","9.75")
	tap("Advance")
	await settle()
	check("time.advance",ship.state.elapsed_s,30.0,1e-6)
	check("time.sync",target.state.elapsed_s,30.0,1e-6)
	check("time.done",not burns.active(),true)
	check("time.fuel",ship.state.burned_kg>0.0,true)
	check("time.rehearsed",ship.state.burned_kg,cost,1e-8)
	check("time.thrust",burns.view(ship).history[0].achieved_mps,12.5,0.001)
	tap("Results")
	await capture("flown")


func rendezvous() -> void:
	ship = vehicle("Aurora",R,0.0)
	var wide := OS.get_cmdline_user_args().has("hohmann")
	target = vehicle("Quay",2400000.0,deg_to_rad(32.672240)) if wide else vehicle("Quay",R+8000.0,0.002)
	burns = Queue.new()
	refresh()
	tap("Target")
	await process_frame
	enter("Depart","0" if wide else "60")
	enter("Duration","1951.520842" if wide else "610")
	var old := ship.snapshot()
	tap("Solve")
	check("transfer.worker",desk.working(),true)
	await settle()
	if not desk.solution:
		print("Transfer diagnostic  ",desk.warning)
	check("transfer.solved",desk.solution.get("ok",false),true)
	check("transfer.pair",desk.solution.get("nodes",[]).size(),2)
	check("transfer.measured",desk.solution.get("fuel_kg",0.0)>0.0,true)
	check("transfer.closest",desk.solution.get("distance_m",-1.0)>=0.0,true)
	check("transfer.speed",desk.solution.get("speed_mps",-1.0)>=0.0,true)
	check("transfer.plot",desk.trace.get("nodes",[]).size(),2)
	check("transfer.manual",not burns.active(),true)
	check("transfer.unchanged",ship.snapshot()==old and burns.view(ship).nodes.is_empty(),true)
	await capture("transfer")
	tap("UsePair")
	await settle()
	check("transfer.accept",burns.view(ship).nodes.size(),2)
	check("transfer.no_arm",not burns.active(),true)
	check("transfer.intent",actions.back(),"replace")
	check("transfer.editable",control("Undo").is_visible_in_tree(),true)
	tap("Undo")
	await settle()
	check("transfer.revert",burns.view(ship).nodes.is_empty(),true)
	tap("Target")
	tap("Solve")
	check("transfer.restarted",desk.working(),true)
	desk.present(ship,burns,[ship],false)
	await settle()
	check("transfer.cancelled",desk.working(),false)
	check("transfer.no_peer",control("Solve").disabled,true)
	check("transfer.empty",desk.solution.is_empty(),true)
	check("transfer.no_ghost",desk.trace.companion.is_empty(),true)
	tap("Return")
	check("return",closed,true)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	desk = Desk.new()
	desk.position = Vector2(0,76)
	desk.size = Vector2(1280,724)
	desk.command_requested.connect(command)
	desk.advance.connect(step)
	desk.play_requested.connect(play)
	desk.back.connect(func():closed=true)
	ship = vehicle("Aurora",R,0.0)
	target = vehicle("Quay",2400000.0,0.57)
	burns = Queue.new()
	root.add_child(desk)
	var args := OS.get_cmdline_user_args()
	if not args.has("maneuver_pair") and not args.has("hohmann"):
		await editing()
		await ruler()
		await cameras()
		await rehearsal()
	if not args.has("maneuver_ui"):
		await rendezvous()
	var expected := 0
	if not args.has("maneuver_pair") and not args.has("hohmann"):
		expected += 82 if DisplayServer.get_name()=="headless" else 94
	if not args.has("maneuver_ui"):
		expected += 20 if DisplayServer.get_name()=="headless" else 22
	check("complete."+("edit" if args.has("maneuver_ui") else "pair"),checks,expected)
	desk.queue_free()
	await process_frame
	print("DONE ",checks)
	quit(1 if failures else 0)
