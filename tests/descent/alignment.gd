extends "res://tests/descent/cases.gd"
## The body axes used by manual control are +pitch X, +roll Y, +yaw -Z.
const Align = preload("res://core/descent/alignment.gd")
const UP := [0.0, 1.0, 0.0]


func _initialize() -> void:
	var straight := Align.measure(UP, F.IDENTITY, UP)
	check("aim.upright", straight.tilt_rad, 0.0)
	check("aim.pitch", straight.pitch_rad, 0.0)
	check("aim.yaw", straight.yaw_rad, 0.0)
	var inverted := Align.measure([0.0, -1.0, 0.0], F.IDENTITY, UP)
	check("aim.inverted", inverted.tilt_rad, PI)
	check("aim.ambiguous", inverted.pitch_rad, null)
	var east := Align.measure([0.0, 0.0, -320000.0], F.IDENTITY, UP)
	check("aim.east", east.pitch_rad, -PI/2, 1e-14)
	var rotated := F.spin(F.IDENTITY, [0.0, 1.0, 0.0], PI*0.5)
	var roll := Align.measure([0.0, 0.0, -320000.0], rotated, UP)
	check("aim.rolled", roll.pitch_rad, 0.0, 1e-14)
	check("aim.axis", roll.yaw_rad, PI/2, 1e-14)
	var angled := Align.measure(UP, F.IDENTITY, [0.6, 0.8, 0.0])
	check("aim.offset", angled.yaw_rad, -asin(0.6), 1e-14)
	var nose_down := F.spin(F.IDENTITY, [-0.8, 0.0, 0.6], 0.023)
	var demand := Align.measure(UP, nose_down, UP)
	check("aim.pitch_control", demand.pitch_rad, 0.0184, 1e-13)
	check("aim.yaw_control", demand.yaw_rad, 0.0138, 1e-13)
	finish()
