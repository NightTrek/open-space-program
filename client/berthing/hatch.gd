extends "res://client/flight_art/geometry.gd"
## Recessed detail inside the existing Haven socket, normalized by outer
## radius. Local y=0 is the plane used by the port solver. The face remains
## clear so nose and aft collars can meet in the same physical plane.
const ENAMEL := Color("bdcfe0")
const INK := Color("121e30")
const POLISHED := Color("dbe7ee")


func build(shell: MeshInstance3D, radius: float, reversed: bool) -> void:
	if not reversed:
		# The catalogue face is inset below the alignment studs. Printed
		# sectors and fiducials stay inside the existing metal envelope.
		var y := -shell.get_aabb().size.y/(21.0*radius)+0.002
		ring(y,0.958,y,0.937,INK,Vector3.ZERO,96)
		ring(y,0.749,y,0.726,STEEL,Vector3.ZERO,96)
		for i in 12:
			var a := TAU*i/12.0
			ring(y,0.910,y,0.769,DARK,Vector3.ZERO,9,a+0.094,0.33)
			ring(y+0.003,0.898,y+0.003,0.779,STEEL,Vector3.ZERO,9,a+0.107,0.305)
			for j in 3:
				detail(a+0.20+j*0.058,y+0.006,0.84,Vector3(0.029,0.004,0.079),GOLD if i%3==0 else INK)
			for signum in [-1,1]:
				drum(y,0.005,0.017,INK,radial(a+signum*0.073)*0.928,6)
	# Two labyrinth seals and a pressure door.
	drum(-0.253,0.042,0.616,INK)
	drum(-0.211,0.041,0.584,STEEL)
	drum(-0.170,0.009,0.538,GASKET)
	drum(-0.161,0.014,0.452,ENAMEL)
	drum(-0.147,0.008,0.374,DARK)
	drum(-0.139,0.006,0.329,INK)
	# Mechanical indexing dogs, keyway and sighting markers.
	for i in 12:
		var t := TAU*i/12.0
		detail(t,-0.149,0.544,Vector3(0.109,0.054,0.073),DARK)
		detail(t,-0.118,0.543,Vector3(0.072,0.018,0.045),GOLD if i % 3 else LAMP)
		for side in [-1,1]:
			drum(-0.172,0.016,0.013,STEEL,radial(t+0.173*side)*0.493,6)
		var pin := radial(t)*0.418
		drum(-0.148,0.013,0.017,DARK,pin,12)
		drum(-0.134,0.019,0.011,POLISHED,pin,6)
		if i % 3 == 0:
			detail(t,-0.148,0.470,Vector3(0.033,0.048,0.121),LAMP if i else ORANGE)
			detail(t,-0.121,0.354,Vector3(0.020,0.026,0.096),POLISHED)
			for side in [-1,1]:
				detail(t+0.080*side,-0.156,0.482,Vector3(0.011,0.018,0.039),WHITE)
		else:
			detail(t,-0.143,0.356,Vector3(0.053,0.02,0.017),STEEL)
	# High-visibility handwheel. A white tooth denotes its zero position.
	drum(-0.132,0.059,0.081,STEEL,Vector3.ZERO,12)
	drum(-0.072,0.012,0.063,DARK,Vector3.ZERO,6)
	drum(-0.059,0.013,0.034,GOLD,Vector3.ZERO,6)
	for i in 6:
		var a := radial(i*TAU/6.0)
		strut(a*0.058-Vector3.UP*0.091,a*0.266-Vector3.UP*0.072,0.027,ORANGE)
		detail(i*TAU/6.0,-0.076,0.260,Vector3(0.072,0.037,0.051),WHITE if not i else GOLD)
	ring(-0.103,0.251,-0.103,0.275,ORANGE)
	ring(-0.103,0.275,-0.063,0.275,ORANGE)
	ring(-0.063,0.275,-0.057,0.251,GOLD)
	ring(-0.057,0.251,-0.103,0.251,ORANGE)
	var hatch := finish("Hatch",shell.material_override)
	shell.add_child(hatch)
	var facing := Basis(Vector3.BACK,PI) if reversed else Basis.IDENTITY
	hatch.transform = Transform3D(facing.scaled(Vector3.ONE*radius),facing.y*shell.get_aabb().size.y*0.5)


# The avionics ring on an uncovered tail has a recessed service plate.
func underside(shell: MeshInstance3D, radius: float) -> void:
	drum(-0.078,0.022,0.718,DARK)
	drum(-0.056,0.011,0.633,STEEL)
	drum(-0.045,0.009,0.486,INK)
	drum(-0.036,0.013,0.267,STEEL,Vector3.ZERO,12)
	drum(-0.023,0.009,0.203,DARK,Vector3.ZERO,12)
	for i in 12:
		var t := TAU*i/12
		drum(-0.045,0.015,0.032,INK,radial(t)*0.56,6)
		detail(t,-0.052,0.682,Vector3(0.141,0.026,0.039),GOLD if i%3==0 else POLISHED)
		if i%2==0:
			detail(t,-0.025,0.367,Vector3(0.084,0.025,0.211),METAL)
		else:
			detail(t,-0.017,0.367,Vector3(0.139,0.010,0.051),LAMP if i==1 else ORANGE)
	var cover := finish("AccessPlate",shell.material_override)
	shell.add_child(cover)
	var facing := Basis(Vector3.BACK,PI)
	cover.transform = Transform3D(facing.scaled(Vector3.ONE*radius),facing.y*shell.get_aabb().size.y*0.5)
