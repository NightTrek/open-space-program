extends "res://tests/maneuver_ui.gd"
## Use the planner and its host. An 800 s forecast puts one second on each
## pixel between the end ticks, including the hit and drag boundaries.


func mark(seconds: float) -> Vector2:
	return desk.ui.ruler.global_position-desk.global_position+Vector2(13+seconds,36)


func record() -> Array:
	return [burns.snapshot(),ship.snapshot(),target.snapshot(),actions.duplicate()]


func terms() -> Array:
	return [desk.selected_id,desk.editing.id,desk.editing.epoch_s,desk.editing.forward_mps,
		desk.editing.outward_mps,desk.editing.normal_mps,desk.dirty]


func signed_edit() -> void:
	enter("Forward","-6.123046875")
	enter("Outward","3.4560546875")
	enter("Normal","-0.0068359375")
	await settle()


func _view_at(point: Vector2) -> Image:
	move(point)
	await process_frame
	await RenderingServer.frame_post_draw
	var bar: Rect2i = Rect2i(desk.ui.ruler.get_global_rect())
	return root.get_texture().get_image().get_region(bar)


func _caption() -> void:
	var outside := Vector2(18,580)
	var before := await _view_at(outside)
	var overlap := await _view_at(mark(60))
	var nearby := await _view_at(mark(106))
	var after := await _view_at(outside)
	# At this scale the restore caption hugs the left edge and crosses
	# the T+200 label. Its exposed end must be as blank as the next gap.
	var font := ThemeDB.fallback_font
	var caption := "Restore saved burn   ·   T+60.00 s"
	var edge := ceili(font.get_string_size(caption,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x+18)
	var centre := 13+200
	var tail := Rect2i(edge,1,centre+55-edge,22)
	var gap := Rect2i(tail.end.x,1,tail.size.x,22)
	var paper := before.get_region(gap).get_data()
	check("caption.ink",before.get_region(tail).get_data()!=paper,true)
	check("caption.overlap",overlap.get_region(tail).get_data()==paper,true)
	var ticks := Rect2i(centre-55,24,110,24)
	check("caption.ticks",overlap.get_region(ticks).get_data()==before.get_region(ticks).get_data(),true)
	# The nearby cursor crosses the 110 px layout slot, but clears the ink.
	var text := "T+200.0 s"
	var half := ceili(font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,13).x/2)
	var label := Rect2i(centre-half,1,half*2,22)
	check("caption.near",nearby.get_region(label).get_data()==before.get_region(label).get_data(),true)
	var scale := Rect2i(0,0,before.get_width(),24)
	check("caption.return",after.get_region(scale).get_data()==before.get_region(scale).get_data(),true)


func moved() -> void:
	enter("Horizon","800")
	await settle()
	check("scale",[desk.span_s,desk.ui.ruler.size.x],[800.0,826.0])
	click(mark(60))
	enter("Forward","12.125")
	enter("Outward","-2.375")
	enter("Normal","0.8125")
	await settle()
	tap("Apply")
	await settle()
	var id: String = burns.view(ship).nodes.front().id
	var saved := record()
	var original := [id,id,60.0,12.125,-2.375,0.8125,false]
	check("saved",terms(),original)
	drag(mark(60),Vector2(240,0))
	await signed_edit()
	var changed := [id,id,300.0,-6.123046875,3.4560546875,-0.0068359375,true]
	check("moved.first",terms(),changed)
	move(mark(60))
	await capture("ruler_moved")
	if DisplayServer.get_name()!="headless":
		await _caption()
	tap("Results")
	click(mark(300))
	check("moved.click",terms(),changed)
	check("moved.page",desk.ui.current,"Burn")
	drag(mark(300),Vector2(100,0))
	changed[2] = 400.0
	check("moved.drag",terms(),changed)
	check("moved.fields",[control("Epoch").text,control("Forward").text,
		control("Outward").text,control("Normal").text],
		["400.0","-6.123046875","3.4560546875","-0.0068359375"])
	drag(mark(400),Vector2(2,0))
	check("threshold.two",terms(),changed)
	drag(mark(400),Vector2(3,0))
	changed[2] = 403.0
	check("threshold.three",terms(),changed)
	click(mark(412))
	check("radius.nine",terms(),changed)
	click(mark(60))
	check("restore.original",terms(),original)
	check("restore.untouched",record()==saved,true)


func draft() -> void:
	var saved := record()
	click(mark(500))
	await signed_edit()
	check("draft.typed",terms(),["","draft",500.0,-6.123046875,3.4560546875,-0.0068359375,true])
	drag(mark(500),Vector2(200,0))
	var changed := ["","draft",700.0,-6.123046875,3.4560546875,-0.0068359375,true]
	check("draft.first",terms(),changed)
	click(mark(700))
	check("draft.click",terms(),changed)
	drag(mark(700),Vector2(-100,0))
	changed[2] = 600.0
	check("draft.drag",terms(),changed)
	await capture("ruler_draft")
	check("draft.untouched",record()==saved,true)
	control("Epoch").grab_focus()
	for down in [true,false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.pressed = down
		root.push_input(key,true)
	control("Epoch").release_focus()
	await settle()
	check("draft.explicit",actions,["add","add"])
	check("draft.saved",burns.view(ship).nodes[1].forward_mps,-6.123046875)
	click(mark(610))
	check("radius.ten",terms(),["","draft",610.0,0.0,0.0,0.0,true])


func overlaps() -> void:
	var saved := record()
	var id: String = burns.view(ship).nodes.front().id
	drag(mark(60),Vector2(6,0))
	click(mark(63))
	check("near.tie",terms(),[id,id,66.0,12.125,-2.375,0.8125,true])
	click(mark(61))
	check("near.restore",terms(),[id,id,60.0,12.125,-2.375,0.8125,false])
	enter("Normal","-0.5")
	await settle()
	click(mark(60))
	check("same.time",terms(),[id,id,60.0,12.125,-2.375,-0.5,true])
	drag(mark(60),Vector2(540,0))
	click(mark(600))
	check("same.saved",terms(),[id,id,600.0,12.125,-2.375,-0.5,true])
	tap("NewBurn")
	enter("Normal","2.75")
	await settle()
	click(mark(60))
	check("same.draft",terms(),["","draft",60.0,0.0,0.0,2.75,true])
	mouse(mark(60),MOUSE_BUTTON_LEFT,true)
	desk.hide()
	desk.show()
	move(mark(160),Vector2(100,0))
	mouse(mark(160),MOUSE_BUTTON_LEFT,false)
	check("hidden.cancel",terms(),["","draft",60.0,0.0,0.0,2.75,true])
	check("overlap.untouched",record()==saved,true)


func edges() -> void:
	tap("NewBurn")
	enter("Epoch","805")
	enter("Forward","0.5")
	await settle()
	tap("Apply")
	check("edge.setup",burns.view(ship).nodes.back().epoch_s,805.0)
	var saved := record()
	click(mark(800))
	check("edge.past_end",terms(),["","draft",800.0,0.0,0.0,0.0,true])
	click(mark(60))
	enter("Epoch","805")
	await settle()
	click(mark(60))
	check("edge.restore",[desk.editing.epoch_s,desk.dirty],[60.0,false])
	enter("Horizon","0")
	await settle()
	click(mark(0))
	check("edge.zero",terms(),["","draft",0.0,0.0,0.0,0.0,true])
	enter("Horizon","800")
	await settle()
	drag(mark(300),Vector2(510,0))
	check("edge.clamp_high",desk.editing.epoch_s,800.0)
	drag(mark(300),Vector2(-310,0))
	check("edge.clamp_low",desk.editing.epoch_s,0.0)
	check("edge.untouched",record()==saved,true)


func offer() -> void:
	# An unrelated scheduled burn at departure, none at arrival.
	click(mark(600))
	enter("Epoch","640")
	await signed_edit()
	var prior := terms()
	check("offer.pending",prior,["node-2","node-2",640.0,-6.123046875,3.4560546875,-0.0068359375,true])
	var saved := record()
	tap("Target")
	enter("Depart","60")
	enter("Duration","610")
	tap("Solve")
	await settle()
	var proposal: Dictionary = desk.solution.duplicate(true)
	check("offer.solved",proposal.get("ok",false),true)
	check("offer.ticks",proposal.get("nodes",[]).map(func(row):return row.epoch_s),[60.0,670.0])
	move(mark(60))
	await capture("ruler_offer")
	click(mark(60))
	check("offer.departure",desk.solution==proposal,true)
	check("offer.unrelated",terms(),prior)
	drag(mark(670),Vector2(-80,0))
	await settle()
	check("offer.arrival",desk.solution==proposal,true)
	check("offer.edit",terms(),prior)
	check("offer.page",desk.ui.current,"Target")
	check("offer.adoption",control("UsePair").is_visible_in_tree() and not control("UsePair").disabled,true)
	check("offer.untouched",record()==saved,true)


func run() -> void:
	desk = Desk.new()
	desk.position = Vector2(0,76)
	desk.size = Vector2(1280,724)
	desk.command_requested.connect(command)
	desk.advance.connect(step)
	desk.play_requested.connect(play)
	ship = vehicle("Aurora",R,0.0)
	target = vehicle("Quay",R+8000.0,0.002)
	burns = Queue.new()
	root.add_child(desk)
	refresh()
	await settle()
	await moved()
	await draft()
	await overlaps()
	await edges()
	await offer()
	desk.queue_free()
	await process_frame
	print("DONE ",checks)
	quit(1 if failures else 0)
