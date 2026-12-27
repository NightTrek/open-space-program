extends SceneTree
## Mechanical checks on the same instantiated geometry the viewer uses.
const Gear := preload("res://tools/art/landing_gear/gear.gd")
const Library := preload("res://core/drafting/library.gd")
const Craft := preload("res://core/rigid/craft.gd")
const Assets := preload("res://client/studios/assets.gd")
const BAY := Gear.BAY
const RIB := AABB(Vector3(-0.18,-0.225,0.555), Vector3(0.36,0.040,0.040))
const BODY := Basis(Vector3.RIGHT,Vector3.BACK,Vector3.DOWN)
var leg := Gear.new()
var checks := 0
var failures := 0
var vertices := {}
var nose: Transform3D
var shell: PackedVector3Array


func _initialize() -> void:
	_run.call_deferred()


func _check(id: String, ok: bool, detail: Variant) -> void:
	checks += 1
	if not ok:
		if not failures:
			print("FIRST ", id, "  ", detail)
		failures += 1


func _swift() -> bool:
	var library := Library.new()
	var craft := Craft.new()
	if not library.example("swift") or not craft.configure(library.bench.resolved()):
		_check("swift.configure", false, craft.reason)
		return false
	var stock := Gear.STOCK
	print("STOCK ", stock.size_m, " m, ", stock.dry_kg, " kg, ", stock.gear)
	var skins := Assets.new()
	var skin := skins.mesh_for(stock)
	var footprint := skin.get_aabb()
	var rolling_radius := 0.0
	for point: Vector3 in skin.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		if point.z < -0.04:
			rolling_radius = maxf(rolling_radius, absf(point.y))
	print("SKIN ", footprint, ", rolling radius ", rolling_radius)
	_check("swift.size", footprint.size.is_equal_approx(stock.size_m), footprint)
	_check("swift.radius", is_equal_approx(rolling_radius, leg.radius), rolling_radius)
	_check("swift.sole", is_equal_approx(footprint.position.z, stock.gear.point_m.z), stock.gear.point_m)
	var feet := []
	for part in library.bench.resolved().parts:
		if part.part_id == "swift_cockpit":
			shell = part.transform * skins.mesh_for(Gear.Catalog.get_part(part.part_id)).get_faces()
		if part.part_id != "swift_gear":
			continue
		var pose := craft.transform_of(part.id)
		var point: Vector3 = pose * stock.gear.point_m
		print("FIT ", part.id, " on ", part.parent, " ", pose, " foot ", point)
		_check("swift.point", craft._rows[part.id].contacts == [point], point)
		_check("swift.axes", pose.basis.is_equal_approx(Basis.IDENTITY), pose.basis)
		feet.append(point)
		if part.id == 15:
			nose = pose
	_check("swift.tripod", feet.size() == 3 and feet[0].is_equal_approx(Vector3(0,-0.45,-1.9))
		and feet[1].is_equal_approx(Vector3(-1.4,-3.67,-1.9))
		and feet[2].is_equal_approx(Vector3(1.4,-3.67,-1.9)), feet)
	var down := craft.clearance(Vector3.BACK)
	_check("swift.partial", craft.command("gear",0.5) and craft.clearance(Vector3.BACK) == down, down)
	_check("swift.stow", craft.command("gear",0.0) and craft.clearance(Vector3.BACK) > down, down)
	var sole := leg.axle.global_position - Vector3.UP*leg.radius
	var local := BODY * (sole+Vector3.UP*Gear.MOUNT)
	_check("study.sole", local.is_equal_approx(stock.gear.point_m), local)
	return true


func _steering() -> bool:
	var reverse := OS.get_cmdline_user_args().has("--reverse")
	for yaw: float in [24.0, -24.0, 0.0]:
		leg.pose(0, -yaw if reverse else yaw, 0)
		var axle := leg.axle.global_basis.y.normalized()
		var rolling := Vector3.UP.cross(axle)
		var actual := rad_to_deg(atan2(rolling.x, -rolling.z))
		_check("steer.signed", rolling.is_equal_approx(Vector3(sin(deg_to_rad(yaw)), 0, -cos(deg_to_rad(yaw)))),
			"expected %+.1f deg, observed %+.1f deg" % [yaw, actual])
	return true


func _bounds() -> AABB:
	var box := AABB()
	for part: MeshInstance3D in vertices:
		var points: PackedVector3Array = part.global_transform * vertices[part]
		for p in points:
			box = box.expand(p)
	return box


func _jounce() -> bool:
	var stock := Gear.STOCK
	var size := Vector3(stock.size_m.x, stock.size_m.z, stock.size_m.y)
	var envelope := AABB(-size*0.5 - Vector3.UP*Gear.MOUNT, size)
	var tyre := leg.tyre.mesh.get_aabb()
	var gap := INF
	for arm in leg.arms:
		var limits := arm.mesh.get_aabb()
		gap = minf(gap, minf(absf(limits.position.x), absf(limits.end.x))-tyre.end.x)
	_check("fork.side", gap > 0.0, gap)
	var bridge := leg.crown.transform * leg.crown.mesh.get_aabb()
	var headroom := bridge.position.y - tyre.end.y
	_check("fork.crown", headroom > 0.0, headroom)
	var nearest := INF
	var insertion := INF
	var piston_clear := INF
	var limit := leg.pivot.transform * leg.pivot.mesh.get_aabb()
	var swept := AABB()
	for step in 17:
		var compression := leg.travel*step/16
		for angle: float in [-24.0,0.0,24.0]:
			leg.pose(compression,angle,0)
			var top := leg.steering.to_global(Gear.UPPER)
			var low := leg.fork.to_global(Gear.LOWER)
			for link in [leg.upper,leg.lower]:
				var end: Vector3 = link.to_global(Vector3.UP*Gear.LINK)
				_check("links.hinge", end.is_equal_approx(leg.knee.global_position), end)
				_check("links.root", link.global_position.is_equal_approx(top if link == leg.upper else low), low)
			var axle := leg.axle.global_position
			_check("stroke.travel", axle.is_equal_approx(Vector3.DOWN*(leg.length-compression)), axle)
			var fixed := leg.gland.global_transform * leg.gland.mesh.get_aabb()
			var moving := leg.collar.global_transform * leg.collar.mesh.get_aabb()
			var piston := leg.piston.global_transform * leg.piston.mesh.get_aabb()
			nearest = minf(nearest, fixed.position.y - moving.end.y)
			insertion = minf(insertion, piston.end.y - fixed.end.y)
			piston_clear = minf(piston_clear, limit.position.y - piston.end.y)
			var box := _bounds()
			swept = swept.merge(box)
			_check("stroke.ground", is_equal_approx(box.position.y, axle.y-leg.radius), box)
	_check("stroke.clearance", nearest > 0, nearest)
	_check("stroke.piston", insertion > 0 and piston_clear > 0, Vector2(insertion,piston_clear))
	_check("stroke.envelope", swept.position.clamp(envelope.position,envelope.end).is_equal_approx(swept.position)
		and swept.end.clamp(envelope.position,envelope.end).is_equal_approx(swept.end), swept)
	print("TRAVEL 51 poses ", swept, " side/crown/seal-to-collar m ", Vector3(gap, headroom, nearest))
	print("PISTON min insertion past seal / gap to pivot m ", Vector2(insertion,piston_clear))
	return true


func _retract() -> bool:
	var jam := OS.get_cmdline_user_args().has("--jam")
	var sweep := AABB()
	var closed := AABB()
	var shortest := INF
	var longest := 0.0
	var hits := []
	var guide := leg.guide.transform * leg.guide.mesh.get_aabb()
	var cap := leg.end_cap.transform * leg.end_cap.mesh.get_aabb()
	var clearance := INF
	var engagement := INF
	var previous := INF
	for i in 46:
		var degrees := i*2
		leg.pose(0,0,degrees)
		var angle := deg_to_rad(degrees)
		var goal := Vector3(0,-cos(angle),sin(angle))*leg.length
		_check("fold.axle", leg.axle.global_position.is_equal_approx(goal), leg.axle.global_position)
		_check("fold.pin", leg.plunger.global_position.is_equal_approx(leg.swing.to_global(Gear.CRANK)), degrees)
		var span := leg.plunger.position.y
		_check("fold.contract", span < previous, span)
		previous = span
		shortest = minf(shortest,span)
		longest = maxf(longest,span)
		# The two jacks mirror one another. Inspect the starboard one in its bore frame.
		var rod := leg.plunger.transform * leg.rod.transform * leg.rod.mesh.get_aabb()
		var eye := leg.plunger.transform * leg.eye.transform * leg.eye.mesh.get_aabb()
		engagement = minf(engagement, guide.end.y - rod.position.y)
		clearance = minf(clearance, minf(eye.position.y - guide.end.y, rod.position.y - cap.end.y))
		closed = _bounds()
		sweep = sweep.merge(closed)
		var points: PackedVector3Array = leg.tyre.global_transform * vertices[leg.tyre]
		for p in points:
			if RIB.has_point(p):
				hits.append(degrees)
				if jam:
					_check("fold.crossbar", false, "tread vertex %s inside rib at %d deg" % [p,degrees])
				break
	_check("fold.intermediate", not hits.is_empty() and not hits.has(0) and not hits.has(90), hits)
	_check("fold.swept", sweep.position.z > BAY.position.z and sweep.end.z < BAY.end.z
		and sweep.position.x > BAY.position.x and sweep.end.x < BAY.end.x and sweep.end.y < BAY.end.y, sweep)
	_check("fold.pocket", BAY.encloses(closed), closed)
	_check("fold.piston", clearance > 0 and engagement > 0, Vector2(clearance,engagement))
	print("FOLD 46 poses ", sweep, " stowed ", closed, " jack m ", Vector2(shortest,longest))
	print("JACK min cap or eye clearance / rod engagement m ", Vector2(clearance,engagement))
	print("CROSSBAR would obstruct ", hits)
	return true


# Trace a real circumferential edge through the stock cockpit skin. The
# hypothetical bay is a cutaway and is absent from the stock aircraft.
func _stock_crossing() -> bool:
	var edge := PackedVector3Array()
	var points: PackedVector3Array = vertices[leg.tyre]
	for p in points:
		if is_equal_approx(p.x,0.087) and is_equal_approx(Vector2(p.y,p.z).length(),0.198):
			var at := leg.tyre.to_global(p) + Vector3.UP*Gear.MOUNT
			edge.append(nose * (BODY*at))
	_check("stock.mesh", edge.size() > 1 and not shell.is_empty(), edge.size())
	for i in range(1,edge.size()):
		for j in range(0,shell.size(),3):
			var p = Geometry3D.segment_intersects_triangle(edge[i-1],edge[i],shell[j],shell[j+1],shell[j+2])
			if p != null:
				print("STOCK INTERFERENCE stowed tyre crosses cockpit at ", p)
				if OS.get_cmdline_user_args().has("--uncut"):
					_check("fold.uncut", false, p)
				return true
	print("No stock cockpit crossing observed on the sampled edge.")
	return true


func _run() -> void:
	if not leg:
		quit(1)
		return
	root.add_child(leg)
	for part: MeshInstance3D in leg.find_children("*","MeshInstance3D",true,false):
		vertices[part] = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var complete := _swift() and _steering() and _jounce() and _retract() and _stock_crossing()
	print("DONE ", checks, " checks, ", failures, " failures")
	quit(1 if failures or not complete else 0)
