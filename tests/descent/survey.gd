extends "res://tests/descent/cases.gd"
## Verify the actual canvas projection and its inverse, including the two
## seams that latitude/longitude displays put at dateline and poles.
const Tangent = preload("res://client/descent/plane.gd")
const Review = preload("res://client/descent/review.gd")
const Labels = preload("res://client/descent/callouts.gd")
const Ground = preload("res://core/descent/ground.gd")
const BODY := {"radius_m": 300000.0, "rotation_rps": [0.0, 0.0, 0.0]}
const CANVAS := Vector2(606, 438)


func _review() -> void:
	var model := Review.new()
	var ship := preload("res://core/rigid/craft.gd").new()
	ship.configure({"parts": [{"id": 1, "parent": 0, "part_id": "pod", "transform": Transform3D.IDENTITY}]})
	var nodes := [{"id": "node-7", "epoch_s": 12.5}, {"id": "node-8", "epoch_s": 20.25}]
	var draft := {"nodes": nodes, "armed": false}
	model.capture(ship)
	check("review.same", model.current(ship, {}), true)
	model.accept(nodes)
	check("review.loaded", model.current(ship, draft), true)
	ship.advance(0.5)
	check("review.stale_time", model.current(ship, draft), false)
	check("review.stale_arm", model.current(ship, {"nodes": nodes, "armed": true}), false)
	model.capture(ship)
	model.accept(nodes)
	ship.command("gear", 0.0)
	check("review.stale_gear", model.current(ship, draft), false)
	model.capture(ship)
	model.accept(nodes)
	check("review.on_time", model.current(ship, {"nodes": nodes, "armed": true}), true)
	ship.advance(0.125)
	check("review.en_route", model.current(ship, {"nodes": nodes.slice(1), "armed": true}), true)
	check("review.finished", model.current(ship, {"nodes": [], "armed": false}), false)
	check("review.edited", model.current(ship, {"nodes": [nodes[0]], "armed": true}), false)


func _initialize() -> void:
	_review()
	var plane := Tangent.new()
	var frame := Ground.sample({"position_m": [0.0, 301000.0, 0.0], "velocity_mps": [0.0, 0.0, -4.0]}, BODY, 0.0)
	plane.set_view(frame, CANVAS, 1.0, false)
	var mid := CANVAS * 0.5
	var ahead := Ground.site(0.0, 100.0/BODY.radius_m)
	var right := Ground.site(-100.0/BODY.radius_m, 0.0)
	check("chart.origin", plane.project(frame), mid)
	check("chart.north_up", plane.project(ahead), mid + Vector2.RIGHT*100)
	check("chart.south", plane.project(right), mid + Vector2.DOWN*100)
	check("chart.target", plane.site(mid + Vector2.RIGHT*100).lon_rad, ahead.lon_rad, 1e-12)
	plane.set_view(frame, CANVAS, 1.0, true)
	check("chart.track_up", plane.project(ahead), mid + Vector2.UP*100)
	check("chart.right", plane.project(right), mid + Vector2.RIGHT*100)
	check("chart.pick", plane.site(mid + Vector2.RIGHT*100).lat_rad, right.lat_rad, 1e-12)
	check("chart.no_wrap", plane.site(mid + Vector2.RIGHT * 1000000.0), {})
	check("chart.antipode", plane.project(Ground.site(0.0, PI)).is_finite(), false)
	for i in 4:
		var lat: float = [PI/2.0, -PI/2.0, 0.334, -0.5][i]
		var col: float = [PI, 0.0, PI-1e-6, -PI+1e-6][i]
		var feet := Ground.site(lat, col)
		var point := {"position_m": F.scale(feet.up, 320000.0), "velocity_mps": [2.4, -2.0, 3.4]}
		var here := Ground.sample(point, BODY, 0.0)
		for track in [false, true]:
			plane.set_view(here, CANVAS, 2250.0, track)
			for offset in [Vector2.ZERO, Vector2(-210, 149), Vector2(278, -200)]:
				var p: Vector2 = mid + offset
				var sample := plane.site(p)
				var result := plane.project(sample)
				var tag := "chart.%d.%s.%d." % [i, track, offset.x]
				check(tag + "error", p.distance_to(result), 0.0, 0.00005)
				check(tag + "arc", Ground.offset(here, sample).distance_m, offset.length()*2250.0, 0.1)
	# Near touchdown, three distinct locations can have the same pixel.
	# Each label must remain readable and clear of the vehicle symbol.
	for i in 3:
		var pos: Vector2 = [mid, Vector2(26, 24), CANVAS - Vector2(26, 26)][i]
		var markers := [{"point": pos, "name": "Coast"}, {"point": pos, "name": "Burns"},
			{"point": pos + Vector2(2, 1), "name": "Site"}]
		Labels.arrange(CANVAS, markers)
		var used := [Rect2(mid-Vector2(35, 35), Vector2(70, 70))]
		for mark in markers:
			var title: Rect2 = mark.box
			var key := "chart.layout.%d.%s." % [i, mark.name]
			check(key + "inside", Rect2(Vector2.ZERO, CANVAS).encloses(title), true)
			check(key + "distinct", used.any(func(other): return other.intersects(title)), false)
			used.append(title)
	finish()
