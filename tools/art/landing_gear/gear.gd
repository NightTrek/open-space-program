extends Node3D
## One metre per unit. X starboard, Y dorsal, -Z noseward. Origin at trunnion.
const Catalog := preload("res://core/parts/catalog.gd")
const W := preload("res://tools/art/landing_gear/workshop.gd")
const MOUNT := 0.490
const UPPER := Vector3(0, -0.216, 0.090)
const LOWER := Vector3(0, 0.313, 0.090)
const LINK := 0.150
const ANCHOR := Vector3(0, 0.024, 0.240)
const CRANK := Vector3(0, -0.082, 0)
const THROW := 24.0
# Hypothetical clear pocket in trunnion coordinates, open below during swing.
const BAY := AABB(Vector3(-0.19,-0.28,-0.28), Vector3(0.38,0.56,1.36))
static var STOCK: Dictionary = Catalog.get_part("swift_gear")
var radius: float = STOCK.specs.wheel_radius_m
var travel: float = STOCK.gear.stroke_m
var length: float = MOUNT - STOCK.gear.point_m.z - radius
var swing := Node3D.new()
var steering := Node3D.new()
var fork := Node3D.new()
var wheel := Node3D.new()
var upper := Node3D.new()
var lower := Node3D.new()
var knee := Node3D.new()
var ram := Node3D.new()
var plunger := Node3D.new()
var axle: MeshInstance3D
var tyre: MeshInstance3D
var crown: MeshInstance3D
var gland: MeshInstance3D
var collar: MeshInstance3D
var piston: MeshInstance3D
var pivot: MeshInstance3D
var rod: MeshInstance3D
var guide: MeshInstance3D
var end_cap: MeshInstance3D
var eye: MeshInstance3D
var arms: Array[MeshInstance3D] = []
var k := W.new()


func _init() -> void:
	add_child(swing)
	swing.add_child(steering)
	steering.add_child(fork)
	fork.add_child(wheel)
	for part in [upper, lower, knee]:
		steering.add_child(part)
	add_child(ram)
	ram.add_child(plunger)
	_head()
	_wheel()
	_yoke()
	_oleo()
	_links()
	pose(0, 0, 0)


func _head() -> void:
	# Clevis rails, captive transverse hinge, keyed crank, two folding jacks.
	k.block(self, Vector3(0,0.042,-0.078), Vector3(0.34,0.030,0.046), W.IRON)
	k.pin(self, Vector3.ZERO, 0.351, 0.028, W.STEEL)
	pivot = k.pin(swing, Vector3.ZERO, 0.237, 0.047, W.BLUE)
	# A through pin here would obstruct the rising piston. Give each jack a stub.
	k.sleeve(swing, -0.071, 0.062, 0.052, 0.042, W.IRON)
	for side: float in [-1.0, 1.0]:
		var face := Vector3.RIGHT*side
		k.web(self, 0.161*side, 0.022, [[0.058,-0.101], [0.058,0.260], [0.019,0.260],
			[-0.009,0.232], [0.001,0.092], [-0.042,0.036], [-0.042,-0.046]], W.PAINT)
		k.pin(self, face*0.149, 0.052, 0.044, W.STEEL)
		k.pin(self, face*0.175, 0.008, 0.025, W.IRON, 8)
		k.pin(self, face*0.179, 0.002, 0.015, W.BRASS, 6)
		k.pin(swing, face*0.097, 0.025, 0.048, W.IRON)
		k.web(swing, 0.095*side, 0.021, [[0.0,-0.039], [0.0,0.039],
			[-0.091,0.020], [-0.098,-0.015]], W.BLUE)
		k.pin(self, ANCHOR+face*0.147, 0.060, 0.013, W.BRASS, 8)
		for z in [-0.081, 0.081, 0.218]:
			k.pin(self, face*0.172 + Vector3(0,0.034,z), 0.009, 0.009, W.IRON, 6)
		var x := 0.128*side
		k.pin(ram, Vector3(x,0,0), 0.028, 0.019, W.IRON)
		end_cap = k.bar(ram, Vector3(x,0.010,0), Vector3(x,0.022,0), 0.014, W.STEEL)
		k.sleeve(ram, 0.080, 0.116, 0.018, 0.010, W.BLUE).position.x = x
		guide = k.sleeve(ram, 0.132, 0.016, 0.021, 0.010, W.BRASS)
		guide.position.x = x
		rod = k.bar(plunger, Vector3(x,0,0), Vector3(x,-0.134,0), 0.009, W.CHROME)
		eye = k.pin(plunger, Vector3(x,0,0), 0.027, 0.017, W.STEEL)
		k.pin(swing, CRANK+face*0.113, 0.066, 0.013, W.CHROME)
		k.pin(swing, CRANK+face*0.145, 0.009, 0.014, W.BRASS, 6)


func _wheel() -> void:
	# Crown, rain channels and bead are one closed section, spun about the axle.
	var section := [[-0.082,0.130], [-0.087,0.155], [-0.087,0.198], [-0.084,0.218],
		[-0.075,0.234], [-0.061,0.245], [-0.048,radius], [-0.041,radius],
		[-0.038,radius-0.007], [-0.034,radius-0.007], [-0.032,radius], [-0.006,radius],
		[-0.003,radius-0.007], [0,radius-0.007]]
	for i in range(section.size()-2, -1, -1):
		section.append([-section[i][0], section[i][1]])
	section.append(section[0])
	tyre = k.turn(wheel, Vector3.ZERO, section, W.RUBBER, 96)
	k.ring(wheel, Vector3.ZERO, 0.155, 0.134, 0.104, W.STEEL)
	k.ring(wheel, Vector3.ZERO, 0.194, 0.056, 0.032, W.CHROME)
	k.pin(wheel, Vector3.ZERO, 0.072, 0.117, W.IRON)
	for side: float in [-1.0, 1.0]:
		var face := Vector3.RIGHT*side
		k.ring(wheel, face*0.077, 0.013, 0.142, 0.109, W.CHROME)
		k.ring(wheel, face*0.082, 0.006, 0.127, 0.121, W.BLUE)
		k.ring(wheel, face*0.087, 0.003, 0.157, 0.152, W.TREAD)
		k.ring(wheel, face*0.087, 0.003, 0.204, 0.200, W.TREAD)
		k.ring(wheel, face*0.080, 0.012, 0.062, 0.049, W.IRON)
		for i in 12:
			var angle := TAU*i/12
			var ray := Vector3(0,cos(angle),sin(angle))
			var spoke := k.block(wheel, face*0.056+ray*0.081, Vector3(0.039,0.057,0.016), W.STEEL)
			spoke.rotation.x = angle
			k.pin(wheel, face*0.084+ray*0.115, 0.008, 0.006, W.IRON, 6)
			if i in [0, 6]:
				var check := k.block(wheel, face*0.088+ray*0.178, Vector3(0.003,0.028,0.012), W.BRASS)
				check.rotation.x = angle


func _yoke() -> void:
	axle = k.pin(fork, Vector3.ZERO, 0.319, 0.031, W.STEEL)
	crown = k.pin(fork, Vector3(0,0.300,-0.009), 0.264, 0.031, W.IRON)
	for side: float in [-1.0, 1.0]:
		var face := Vector3.RIGHT*side
		var x := 0.121*side
		# Two cast ribs make a through opening above the axle cartridge.
		arms.append(k.web(fork, x, 0.032, [[-0.026,-0.029], [0.036,-0.057], [0.210,-0.087],
			[0.311,-0.052], [0.325,0.012], [0.269,0.001], [0.202,-0.036], [0.045,-0.013]], W.PAINT))
		arms.append(k.web(fork, x, 0.032, [[-0.025,0.024], [0.040,0.051], [0.225,0.062],
			[0.318,0.033], [0.326,-0.010], [0.265,-0.016], [0.211,0.024], [0.050,0.012]], W.PAINT))
		k.pin(fork, face*0.124, 0.051, 0.047, W.BLUE)
		k.pin(fork, face*0.151, 0.009, 0.038, W.CHROME)
		k.pin(fork, face*0.160, 0.012, 0.030, W.IRON, 8)
		k.pin(fork, face*0.167, 0.009, 0.019, W.BRASS, 6)
		k.block(fork, face*0.172, Vector3(0.002,0.005,0.028), W.RECESS)
		k.pin(fork, face*0.137 + Vector3(0,0.300,-0.009), 0.016, 0.025, W.BLUE)
		k.pin(fork, face*0.147 + Vector3(0,0.300,-0.009), 0.010, 0.014, W.CHROME, 6)
		for point in [Vector3(0,0.062,-0.039), Vector3(0,0.209,-0.060), Vector3(0,0.225,0.040)]:
			k.pin(fork, face*0.139+point, 0.007, 0.008, W.STEEL, 6)
	# Removable brake pack and its rigid feed line on the starboard rib.
	k.ring(wheel, Vector3(0.092,0,0), 0.008, 0.108, 0.054, W.STEEL)
	for i in 18:
		var angle := TAU*i/18
		k.pin(wheel, Vector3(0.096, 0.086*cos(angle), 0.086*sin(angle)), 0.002, 0.006, W.IRON, 12)
	k.web(fork, 0.119, 0.045, [[0.018,-0.047], [0.028,-0.124], [0.088,-0.093], [0.099,-0.047]], W.ORANGE)
	k.web(fork, 0.143, 0.004, [[0.032,-0.068], [0.042,-0.102], [0.078,-0.087], [0.080,-0.066]], W.IRON)
	for p in [Vector3(0.146,0.044,-0.089), Vector3(0.146,0.071,-0.080)]:
		k.pin(fork, p, 0.007, 0.006, W.CHROME, 6)
	var run := [Vector3(0.122,0.076,-0.086), Vector3(0.123,0.182,-0.100),
		Vector3(0.123,0.222,-0.101), Vector3(0.123,0.287,-0.070), Vector3(0.069,0.301,-0.043)]
	for i in range(1, run.size()):
		k.bar(fork, run[i-1], run[i], 0.006, W.IRON, 12)
	for point in [run.front(),run.back()]:
		k.pin(fork, point, 0.017, 0.011, W.BRASS, 6)


func _oleo() -> void:
	k.sleeve(swing, -0.098, 0.043, 0.072, 0.042, W.STEEL)
	k.sleeve(steering, -0.130, 0.028, 0.082, 0.043, W.IRON)
	k.sleeve(steering, -0.191, 0.131, 0.061, 0.043, W.PAINT)
	k.sleeve(steering, -0.145, 0.008, 0.065, 0.043, W.BLUE)
	k.sleeve(steering, -0.216, 0.035, 0.065, 0.043, W.BLUE)
	k.sleeve(steering, -0.249, 0.025, 0.067, 0.043, W.STEEL)
	k.sleeve(steering, -0.265, 0.019, 0.062, 0.042, W.IRON)
	gland = k.sleeve(steering, -0.273, 0.004, 0.051, 0.041, W.BRASS)
	for i in 16:
		var angle := TAU*i/16
		var out := Vector3(cos(angle), 0, sin(angle))
		k.bar(steering, out*0.078+Vector3.UP*(-0.138), out*0.084+Vector3.UP*(-0.138),
			0.005, W.BRASS if i == 0 else W.STEEL, 6)
	k.block(steering, Vector3(0,-0.174,0.060), Vector3(0.054,0.032,0.004), W.BLUE)
	for i in 4:
		k.block(steering, Vector3(0.012*i-0.018,-0.174,0.063), Vector3(0.005,0.017-i*0.002,0.002), W.MINT)
	piston = k.bar(fork, Vector3(0,0.299,0), Vector3(0,0.568,0), 0.040, W.CHROME, 48)
	k.sleeve(fork, 0.316, 0.036, 0.055, 0.038, W.STEEL)
	collar = k.sleeve(fork, 0.335, 0.009, 0.052, 0.038, W.BLUE)


func _links() -> void:
	for node: Node3D in [upper, lower, knee]:
		k.pin(node, Vector3.ZERO, 0.104, 0.014, W.STEEL)
		for side: float in [-1, 1]:
			k.pin(node, Vector3.RIGHT*0.052*side, 0.006, 0.017, W.IRON)
			k.pin(node, Vector3.RIGHT*0.057*side, 0.009, 0.010, W.BRASS, 6)
	for side: float in [-1, 1]:
		var x := 0.041*side
		k.web(steering, x, 0.013, [[-0.194,0.035],[-0.195,0.095],[-0.231,0.102],[-0.233,0.030]], W.BLUE)
		k.web(fork, x, 0.013, [[0.285,0.004],[0.296,0.103],[0.330,0.102],[0.332,0.014]], W.STEEL)
		for node: Node3D in [upper,lower]:
			var rail := (0.023 if node == upper else 0.008)*side
			k.web(node, rail, 0.012, [[0,-0.017],[0,0.017],[0.087,0.012],
				[LINK,0.017],[LINK,-0.017],[0.087,-0.012]], W.ORANGE)
			for y in [0.0, LINK]:
				k.ring(node, Vector3(rail,y,0), 0.014, 0.021, 0.014, W.ORANGE)


func _along(node: Node3D, start: Vector3, end: Vector3) -> void:
	var axis := start.direction_to(end)
	node.transform = Transform3D(Basis(Vector3.RIGHT, axis, Vector3.RIGHT.cross(axis)), start)


func pose(compression_m: float, yaw_deg: float, fold_deg: float) -> void:
	swing.rotation.x = -deg_to_rad(fold_deg)
	steering.rotation.y = -deg_to_rad(yaw_deg)
	fork.position.y = compression_m - length
	var low := fork.position + LOWER
	var reach := sqrt(LINK*LINK - 0.25*UPPER.distance_squared_to(low))
	knee.position = UPPER.lerp(low, 0.5) + Vector3.BACK*reach
	_along(upper, UPPER, knee.position)
	_along(lower, low, knee.position)
	var end := swing.transform*CRANK
	_along(ram, ANCHOR, end)
	plunger.position.y = ANCHOR.distance_to(end)
