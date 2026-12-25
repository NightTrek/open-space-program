extends SceneTree
## Drive the instrument through real mouse input and live solver transitions.

const Chart = preload("res://client/projection/chart.gd")
const Craft = preload("res://core/rigid/craft.gd")
const MU := 2.4e13
const R := 1600000.0
const INNER := 1800000.0
const VIEW := Rect2(260,40,760,535)
var chart
var checks := 0
var failures := 0


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	checks += 1
	failures += int(not ok)
	print("CASE ",JSON.stringify({"id":"PROJUI."+id,"ok":ok,"actual":actual,
		"expected":expected,"tolerance":0.0}))


func vehicle(altitude: float, velocity: Array, spin := 0.0) -> Craft:
	var ship := Craft.new()
	var design := {"name":"Myra", "bay":"vertical", "parts":[
		{"id":1,"part_id":"pod","parent":0,"transform":Transform3D.IDENTITY}]}
	var env := {"rotation_rps":[-spin,0.0,0.0]}
	if not ship.configure(design,{"position_m":[0,R+altitude,0],"velocity_mps":velocity,"environment":env}):
		push_error(ship.reason)
	return ship


func button(at: Vector2, key: MouseButton, press: bool, twice := false, shift := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = at + chart.global_position
	event.button_index = key
	event.pressed = press
	event.double_click = twice
	event.shift_pressed = shift
	root.push_input(event,true)


func move(at: Vector2, delta := Vector2.ZERO) -> void:
	var mouse := InputEventMouseMotion.new()
	mouse.position = at + chart.global_position
	mouse.relative = delta
	root.push_input(mouse,true)


func drag(start: Vector2, delta: Vector2, key := MOUSE_BUTTON_LEFT) -> void:
	button(start,key,true)
	move(start+delta,delta)
	button(start+delta,key,false)


func capture(tag: String) -> void:
	await process_frame
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image().get_region(Rect2i(chart.get_global_rect()))
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("png."+tag,frame.save_png("res://reports/projection_"+tag+".png"),OK)
	var bright := 0
	var sea := 0
	var shades := {}
	for y in range(40,575,3):
		for x in range(260,1020,3):
			var c := frame.get_pixel(x,y)
			bright += int(c.get_luminance()>0.56)
			sea += int(c.b > 0.28 and c.g > 0.23 and c.r < 0.6*c.b)
			shades[c.to_rgba32()] = true
	check("detail."+tag,bright>30 and sea>48 and shades.size()>110,true)


func input_cases() -> void:
	var speed := sqrt(MU*(2.0/INNER - 1.0/2100000.0))
	var ship := vehicle(200000.0,[0,0,-speed])
	var other := vehicle(400000.0,[-1400.0,0,-3100.0])
	var original := ship.snapshot()
	chart.present(ship,[other,ship])
	await process_frame
	check("mode",chart.camera_name(),"Inertial")
	check("others",chart.traces.size(),2)
	check("ellipse",chart.coast.kind,"Ellipse")
	var apex: Vector2 = chart.project(chart.coast.events.AP)
	var here: Vector2 = chart.project(chart.coast.initial)
	check("range",VIEW.has_point(here) and VIEW.has_point(apex),true)
	await capture("transfer")
	var point: Vector2 = chart.project(chart.coast.at(750.0))
	move(point)
	check("hover",not chart.probe.is_empty(),true)
	check("hover_time",absf(chart.probe.time_s-750.0)<1.0,true)
	button(point,MOUSE_BUTTON_LEFT,true)
	button(point,MOUSE_BUTTON_LEFT,false)
	move(Vector2(640,245))
	check("pin",chart.pinned and absf(chart.probe.time_s-750.0)<1.0,true)
	await capture("pin")
	var scale0: float = chart.zoom
	button(Vector2(640,625),MOUSE_BUTTON_WHEEL_UP,true)
	check("hud",chart.zoom,scale0)
	button(point,MOUSE_BUTTON_WHEEL_UP,true)
	check("wheel",chart.zoom>scale0,true)
	check("anchor",chart.project(chart.coast.at(750.0)).distance_to(point)<0.02,true)
	drag(point,Vector2(7,31))
	check("pan",chart.project(chart.coast.at(750.0)).distance_to(point+Vector2(7,31))<0.02,true)
	var before: Vector2 = chart.project(chart.coast.initial)
	drag(Vector2(535,310),Vector2(120,-70),MOUSE_BUTTON_RIGHT)
	check("turn",chart.project(chart.coast.initial).distance_to(before)>4.0,true)
	await capture("tilt")
	button(point,MOUSE_BUTTON_LEFT,true,true)
	button(point,MOUSE_BUTTON_LEFT,false)
	check("fit",chart.project(chart.coast.initial).distance_to(here)<0.05 and not chart.pinned,true)
	chart.hide()
	button(point,MOUSE_BUTTON_WHEEL_UP,true)
	check("hidden",chart.zoom,scale0)
	chart.show()
	check("observe",ship.snapshot()==original,true)
	ship.advance(1028.0)
	chart.present(ship)
	check("depart",chart.traces.size(),1)
	check("progress",chart.project(chart.coast.initial).distance_to(here)>50.0,true)
	await capture("coast")
	check("ground",chart.cycle_camera(),"Ground track")
	await capture("track")
	check("ground_marker",VIEW.has_point(chart.project(chart.coast.initial)),true)
	check("back",chart.cycle_camera(),"Inertial")


func flight_cases() -> void:
	var impact := vehicle(180000,[0.0,-360.0,-2050.0])
	chart.present(impact)
	check("ground_event",chart.coast.events.has("CONTACT"),true)
	check("entry",chart.coast.events.has("ENTRY"),true)
	check("frame_contact",VIEW.has_point(chart.project(chart.coast.events.CONTACT)),true)
	await capture("descent")
	var hop := vehicle(36.0,[0.0,360.0,-52.0])
	chart.present(hop)
	check("hop.zoom",chart.project(chart.coast.initial).distance_to(chart.project(chart.coast.events.AP))>90.0,true)
	await capture("hop")
	var escape := vehicle(210000.0,[0.0,500.0,-6400.0])
	chart.present(escape)
	check("open.no_ap",not chart.coast.events.has("AP"),true)
	var first: float = chart.end_s
	button(Vector2(520,320),MOUSE_BUTTON_WHEEL_UP,true,false,true)
	check("extend",chart.end_s>first,true)
	await capture("escape")
	var inclination := deg_to_rad(52.0)
	var speed := sqrt(MU/INNER)
	var inclined := vehicle(200000.0,[-speed*sin(inclination),0.0,-speed*cos(inclination)],0.00014)
	chart.present(inclined)
	chart.cycle_camera()
	check("inclined.ground",chart.camera_name(),"Ground track")
	await capture("inclination")
	var period: float = chart.coast.period_s
	var state := inclined.snapshot()
	var ahead: Vector2 = chart.project(chart.coast.at(period*0.25))
	move(ahead)
	check("ground.hover",absf(chart.probe.time_s-period*0.25)<1.0,true)
	check("ground.immutable",inclined.snapshot()==state,true)
	chart.cycle_camera()
	var flat := vehicle(2.0,[0.0,0.0,0.0])
	flat.advance(0.75)
	chart.present(flat)
	check("landed",chart.coast.kind,"Grounded")
	await capture("parked")


func forecast_cases() -> void:
	var v := sqrt(MU/INNER)
	var orbiter := vehicle(200000.0,[0,0,-v],0.00015)
	chart.present(orbiter)
	chart.cycle_camera()
	var period: float = chart.coast.period_s
	var pointer := Vector2(525,215)
	for i in 12:
		button(pointer,MOUSE_BUTTON_WHEEL_UP,true,false,true)
	check("multi.window",chart.end_s>9.0*period,true)
	var before := orbiter.snapshot()
	var span: float = chart.end_s
	var seek := Vector2(chart.SCRUB.position.x+chart.SCRUB.size.x*0.9,518)
	drag(chart.SCRUB.get_center(),seek-chart.SCRUB.get_center())
	check("scrub.pin",chart.pinned,true)
	check("scrub.time",absf(chart.probe.time_s-span*0.9)<0.02,true)
	var points: Array = chart.traces[0].points
	check("multi.contiguous",points.back().time_s-points[0].time_s<=period+1e-8,true)
	check("multi.visible",points[0].time_s<=chart.probe.time_s and chart.probe.time_s<=points.back().time_s,true)
	check("multi.focus",points[0].time_s>=7.0*period,true)
	await capture("multiorbit")
	check("scrub.read_only",orbiter.snapshot()==before,true)
	button(pointer,MOUSE_BUTTON_LEFT,true,true)
	button(pointer,MOUSE_BUTTON_LEFT,false)
	check("multi.reset",is_equal_approx(chart.end_s,period) and not chart.pinned,true)
	var stationary := vehicle(200000.0,[0,0,-v],v/INNER)
	chart.present(stationary)
	await process_frame
	var departure: Vector2 = chart.project(chart.coast.initial)
	check("stationary.still",departure.distance_to(chart.project(chart.coast.at(period*0.75)))<0.01,true)
	var west := vehicle(36.0,[0.0,360.0,520.0])
	var camera := west.state
	camera.position_m = [0.0,-(R+36.0),-100.0]
	camera.velocity_mps = [0.0,-360.0,520.0]
	chart.present(west)
	var source: Vector2 = chart.project(chart.coast.initial)
	var destination: Vector2 = chart.project(chart.coast.events.CONTACT)
	check("dateline.wrap",VIEW.has_point(source) and VIEW.has_point(destination),true)
	check("dateline.short",absf(source.x-destination.x)<440.0,true)
	check("dateline.sign",chart.coast.initial.lon_rad*chart.coast.events.CONTACT.lon_rad<0.0,true)
	await capture("dateline")
	chart.cycle_camera()
	chart.present(vehicle(120.0,[0.0,1750.0,0.0]))
	check("radial.visible",chart.coast.events.keys().size(),4)
	await capture("radial")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	chart = Chart.new()
	chart.position = Vector2(0,72)
	chart.size = Vector2(1280,720)
	root.add_child(chart)
	await process_frame
	await input_cases()
	await flight_cases()
	await forecast_cases()
	check("run.complete",checks,43 if DisplayServer.get_name()=="headless" else 69)
	chart.queue_free()
	await process_frame
	print("DONE ",checks)
	quit(1 if failures else 0)
