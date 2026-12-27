extends SceneTree
## Test the actual cutaway meshes, including the deliberately mistimed stroke.
const M := preload("res://tools/art/docking_collar/motion.gd")
const Hardware := preload("res://tools/art/docking_collar/hardware.gd")
const Pair := preload("res://core/berthing/pair.gd")
const Catalog := preload("res://core/parts/catalog.gd")
const EPS := 0.002 # mm, for binary32 transforms
const CORRIDOR := AABB(Vector3(0.53,-0.28,-0.051), Vector3(0.10,0.38,0.102))
var checks := 0
var first := ""


func _require(ok: bool, label: String) -> void:
	checks += 1
	if not ok and not first:
		first = label


func _frames() -> void:
	var item := Catalog.get_part("haven_125")
	_require(absf(item.radius_m * 1000 - M.OUTER) < EPS, "outside radius")
	_require(absf(item.length_m * 1000 - M.LENGTH) < EPS, "mounting plane")
	_require(absf(item.specs.bore_m * 500 - M.BORE) < EPS, "bore radius")
	for trial in M.REGISTER:
		var pair = Pair.demo(false, {"gap_m": 0.34, "right_m": trial.x * 0.001, "up_m": 0.0,
			"pitch_deg": 0.0, "yaw_deg": 0.0, "roll_deg": trial.y, "closure_mps": 0.12})
		var v: Dictionary = pair.view()
		_require(v.a.id == 2 and v.b.id == 2 and v.a.name == "Haven 125" and v.b.name == "Haven 125", "kit")
		_require(absf(v.gap_m * 1000 - 340) < EPS and absf(v.right_m * 1000 - trial.x) < EPS, "gap / right")
		_require(absf(v.closure_mps - 0.12) < 1e-8, "approach sign")
		_require(absf(v.roll_deg - trial.y) < 0.0001 and v.alignment_deg < 0.0001, "roll / normals")
		_require(absf(v.margin_m * 1000 - (M.CAPTURE - trial.x)) < EPS, "capture margin")


# Station-local triangle boxes conservatively cover the fixed shell and
# guide rails. Cull distant triangles once, before sweeping the moving parts.
func _track(model: Hardware, dog: Node3D) -> Array[AABB]:
	var obstacles: Array[AABB] = []
	var inverse := dog.transform.basis.transposed()
	for shell in [model.shells[0], model.chaser.get_node("Index")]:
		var vertices: PackedVector3Array = shell.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		for i in range(0, vertices.size(), 3):
			var box := AABB(inverse * vertices[i], Vector3.ZERO)
			box = box.expand(inverse * vertices[i+1]).expand(inverse * vertices[i+2])
			if box.intersects(CORRIDOR):
				obstacles.append(box)
	_require(not obstacles.is_empty(), "empty guide bounds")
	return obstacles


func _radius(v: Vector3) -> float:
	return Vector2(v.x,v.z).length() * 1000


func _shells(model: Hardware) -> void:
	for shell in model.shells:
		var vertices: PackedVector3Array = shell.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var bore := INF
		var outer := 0.0
		var obstruction := 0.0
		for i in range(0, vertices.size(), 3):
			var a := vertices[i]
			var b := vertices[i+1]
			var c := vertices[i+2]
			var reach := maxf(_radius(a), maxf(_radius(b), _radius(c)))
			bore = minf(bore, minf(_radius(a), minf(_radius(b), _radius(c))))
			outer = maxf(outer, reach)
			if maxf(a.y, maxf(b.y,c.y)) > -0.104:
				obstruction = maxf(obstruction, reach)
		_require(absf(outer - M.OUTER) <= EPS, "flange envelope")
		_require(absf(bore * cos(PI / Hardware.N) - M.BORE) <= EPS, "faceted bore")
		_require(absf(shell.get_aabb().position.y * 1000 + M.LENGTH) <= EPS, "hull attachment plane")
		_require(absf(shell.get_aabb().end.y * 1000) <= EPS, "free face plane")
		if shell.get_parent() == model.receiver:
			_require(obstruction <= 515 + EPS, "receiver valley exceeds the pocket cylinder")
	# Confirm the exclusion limits used for the lamps and keeper tracks.
	var index: MeshInstance3D = model.receiver.get_node("Index")
	var marks: PackedVector3Array = index.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var valid := not marks.is_empty()
	for point in marks:
		var r := _radius(point)
		if r > 515:
			valid = valid and r <= 555 and absf(point.y * 1000 + 27) <= 6 + EPS
	_require(valid, "receiver index envelope")
	var pads: PackedVector3Array = model.keepers[0].mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	valid = not pads.is_empty()
	for point in pads:
		valid = valid and absf(point.x * 1000 - 588) <= 24 + EPS and absf(absf(point.z) * 1000 - 44) <= 6 + EPS
	_require(valid, "keeper outside guide cheeks")


func _strokes() -> void:
	# Time, gap, nose position, radial descent, pad stroke.
	for key in [[0,340,-68,0,0], [2,0,-68,0,0], [3.5,0,92,0,0], [4.4,0,92,29,0], [5,0,78,29,14]]:
		for t in [key[0], 12.0-key[0]]:
			var q := M.at(t)
			_require(absf(q.gap-key[1]) < EPS and absf(q.nose-key[2]) < EPS and
				absf(q.drop-key[3]) < EPS and absf(q.take-key[4]) < EPS, "stroke boundary %.3f s" % t)


func _sweep(model: Hardware, jam: bool) -> void:
	var guides := []
	var expected_count := 6 if model.cutaway else 8
	_require(model.dogs.size() == expected_count and model.keepers.size() == expected_count, "missing hardware")
	_require(model.shells.size() == 2 and model.seals.size() == 2, "missing housing or crown")
	var previous := []
	var rim := model.shoulder.get_aabb()
	var bridge_margin := INF
	var pocket_margin := INF
	model.pose(M.at(0))
	for dog in model.dogs:
		guides.append(_track(model, dog))
		previous.append({})
	for step in 241:
		var time := step / 20.0
		var q := M.at(time)
		if jam and step == 60:
			q.drop = 29.0
		model.pose(q)
		var gap := (model.chaser.position.y - model.receiver.position.y) * 1000
		_require(absf(gap - q.gap) < EPS and gap >= 0, "gap at %.3f s" % time)
		_require(model.chaser.basis.x == -model.receiver.basis.x and
			model.chaser.basis.y == -model.receiver.basis.y and
			model.chaser.basis.z == model.receiver.basis.z, "opposed faces")
		var free := gap
		for seal in model.seals:
			var ring: AABB = seal.transform * seal.get_aabb()
			free -= ring.end.y * 1000
			_require(absf(ring.position.y * 1000 + 10) < EPS and
				absf(ring.end.y * 1000 - q.seal) < EPS, "seal seat or extension")
		_require(absf(free - maxf(0.0, gap-4.0)) < EPS, "seal interference at %.3f s" % time)
		for i in model.dogs.size():
			var dog := model.dogs[i]
			var shift := dog.basis.transposed() * dog.position
			var boxes := {}
			for item in dog.get_children():
				var box: AABB = item.get_aabb()
				box.position += shift
				var sweep := box.merge(previous[i].get(item.name, box))
				previous[i][item.name] = box
				boxes[item.name] = box
				var clear := CORRIDOR.encloses(sweep)
				for fixed in guides[i]:
					if fixed.intersects(sweep):
						clear = false
						break
				_require(clear, "%.3f s / dog %d / %s hits a guide" % [time, i+1, item.name])
			# Toe bounds along the receiver's Y axis are [gap−tip, gap−heel].
			# A nonnegative separation on either axis excludes penetration.
			var toe: AABB = boxes.Toe
			var radial := (toe.position.x - rim.end.x) * 1000
			var heel := gap - toe.position.y * 1000
			var tip := gap - toe.end.y * 1000
			var axial := maxf(tip - rim.end.y * 1000, rim.position.y * 1000 - heel)
			var clearance := maxf(axial, radial)
			_require(clearance >= -EPS, "%.3f s / dog %d / toe to shoulder %.3f mm" % [time, i+1, clearance])
			_require(tip >= -104, "toe beyond pocket")
			pocket_margin = minf(pocket_margin, toe.position.x * 1000 - 515)
			bridge_margin = minf(bridge_margin, boxes.Bridge.position.x * 1000 - 555)
			# The two small index lamps lie inside radius 555, between
			# -33 and -21 mm. The rail pin never reaches the free face.
			_require(tip >= -21 or heel <= -33 or toe.position.x * 1000 >= 555, "index contact")
			_require(boxes.CrossPin.end.y < 0, "pin escaped the guide")
			var keeper := model.keepers[i]
			var pads := keeper.transform * keeper.get_aabb()
			var pin_gap: float = 1000 * (pads.position.y - boxes.CrossPin.end.y)
			_require(pin_gap >= -EPS and absf(pads.end.y * 1000 + 68) <= EPS,
				"draw pad or pin interference at %.3f s" % time)
			if time >= 5 and time <= 7:
				_require(absf(pin_gap) <= EPS, "missing contact between pin and draw pad")
				_require(absf(heel + 50) < EPS and absf(radial + 16) < EPS and
					absf(gap) < EPS, "missing bearing contact")
			if gap > EPS:
				_require(toe.end.y < 0 and boxes.Bridge.end.y < 0, "separation before stow")
			if first:
				return
	_require(bridge_margin > 0 and pocket_margin > 0, "receiver interference")
	print("SWEEP ", model.dogs.size(), " dogs × 241 poses / bridge ≥ %.2f mm / pocket ≥ %.2f mm" %
		[bridge_margin, pocket_margin])


func _initialize() -> void:
	_frames()
	_strokes()
	for cut in [false, true]:
		var model := Hardware.new()
		model.build(cut)
		_shells(model)
		_sweep(model, "--jam" in OS.get_cmdline_user_args())
		model.free()
		if first:
			printerr("FAIL ", first)
			break
	print("DONE ", checks)
	quit(1 if first else 0)
