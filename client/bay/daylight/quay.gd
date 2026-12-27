extends "res://client/flight_art/geometry.gd"
## Service equipment on the floating apron, in deck-local metres.
const OCHRE := Color("f2af2f")
const CAB := Color("248294")
const TIRE := Color("202227")


func _tug(at: Vector3, yaw: float) -> void:
	var pose := Transform3D(Basis(Vector3.UP, yaw), at)
	box(pose * Vector3(0, 0.59, 0), Vector3(1.64, 0.52, 3.24), OCHRE, pose.basis)
	box(pose * Vector3(0, 0.29, 0), Vector3(1.65, 0.18, 3.48), TIRE, pose.basis)
	box(pose * Vector3(0, 0.53, 1.65), Vector3(0.82, 0.23, 0.09), TIRE, pose.basis)
	box(pose * Vector3(0, 1.24, 0.41), Vector3(1.56, 0.85, 1.42), CAB, pose.basis)
	box(pose * Vector3(0, 1.34, 1.13), Vector3(1.49, 0.59, 0.21), GLASS, pose.basis.rotated(pose.basis.x, -0.26))
	box(pose * Vector3(0, 1.69, 0.46), Vector3(1.72, 0.14, 1.65), WHITE, pose.basis)
	box(pose * Vector3(0.51, 1.86, 0.34), Vector3(0.17, 0.25, 0.17), ORANGE, pose.basis)
	for side in [-1, 1]:
		box(pose * Vector3(side * 0.78, 1.32, 0.44), Vector3(0.036, 0.56, 1.18), GLASS, pose.basis)
		box(pose * Vector3(side * 0.64, 0.56, 1.64), Vector3(0.27, 0.18, 0.05), WHITE, pose.basis)
		for axle in [-1, 1]:
			var hub := pose * Vector3(side * 0.94, 0.37, axle * 1.06)
			for i in 4:
				box(hub, Vector3(0.33, 0.74, 0.306), TIRE, pose.basis * Basis(Vector3.RIGHT, i * PI / 4))
			box(hub, Vector3(0.36, 0.33, 0.33), STEEL, pose.basis)


func populate() -> void:
	_tug(Vector3(8.16, 0, 4), -0.62)
	_tug(Vector3(-8.94, 0, 16.28), 1.16)
	for side in [-1, 1]:
		var x: float = side * 12.48
		box(Vector3(x, 0, 0), Vector3(0.44, 0.31, 46), DARK)
		for y in [0.64, 1.11]:
			box(Vector3(x, y, 0), Vector3(0.065, 0.065, 46), OCHRE)
		for i in 24:
			box(Vector3(x, 0.57, i * 2 - 23), Vector3(0.082, 1.14, 0.082), STEEL)
		for z in [-19, -3, 13]:
			var lamp := Vector3(x, 0, z)
			drum(0, 5.84, 0.098, STEEL, lamp, 8)
			box(lamp + Vector3.UP * 5.8, Vector3(1.59, 0.18, 0.45), DARK)
			box(lamp + Vector3.UP * 5.71, Vector3(1.38, 0.14, 0.49), WHITE)
	# A pair of service masts above the transfer cradle.
	for side in [-1, 1]:
		var mast := Vector3(side * 6.2, 0, -19.2)
		box(mast, Vector3(3.46, 0.74, 5.26), STEEL)
		for leg in [-0.76, 0.76]:
			box(mast + Vector3(leg, 4.21, 0), Vector3(0.26, 8.42, 1.61), WHITE)
		for i in 5:
			var p := mast + Vector3(0, 1.63 * i, 0.81)
			strut(p + Vector3.LEFT * 0.76, p + Vector3(0.76, 1.63, 0), 0.16, CAB)
			box(p + Vector3.UP * 1.63, Vector3(1.75, 0.14, 1.8), CAB)
		box(mast + Vector3.UP * 8.56, Vector3(2.26, 0.62, 2.26), ORANGE)
		box(mast + Vector3(-side * 1.81, 6.81, 0), Vector3(3.88, 0.32, 0.79), OCHRE)
