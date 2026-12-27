extends SceneTree
## The actual map from M57-13. Only the solved frame is needed to reproduce
## the forecast. No controller, steering history or workshop save is loaded.
const Chart = preload("res://client/projection/chart.gd")
const Plot = preload("res://client/projection/plot.gd")
const Craft = preload("res://core/rigid/craft.gd")
var chart := Chart.new()
var checks := 0
var failures := 0


func check(id: String, actual: Variant, expected: Variant) -> void:
	var ok: bool = actual == expected
	checks += 1
	failures += int(not ok)
	print("CASE ", JSON.stringify({"id":"MARKERS."+id, "actual":actual, "expected":expected,
		"ok":ok, "tolerance":0.0}))


func _verify(tag: String, labels: Array, points: Dictionary) -> void:
	var drawn := {}
	var collisions := []
	var covered := []
	var inside := true
	for label in labels:
		var rect: Rect2 = label.rect
		inside = inside and rect.size == Vector2(136,41) and Chart.PLOT.encloses(rect)
		for key in drawn:
			if rect.intersects(drawn[key]):
				collisions.append([label.key,key,rect,drawn[key]])
		for key in points:
			# Allow the whole 10 px pin halo, not just the centre of a diamond.
			if rect.grow(10.0).has_point(points[key]):
				covered.append([label.key,key])
		drawn[label.key] = rect
	check(tag+".distinct", collisions, [])
	check(tag+".clear", covered, [])
	check(tag+".bounds", inside, true)
	check(tag+".markers", labels.size() == points.size() and labels.all(
		func(item): return points.get(item.key) == item.at) and drawn.size() == points.size(), true)


func _view(tag: String) -> Array:
	var points := {}
	for key in chart.markers:
		points[key] = chart.project(chart.markers[key])
	var labels: Array = chart._plot._marker_layout()
	_verify(tag,labels,points)
	return labels


func _mouse(at: Vector2, button: MouseButton, down := true) -> void:
	var event := InputEventMouseButton.new()
	event.position = at + chart.global_position
	event.button_index = button
	event.pressed = down
	root.push_input(event,true)


func _flight() -> void:
	var ship := Craft.new()
	var design := {"parts":[{"id":1,"part_id":"pod","parent":0,"transform":Transform3D.IDENTITY}]}
	var frame := {"position_m":[0.0,1700167.9015691536,-0.2877611845987436],
		"velocity_mps":[0.0,2110.3313323519938,-1.072589437158893],
		"environment":{"rotation_rps":[0.0,0.0,0.0]}}
	check("configure", ship.configure(design,frame), true)
	var state := ship.snapshot()
	state.tick = 16332
	check("restore", ship.restore(state), true)
	check("epoch", ship.solved_epoch_s(), 136.1)
	chart.present(ship)
	check("events", chart.markers.has_all(["CONTACT","ENTRY","AP"]), true)
	if failures:
		return
	var before := chart.markers.duplicate(true)
	_view("inertial")
	check("mode",chart.cycle_camera(),"Ground track")
	var tip := chart.project(chart.markers.CONTACT)
	check("endpoint",tip,Vector2(853,275.5))
	check("delays",[Chart.Legend.delay(before.ENTRY.time_s),Chart.Legend.delay(before.CONTACT.time_s)],
		["+10m 49s","+11m 23s"])
	var fitted := _view("ground")
	_mouse(tip,MOUSE_BUTTON_LEFT)
	_mouse(tip,MOUSE_BUTTON_LEFT,false)
	check("pin",chart.pinned and chart.probe == before.CONTACT,true)
	check("pin.stable",_view("pinned") == fitted,true)
	_mouse(Chart.CENTRE,MOUSE_BUTTON_WHEEL_UP)
	check("zoom.in",chart.zoom > 1.0,true)
	_view("near")
	for i in 2:
		_mouse(Chart.CENTRE,MOUSE_BUTTON_WHEEL_DOWN)
	check("zoom.out",chart.zoom < 1.0,true)
	_view("far")
	check("preserved",chart.pinned and chart.probe == before.CONTACT and chart.markers == before
		and ship.snapshot() == state,true)
	chart.frame_all()
	check("refit",chart._plot._marker_layout() == fitted,true)


func _fixtures() -> void:
	var edges := {"AP":Vector2(274,107),"PE":Vector2(1006,107),
		"EXIT":Vector2(274,444),"ENTRY":Vector2(1006,444)}
	_verify("edges",Plot._place(edges),edges)
	var middle := {"AP":Vector2(640,275),"PE":Vector2(640,275),"CONTACT":Vector2(660,275)}
	_verify("middle",Plot._place(middle),middle)
	var crowd := {"CONTACT":Vector2(950,164),"ENTRY":Vector2(910,215),"EXIT":Vector2(949,266),
		"PE":Vector2(920,318),"AP":Vector2(946,370)}
	_verify("crowded",Plot._place(crowd),crowd)
	var reversed := {}
	for key in ["CONTACT","PE","AP"]:
		reversed[key] = middle[key]
	check("order",Plot._place(middle) == Plot._place(reversed),true)


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	chart.position = Vector2(0,76)
	chart.size = Vector2(1280,724)
	root.add_child(chart)
	await process_frame
	_flight()
	_fixtures()
	chart.queue_free()
	await process_frame
	print("DONE ",checks)
	quit(1 if failures else 0)
