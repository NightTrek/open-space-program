extends SceneTree
## Fly physical assemblies through the production viewport, including separated hardware.

const View = preload("res://client/sky/view.gd")
const Catalog = preload("res://core/parts/catalog.gd")
const Craft = preload("res://core/rigid/craft.gd")
const F = preload("res://core/rigid/frame.gd")
const DISPLAY := Rect2(260, 40, 760, 535)
var view
var checks := 0
var failures := 0


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	checks += 1
	failures += int(not ok)
	print("CASE ", JSON.stringify({"id": "SKY." + id, "ok": ok, "actual": actual, "expected": expected,
		"tolerance": 0.0}))


func part(id: int, code: String, parent: int, position: Vector3, basis := Basis.IDENTITY) -> Dictionary:
	return {"id": id, "part_id": code, "parent": parent, "transform": Transform3D(basis,position),
		"enabled": true, "fill": 1.0, "stage": 0}


func rocket() -> Dictionary:
	var items := [part(1,"pod",0,Vector3.ZERO)]
	var top: float = Catalog.get_part("pod").length_m * 0.5
	items.append(part(2,"veil_400",1,Vector3.UP * (top + Catalog.get_part("veil_400").length_m * 0.5)))
	for code in ["drum", "kite", "split_160", "cask", "towline"]:
		var id := items.size() + 1
		var length: float = Catalog.get_part(code).length_m
		var node := part(id,code,1 if id == 3 else id-1,Vector3.DOWN * (top + length * 0.5))
		node.stage = int(id in [4,5])
		items.append(node)
		top += length
	return {"name":"Comet", "bay":"vertical", "parts":items}


func plane() -> Dictionary:
	var items := [part(1,"swift_cockpit",0,Vector3.ZERO),
		part(2,"swift_fuselage",1,Vector3.DOWN * 3.25),
		part(3,"swift_engine",2,Vector3.DOWN * 6.25),
		part(4,"swift_fin",3,Vector3(0,-6.25,1.625)),
		part(5,"swift_gear",1,Vector3(0,-0.45,-1.35))]
	for side in [1,-1]:
		var start := items.size() + 1
		var mirror := Basis.IDENTITY if side == 1 else Basis(Vector3.UP,PI)
		items.append(part(start,"swift_wing",2,Vector3(3.8*side,-3.15,0),mirror))
		items.append(part(start+1,"swift_tail",3,Vector3(2.05*side,-6.5,0),mirror))
		items.append(part(start+2,"swift_flap",start,Vector3(2.2*side,-4.9,0),mirror))
		items.append(part(start+3,"swift_aileron",start,Vector3(4.85*side,-4.89,0),mirror))
		items.append(part(start+4,"swift_intake",2,Vector3(1.1*side,-2.1,0),mirror))
		items.append(part(start+5,"swift_gear",2,Vector3(1.4*side,-3.67,-1.35)))
	return {"name":"Skimmer", "bay":"horizontal", "parts":items}


func capture(tag: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image().get_region(Rect2i(view.get_global_rect()))
	DirAccess.make_dir_recursive_absolute("res://reports")
	check("png." + tag, frame.save_png("res://reports/sky_" + tag + ".png"), OK)
	var light := 0
	var dark := 0
	var shades := {}
	for x in range(260,1020,4):
		for y in range(40,575,4):
			var color := frame.get_pixel(x,y)
			light += int(color.get_luminance() > 0.56)
			dark += int(color.get_luminance() < 0.38)
			shades[color.to_rgba32()] = true
	check("detail." + tag, shades.size() > 120 and light > 16 and dark > 16, true)


func click(point: Vector2, key: MouseButton, down: bool, twice := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = point + view.global_position
	event.button_index = key
	event.pressed = down
	event.double_click = twice
	root.push_input(event,true)


func framing() -> bool:
	for id in view.active.parts:
		if view.active.parts[id].visible and not DISPLAY.has_point(view.project(id)):
			return false
	return true


func inspect() -> void:
	var initial: Transform3D = view.camera.transform
	var p := Vector2(620,330)
	click(Vector2(620,620),MOUSE_BUTTON_WHEEL_UP,true)
	check("input.hud", view.camera.transform, initial)
	click(p,MOUSE_BUTTON_WHEEL_UP,true)
	check("input.zoom", view.camera.position.length() < initial.origin.length(), true)
	click(p,MOUSE_BUTTON_LEFT,true)
	var motion := InputEventMouseMotion.new()
	motion.position = p + view.global_position + Vector2(155,35)
	motion.relative = Vector2(155,35)
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion,true)
	click(p,MOUSE_BUTTON_LEFT,false)
	check("input.orbit", view.camera.basis != initial.basis, true)
	await capture("detail")
	click(p,MOUSE_BUTTON_LEFT,true,true)
	click(p,MOUSE_BUTTON_LEFT,false)
	check("input.reset",view.camera.transform.is_equal_approx(initial),true)
	view.hide()
	click(p,MOUSE_BUTTON_WHEEL_DOWN,true)
	check("input.hidden", view.camera.transform, initial)
	view.show()


func launch() -> void:
	var craft := Craft.new()
	check("pad.configure",craft.configure(rocket()),true)
	var original := craft.snapshot()
	view.present(craft)
	await process_frame
	check("pad.size",view.active.parts.size(),7)
	check("pad.framed",framing(),true)
	check("pad.no_flame",view.active.jets[7].visible,false)
	check("pad.contact",absf(view.active.parts[7].global_position.y - Catalog.get_part("towline").length_m*0.5 - view.site.global_position.y) < 0.001,true)
	await capture("deck")
	await inspect()
	check("pad.no_mutation",craft.snapshot()==original,true)
	craft.command("throttle",1.0)
	craft.stage()
	craft.advance(1.0)
	view.present(craft)
	check("ascent.flame",view.active.jets[7].visible and craft.state.thrust_n > 0,true)
	await capture("ignition")
	craft.advance(5.0)
	view.present(craft)
	check("ascent.frame",framing(),true)
	check("ascent.altitude",absf(view.site.position.y + craft.state.altitude_m) < 0.001,true)
	await capture("climb")
	var fragments := craft.stage()
	check("split.stage", fragments.size(), 1)
	var aft: Craft = fragments[0]
	aft.command("cut")
	aft.advance(0.55)
	craft.advance(0.55)
	view.present(craft,fragments)
	check("split.actors",view.actors.size(),2)
	check("split.fore",view.active.parts.size(),4)
	var rear = view.actors[aft.get_instance_id()]
	check("split.aft",rear.parts.size(),3)
	var centre: Vector3 = rear.transform * F.vector(aft.state.com_m)
	var actual := F.vector(F.add(aft.state.position_m,craft.state.position_m,-1.0))
	check("split.pose",centre.distance_to(actual)<0.001,true)
	check("split.propulsion",view.active.jets[4].visible and not rear.jets[7].visible,true)
	check("split.context",DISPLAY.has_point(view.camera.unproject_position(rear.parts[7].global_position) - View.PAD),true)
	await capture("split")
	view.present(aft,[craft])
	check("split.follow",view.active==rear,true)
	view.present(craft)
	check("split.depart",view.actors.size(),1)


func space() -> void:
	var craft := Craft.new()
	var design := rocket()
	design.parts.resize(4)
	var r := 1780000.0
	var q := F.quaternion(Quaternion(Vector3.RIGHT,-PI/2))
	check("orbit.configure",craft.configure(design,{"position_m":[0,r,0],
		"velocity_mps":[0,0,-sqrt(2.4e13/r)], "attitude_q":q}),true)
	craft.advance(0.003)
	view.present(craft)
	check("orbit.framed",framing(),true)
	check("orbit.phase",craft.state.phase,"orbit")
	check("orbit.pad_hidden",not view.site.visible,true)
	await capture("orbit")
	craft.advance(500.0)
	view.present(craft)
	var forward: Vector3 = view.active.basis.y
	var vertical := F.vector(craft.state.position_m).normalized().dot(F.basis(craft.state.attitude_q).y)
	check("orbit.horizon",absf(forward.y-vertical)<0.0001,true)
	var stamp: int = view.updates
	view.present(craft)
	check("orbit.idle",view.updates,stamp)
	var snapshot := craft.snapshot()
	var pose: Transform3D = view.active.transform
	check("orbit.restore",craft.restore(snapshot),true)
	view.present(craft)
	check("orbit.restore_pose",pose.is_equal_approx(view.active.transform),true)
	check("orbit.observe",craft.snapshot()==snapshot,true)
	await capture("dusk")
	design.parts.resize(2)
	check("return.configure",craft.configure(design,{"position_m":[0,1642000,0],
		"velocity_mps":[0,-1420,-2430]}),true)
	view.present(craft)
	check("return.streak",view.active.heating.visible,true)
	await capture("return")
	check("recovery.configure",craft.configure(design,{"position_m":[0,1601200,0],
		"velocity_mps":[0,-56,0]}),true)
	craft.command("parachute")
	craft.advance(3.9)
	view.present(craft)
	check("recovery.deployed",view.active.chutes[2].visible,true)
	check("recovery.framed",framing(),true)
	check("recovery.area",absf(PI*view.active.chutes[2].scale.x**2 - Catalog.get_part("veil_400").specs.area_m2 * craft.state.parts[1].canopy**2)<0.01,true)
	await capture("canopy")
	craft.command("cut_chute")
	view.present(craft)
	check("recovery.cut",view.active.chutes[2].visible,false)


func aviation() -> void:
	var craft := Craft.new()
	check("jet.configure",craft.configure(plane()),true)
	view.present(craft)
	check("jet.framed",framing(),true)
	check("jet.gear",view.active.parts[5].visible and view.active.parts[11].has_node("Braces"),true)
	await capture("runway")
	craft.stage()
	craft.command("throttle",1.0)
	craft.command("damping",0.75)
	craft.advance(8.0)
	craft.command("pitch",0.9)
	craft.advance(2.0)
	craft.command("pitch",0.19)
	craft.command("gear",0.0)
	craft.advance(3.0)
	craft.command("roll",0.40)
	craft.advance(1.15)
	view.present(craft)
	check("jet.climb",craft.state.altitude_m > 10,true)
	check("jet.retraction",not view.active.parts[11].visible,true)
	check("jet.aileron",not view.active.parts[9].basis.is_equal_approx(craft.transform_of(9).basis),true)
	check("jet.spool",view.active.jets[3].visible,true)
	await capture("bank")
	var first: Transform3D = view.camera.transform
	check("jet.camera",view.cycle_camera() == "Broadside" and not first.is_equal_approx(view.camera.transform),true)
	await capture("broadside")
	check("jet.pilot",view.cycle_camera(),"Pilot")
	check("jet.pilot_axis",view.camera.basis.z.dot(-view.active.basis.y)>0.99999,true)
	check("jet.bezel",view.visor.visible and view.visor.bezel.visible,true)
	check("jet.velocity",DISPLAY.has_point(view.visor.marker),true)
	await capture("pilot")
	view.cycle_camera()
	check("jet.reset",view.camera.transform.is_equal_approx(first),true)
	check("jet.bezel_off",not view.visor.visible and not view.visor.bezel.visible,true)
	var rotation := [0.0,0.0,0.0001]
	check("jet.rotating",craft.configure(plane(),{"environment":{"rotation_rps":rotation}}),true)
	view.present(craft)
	view.cycle_camera()
	view.cycle_camera()
	check("jet.stationary",view.visor.marker==Vector2.INF,true)
	view.cycle_camera()


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	view = View.new()
	view.position = Vector2(0,72)
	view.size = Vector2(1280,720)
	root.add_child(view)
	await process_frame
	await launch()
	await space()
	await aviation()
	view.queue_free()
	await process_frame
	check("run.complete",checks,55 if DisplayServer.get_name() == "headless" else 81)
	print("DONE ",checks)
	quit(1 if failures else 0)
