extends RefCounted
## Turned profiles around x, extruded webs in yz and stock bar between pins.
const RUBBER := Color("242832")
const TREAD := Color("363b44")
const RECESS := Color("0c1721")
const IRON := Color("273949")
const BLUE := Color("126577")
const PAINT := Color("c9d1cd")
const STEEL := Color("738796")
const CHROME := Color("c7d8df")
const BRASS := Color("ecad44")
const ORANGE := Color("e76c2a")
const MINT := Color("5ce1bd")

var _finishes := {}


func _finish(color: Color) -> StandardMaterial3D:
	if not _finishes.has(color):
		var coat := StandardMaterial3D.new()
		coat.albedo_color = color
		coat.metallic = 0.15
		coat.roughness = 0.41
		if color in [STEEL, CHROME, BRASS]:
			coat.metallic = 0.58
			coat.roughness = 0.21 if color == CHROME else 0.34
		elif color in [TREAD, RUBBER, RECESS]:
			coat.metallic = 0
			coat.roughness = 0.83
		_finishes[color] = coat
	return _finishes[color]


func mesh(parent: Node3D, shape: Mesh, at: Vector3, color: Color, axes := Basis.IDENTITY) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.mesh = shape
	item.material_override = _finish(color)
	item.transform = Transform3D(axes, at)
	parent.add_child(item)
	return item


func block(parent: Node3D, at: Vector3, size: Vector3, color: Color) -> MeshInstance3D:
	var shape := BoxMesh.new()
	shape.size = size
	return mesh(parent, shape, at, color)


func bar(parent: Node3D, a: Vector3, b: Vector3, radius: float, color: Color, sides := 24) -> MeshInstance3D:
	var shape := CylinderMesh.new()
	shape.top_radius = radius
	shape.bottom_radius = radius
	shape.height = a.distance_to(b)
	shape.radial_segments = sides
	shape.rings = 1
	return mesh(parent, shape, (a+b)*0.5, color, Basis(Quaternion(Vector3.UP, (b-a).normalized())))


func pin(parent: Node3D, at: Vector3, width: float, radius: float, color: Color, sides := 24) -> MeshInstance3D:
	var arm := Vector3.RIGHT * width * 0.5
	return bar(parent, at-arm, at+arm, radius, color, sides)


func _face(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, normal: Vector3) -> void:
	st.set_normal(normal)
	st.add_vertex(a)
	var reverse := (b-a).cross(c-a).dot(normal) > 0
	st.add_vertex(c if reverse else b)
	st.add_vertex(b if reverse else c)


func web(parent: Node3D, x: float, width: float, outline: Array, color: Color) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var path := PackedVector2Array()
	for p in outline:
		path.append(Vector2(p[0], p[1]))
	if Geometry2D.is_polygon_clockwise(path):
		path.reverse()
	var indices := Geometry2D.triangulate_polygon(path)
	assert(indices.size() == (path.size()-2)*3)
	var half := Vector3.RIGHT * width * 0.5
	var points := PackedVector3Array()
	for p in path:
		points.append(Vector3(x, p.x, p.y))
	for i in range(0, indices.size(), 3):
		var a := points[indices[i]]
		var b := points[indices[i+1]]
		var c := points[indices[i+2]]
		_face(st, a+half, b+half, c+half, Vector3.RIGHT)
		_face(st, a-half, b-half, c-half, Vector3.LEFT)
	for i in points.size():
		var a := points[i-1]
		var b := points[i]
		var normal := (b-a).cross(Vector3.RIGHT).normalized()
		_face(st, a-half, a+half, b+half, normal)
		_face(st, a-half, b+half, b-half, normal)
	return mesh(parent, st.commit(), Vector3.ZERO, color)


## Each pair is [station, radius]. Split normals at profile edges, smooth around rings.
func turn(parent: Node3D, at: Vector3, profile: Array, color: Color, count := 48) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, profile.size()):
		var a: Array = profile[i-1]
		var b: Array = profile[i]
		for j in range(count+1):
			var angle := TAU*j/count
			var out := Vector3(0, cos(angle), sin(angle))
			st.set_normal((out*(b[0]-a[0]) + Vector3.RIGHT*(a[1]-b[1])).normalized())
			for row in [a, b]:
				st.add_vertex(Vector3.RIGHT*row[0] + out*row[1])
			if j < count:
				var start := 2*((i-1)*(count+1)+j)
				for index in [0, 1, 3, 0, 3, 2]:
					st.add_index(start + index)
	return mesh(parent, st.commit(), at, color)


func ring(parent: Node3D, at: Vector3, width: float, rim: float, bore: float, color: Color) -> MeshInstance3D:
	var x := width*0.5
	var bevel := minf(0.003, minf(x, rim-bore)*0.45)
	return turn(parent, at, [[-x,bore], [-x,rim-bevel], [-x+bevel,rim], [x-bevel,rim],
		[x,rim-bevel], [x,bore], [-x,bore]], color)


func sleeve(parent: Node3D, y: float, width: float, rim: float, bore: float, color: Color) -> MeshInstance3D:
	var pipe := ring(parent, Vector3.UP*y, width, rim, bore, color)
	pipe.rotation.z = PI*0.5
	return pipe
