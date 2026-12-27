extends Node3D
## One batched shell per half. Seals, shoes and pins move independently.
const M := preload("res://tools/art/docking_collar/motion.gd")
const Forge := preload("res://tools/art/docking_collar/forge.gd")
const INK := Color("132331")
const GUN := Color("354c5c")
const STEEL := Color("758e98")
const ALLOY := Color("c1d0cf")
const CERAMIC := Color("e5e5d9")
const COPPER := Color("ed8537")
const GRIP := Color("e6a74c")
const SECTION := Color("f5c18a")
const BLUE := Color("2f838e")
const LAMP := Color("7fffe9")
const N := 144

var chaser := Node3D.new()
var receiver := Node3D.new()
var dogs: Array[Node3D] = []
var keepers: Array[MeshInstance3D] = []
var seals: Array[MeshInstance3D] = []
var shells: Array[MeshInstance3D] = []
var shoulder: MeshInstance3D
var material := StandardMaterial3D.new()
var cutaway := false


func _piece(host: Node3D, label: String, mesh: ArrayMesh) -> MeshInstance3D:
	var item := MeshInstance3D.new()
	item.name = label
	item.mesh = mesh
	item.material_override = material
	host.add_child(item)
	return item


func _blank(active: bool) -> Forge:
	var f := Forge.new()
	# The chaser's local X and Y are reversed. Only remove material
	# inside the same 90 degree viewing sector on the two collars.
	f.start = deg_to_rad(67.5 if active else 202.5)
	f.sweep = TAU * 0.75 if cutaway else TAU
	return f


func _barrel(f: Forge, active: bool) -> void:
	var bore := M.BORE / cos(PI / N) # inscribe the bore in the polygon
	f.band(bore + 4, 447, -330, -10, GUN, SECTION)
	for strip in [[-330, -304], [-299, -274], [-269, -72], [-67, -52], [-40, -10]]:
		f.band(bore, bore + 4, strip[0], strip[1], STEEL)
	f.band(447, 515, -320, -10, STEEL, SECTION)
	f.band(bore, 449, -10, 0, ALLOY)
	f.band(467, 515, -10, 0, ALLOY, SECTION)
	f.band(447, 546, -330, -320, ALLOY, SECTION)
	f.ring([Vector2(515,-320), Vector2(619,-320), Vector2(625,-314),
		Vector2(625,-304), Vector2(617,-296), Vector2(515,-296)], ALLOY, SECTION)
	f.band(515, 584, -296, -278, GUN, SECTION)
	f.band(515, 539, -278, -133, INK, SECTION)
	f.band(515, 545, -133, -119, STEEL, SECTION)
	f.band(515, 529, -119, -105, BLUE if active else GUN, SECTION)
	if active:
		f.band(515, 548, -105, -34, GUN, SECTION)
		f.band(515, 550, -34, -20, ALLOY, SECTION)
		f.band(515, 535, -20, -8, BLUE, SECTION)
	# Recesses and two inside inspection bands behind the seal.
	for y in [-304, -274, -72]:
		f.band(bore + 0.3, bore + 4, y, y + 5, INK)
	if cutaway:
		# Engraved hatching belongs only to the freshly sectioned faces.
		for angle in [f.start, f.start + f.sweep]:
			var edge := Transform3D(M.station(angle), Vector3.ZERO)
			for i in 14:
				var y := -307 + 19 * i
				f.plate([Vector2(440,y), Vector2(507,y+29), Vector2(507,y+32),
					Vector2(440,y+3)], 0.7, Color("b37a4a"), edge)


func _grip(f: Forge, frame: Transform3D) -> void:
	# A straight bridge with a through opening for opposed jaws.
	f.block(frame, Vector3(550,-203,0), Vector3(14,130,50), INK)
	f.plate([Vector2(557,-257), Vector2(598,-257), Vector2(614,-241),
		Vector2(614,-165), Vector2(598,-149), Vector2(557,-149), Vector2(557,-169),
		Vector2(589,-169), Vector2(594,-174), Vector2(594,-232), Vector2(589,-237),
		Vector2(557,-237)], 28, GRIP, frame)
	for i in 5:
		f.block(frame, Vector3(615,-225+11*i,0), Vector3(2,3,28), GUN)


func _rail(f: Forge, frame: Transform3D) -> void:
	# A radial slot in each guide cheek carries the shoe's cross pin.
	for side in [-1, 1]:
		f.block(frame, Vector3(578,-211,side*56), Vector3(68,136,8), GUN)
		f.block(frame, Vector3(578,-66,side*56), Vector3(68,14,8), GUN)
		f.block(frame, Vector3(550,-169,side*44), Vector3(24,220,16), STEEL)
		f.block(frame, Vector3(617,-169,side*44), Vector3(6,220,16), ALLOY)
		for y in [-270, -61]:
			f.block(frame, Vector3(588,y,side*44), Vector3(52,14,16), GUN)
	f.block(frame, Vector3(580,-289,0), Vector3(72,14,120), STEEL)


func _bay(f: Forge, angle: float, active: bool, index: int) -> void:
	var anchor := Transform3D(M.station(angle), Vector3.ZERO)
	var radial := Basis(Vector3.BACK, -PI * 0.5)
	if active:
		_rail(f, anchor)
	f.turn([Vector2(539,-273), Vector2(551,-266), Vector2(556,-256),
		Vector2(556,-150), Vector2(550,-139), Vector2(539,-136)],
		CERAMIC if index % 2 == 0 else ALLOY, angle - 0.367, 0.734, 14)
	var handle := Transform3D(M.station(angle - 0.25), Vector3.ZERO)
	_grip(f, handle)
	var pad := Transform3D(M.station(angle + 0.242), Vector3.ZERO)
	f.block(pad, Vector3(559,-208,0), Vector3(8,102,63), GUN)
	for i in 4:
		f.block(pad, Vector3(566,-233+16*i,0), Vector3(6,7,46), STEEL)
	f.socket(pad * Transform3D(radial, Vector3(563,-171,0)), 10.0)
	# Recessed service bolts and radial inspection lens.
	for side in [-1, 1]:
		var fix := Transform3D(M.station(angle + 0.195 * side), Vector3(0,-296,0))
		f.socket(fix.translated_local(Vector3(600,0,0)), 12.0)
		var back := Transform3D(Basis(Vector3.BACK, PI), Vector3(589,-320,0))
		f.socket(anchor * back.translated(Vector3(0,0,side*81)), 14.0)
	if not active:
		f.block(anchor, Vector3(564,-205,0), Vector3(16,130,111), BLUE)
		f.block(anchor, Vector3(576,-205,0), Vector3(8,100,83), INK)
		f.boss(anchor * Transform3D(radial, Vector3(580,-205,0)), 34, 10, STEEL, 24)
		f.boss(anchor * Transform3D(radial, Vector3(590,-205,0)), 26, 4, INK, 24)
		f.boss(anchor * Transform3D(radial, Vector3(594,-205,0)), 17, 2, LAMP, 24)


func _half(active: bool) -> void:
	var host := chaser if active else receiver
	var f := _blank(active)
	_barrel(f, active)
	for i in (6 if cutaway else 8):
		_bay(f, f.start + deg_to_rad(22.5 + i * 45.0), active, i)
	shells.append(_piece(host, "Housing", f.mesh()))
	var seal := _blank(active)
	seal.ring([Vector2(449,0), Vector2(467,0), Vector2(467,8), Vector2(463,12),
		Vector2(453,12), Vector2(449,8)], Color("ce4d34"))
	seals.append(_piece(host, "Crown", seal.mesh()))
	var ribbon := _blank(active)
	for i in (6 if cutaway else 8):
		var middle := f.start + deg_to_rad(22.5 + i * 45.0)
		for side in [-1, 1]:
			ribbon.turn([Vector2(433,-52), Vector2(436,-52), Vector2(436,-40),
				Vector2(433,-40)], Color("ffcb80"), middle + side*0.15 - 0.093, 0.186, 5)
		# Paired optical index marks sit on the same clock at zero roll.
		var edge := Transform3D(M.station(middle), Vector3.ZERO)
		var height := 550 if active else 552
		ribbon.block(edge, Vector3(height+1,-27,0), Vector3(2,12,43), LAMP)
	var marker := _piece(host, "Index", ribbon.mesh())
	var light := StandardMaterial3D.new()
	light.vertex_color_use_as_albedo = true
	light.vertex_color_is_srgb = true
	light.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	marker.material_override = light


func _dogs() -> void:
	var foot := Forge.new()
	foot.plate([Vector2(565,-28), Vector2(591,-28), Vector2(591,0),
		Vector2(570,0), Vector2(565,-5)], 60, COPPER)
	var toe := foot.mesh()
	var rail := Forge.new()
	rail.plate([Vector2(591,-200), Vector2(609,-200), Vector2(616,-193),
		Vector2(616,-8), Vector2(608,0), Vector2(591,0)], 60, COPPER)
	rail.block(Transform3D.IDENTITY, Vector3(617,-100,0), Vector3(2,118,25), GUN)
	rail.block(Transform3D.IDENTITY, Vector3(619,-102,0), Vector3(2,93,9), GRIP)
	for y in [-171, -24]:
		rail.socket(Transform3D(Basis(Vector3.BACK, -PI/2), Vector3(616,y,0)), 9)
	var beam := rail.mesh()
	var pin := Forge.new()
	pin.boss(Transform3D(Basis(Vector3.RIGHT, PI/2), Vector3(603,-170,-50)), 6, 100, STEEL)
	var axle := pin.mesh()
	# Two draw pads in the cheeks bear against the pin once the hook
	# descends. The pads transfer axial load into the fixed end stops.
	var draw := Forge.new()
	for side in [-1, 1]:
		draw.block(Transform3D.IDENTITY, Vector3(588,-2,side*44), Vector3(48,4,12), BLUE)
	var keeper := draw.mesh()
	for i in (6 if cutaway else 8):
		var dog := Node3D.new()
		dog.name = "Dog%d" % (i + 1)
		chaser.add_child(dog)
		dogs.append(dog)
		_piece(dog, "Toe", toe)
		_piece(dog, "Bridge", beam)
		_piece(dog, "CrossPin", axle)
		keepers.append(_piece(chaser, "DrawPad%d" % (i + 1), keeper))


func build(cut: bool) -> void:
	cutaway = cut
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.metallic = 0.32
	material.roughness = 0.45
	chaser.name = "Plover"
	receiver.name = "BeaconHouse"
	add_child(chaser)
	add_child(receiver)
	_half(true)
	_half(false)
	var rim := _blank(false)
	rim.ring([Vector2(515,-50), Vector2(552,-50), Vector2(552,-18), Vector2(542,-8),
		Vector2(515,-8)], ALLOY, SECTION)
	shoulder = _piece(receiver, "Shoulder", rim.mesh())
	_dogs()


func pose(q: Dictionary) -> void:
	chaser.transform = M.face(true, q.gap)
	receiver.transform = M.face(false, q.gap)
	for seal in seals:
		seal.position.y = -0.01
		seal.scale.y = (10.0 + q.seal) / 12.0
	for i in dogs.size():
		var station := M.station(deg_to_rad(90 + i * 45))
		var origin := station * Vector3(-q.drop, q.nose, 0) * 0.001
		dogs[i].transform = Transform3D(station, origin)
		var stroke := station.scaled_local(Vector3(1, 1 + q.take / 4.0, 1))
		keepers[i].transform = Transform3D(stroke, Vector3.DOWN * 0.068)
