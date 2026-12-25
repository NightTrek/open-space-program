extends Control
## Original shipyard ID portraits, composed on a 168 × 180 design grid.
## The same profile ID always draws the same face and work jacket.
const INK := Color("102035")
const FOAM := Color("eff6e7")
const METAL := Color("93b7c3")
const COLORS := {
	"nara": ["c98159", "8a4c44", "282438", "ffad57", "16656e"],
	"elio": ["9e5942", "6f3933", "222135", "6ee1cc", "1f536b"],
	"mira": ["efb18a", "bf7263", "59354a", "ef8458", "315878"],
	"oren": ["d2916a", "944d40", "673e32", "88c0ee", "374165"],
	"tavi": ["98604c", "643937", "382843", "ff965d", "425079"],
	"suri": ["f2c49b", "bc7861", "8a463b", "76d8e5", "2b5768"]}
var id := "nara"
var outside := false


func present(member: String, on_eva: bool) -> void:
	if member != id or outside != on_eva:
		id = member
		outside = on_eva
		queue_redraw()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true


func _poly(points: Array, ink: Color) -> void:
	var shape := PackedVector2Array()
	for i in range(0, points.size(), 2):
		shape.append(Vector2(points[i], points[i + 1]))
	draw_colored_polygon(shape, ink)


func _dot(x: float, y: float, r: float, color: Color) -> void:
	draw_circle(Vector2(x, y), r, color, true, -1.0, true)


func _arc(x: int, y: int, r: float, a: float, b: float, color: Color, stroke: float) -> void:
	draw_arc(Vector2(x, y), r, deg_to_rad(a), deg_to_rad(b), 36, color, stroke, true)


func _draw() -> void:
	draw_set_transform(Vector2.ZERO, 0.0, size / Vector2(168, 180))
	var scheme: Array = COLORS.get(id, COLORS.nara)
	var skin := Color(scheme[0])
	var shade := Color(scheme[1])
	var hair := Color(scheme[2])
	var coat := Color(scheme[3])
	var backdrop := Color(scheme[4])
	draw_rect(Rect2(0, 0, 168, 180), backdrop.darkened(0.42))
	_dot(82, 88, 75, backdrop)
	_arc(74, 112, 90, 215, 332, backdrop.lightened(0.29), 1.4)
	_dot(20, 40, 2.8, FOAM)
	_dot(148, 26, 2.2, coat)
	_dot(18, 106, 1.9, FOAM)
	_poly([0,154, 168,85, 168,180, 0,180], backdrop.darkened(0.18))
	if outside:
		_dot(84, 83, 68, FOAM)
		_dot(84, 83, 61, INK)
	elif id in ["nara", "tavi"]:
		_dot(55, 39, 23, hair)
		if id == "tavi":
			_dot(116, 37, 22, hair)
	elif id in ["suri", "mira"]:
		_poly([41,48, 127,48, 133,112, 119,127, 46,124, 32,111], hair)
	_dot(84, 70, 47, hair)
	# Collar, shoulder shells and webbing.
	_poly([0,180, 14,150, 54,132, 112,132, 153,149, 168,180], INK)
	_poly([0,180, 14,151, 59,136, 105,136, 154,150, 168,180], coat)
	_poly([0,180, 15,155, 37,148, 24,180], coat.darkened(0.24))
	_poly([168,180, 154,151, 130,145, 147,180], coat.darkened(0.3))
	_poly([51,133, 86,158, 114,131, 130,144, 106,180, 65,180, 37,143], INK)
	_poly([55,139, 84,154, 116,139, 101,180, 70,180], Color("3b5165"))
	_poly([67,164, 101,164, 99,180, 69,180], FOAM)
	_poly([72,168, 96,168, 96,179, 72,179], INK)
	_dot(78, 173, 2.1, coat)
	_dot(85, 173, 2.1, Color("7df4d7"))
	_poly([65,99, 104,99, 106,136, 84,148, 62,136], shade)
	_poly([66,115, 104,110, 102,127, 88,136, 66,132], skin)
	_poly([34,125, 62,120, 63,132, 85,146, 107,131, 108,119, 134,126,
		124,145, 85,159, 44,145], METAL)
	_poly([34,125, 63,133, 84,148, 105,132, 134,126, 118,145, 83,154, 49,143], FOAM)
	# Face with a shaded temple, ears and nose.
	_dot(45, 80, 11, shade)
	_dot(122, 80, 11, shade)
	_dot(84, 73, 40, skin)
	_poly([44,69, 123,69, 119,102, 98,123, 80,126, 57,110, 47,93], skin)
	_poly([114,53, 124,70, 119,102, 98,123, 80,126, 69,118, 91,118, 111,100, 116,78], shade)
	_poly([87,76, 80,92, 89,94], shade)
	_poly([85,82, 81,91, 85,91], skin.lightened(0.24))
	if id == "elio":
		_poly([47,79, 58,100, 79,105, 97,103, 118,85, 118,106, 98,127, 82,130,
			62,119, 48,101], hair)
		_dot(84, 101, 9.0, shade)
	elif id == "oren":
		_poly([46,85, 61,108, 80,117, 98,111, 121,88, 117,110, 100,126,
			80,131, 58,117, 49,104], hair)
		_poly([63,102, 80,96, 87,99, 92,96, 108,103, 98,105, 86,102, 70,106], hair)
	for x in [68, 101]:
		_dot(x, 78, 5.3, FOAM)
		_dot(x + 0.8, 78, 4.1, INK)
		_dot(x, 76.6, 1.3, FOAM)
		draw_line(Vector2(x - 8, 68), Vector2(x + 8, 66), hair, 3.5, true)
		if id in ["mira", "tavi"]:
			_arc(x, 78, 12, 0, 360, INK, 2.4)
	if id in ["mira", "tavi"]:
		draw_line(Vector2(80, 77), Vector2(89, 77), INK, 2.0)
	_arc(85, 92, 15, 54, 118, FOAM if id == "elio" else shade.darkened(0.28), 2.6)
	if id in ["suri", "nara"]:
		for x in [58, 64, 105, 111]:
			_dot(x, 87 + (x % 3), 1.2, shade)
	# Individual hair silhouettes and work headsets.
	match id:
		"nara":
			_poly([38,72, 43,43, 76,24, 105,27, 128,47, 125,82, 110,62,
				108,46, 81,59, 92,46, 59,62, 53,74, 48,92], hair)
			_poly([47,54, 61,36, 90,29, 68,41], hair.lightened(0.13))
		"tavi":
			for i in 7:
				_dot(48 + 12 * i, 50 - 9 * sin(i * PI / 6), 13, hair)
			_poly([39,50, 59,40, 83,38, 107,41, 126,50, 113,35, 83,31, 56,34], coat)
		"mira":
			_poly([37,79, 44,41, 70,23, 112,33, 127,62, 96,44, 104,58, 79,50,
				64,60, 67,51, 53,66, 49,94], hair)
		"oren":
			for i in 6:
				_dot(47 + 15 * i, 51 - 10 * sin(i * PI / 5), 14, hair)
		"elio":
			_poly([39,70, 47,40, 84,23, 120,46, 128,64, 108,49, 69,48, 51,61], hair)
		_:
			_poly([36,83, 44,44, 89,24, 127,48, 127,89, 111,63, 107,48, 100,59,
				94,43, 80,59, 80,49, 59,63, 48,88], hair)
			_poly([53,44, 67,31, 87,29, 65,39], hair.lightened(0.36))
	for x in [37, 131]:
		_dot(x, 80, 13, INK)
		_dot(x, 80, 9, METAL)
		_dot(x, 80, 5, INK)
		_dot(x, 80, 2.2, coat)
	_arc(69, 80, 33, 86, 175, INK, 3)
	_dot(70, 113, 4, INK)
	if outside:
		_dot(84, 82, 56, Color("4489bf45"))
		_arc(84, 82, 57, 0, 360, FOAM, 4.0)
		_arc(84, 82, 49, 202, 242, Color("efeffaaa"), 4.0)
