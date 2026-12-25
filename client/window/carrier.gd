extends Node3D
## A deployed orbital service module above the remaining physical stages.

const Hull = preload("res://client/flight_art/vehicle.gd")
const Hardware = preload("res://client/window/hardware.gd")
var length_m := 0.0
var stages := 0
var _blueprint: Array
var _wings: Array[MeshInstance3D] = []


func build(ship: Dictionary, paint: Material) -> void:
	var all: Array = ship.get("design", {}).get("stages", [])
	var live := all.slice(int(ship.get("stage", 0)))
	if _blueprint == live and get_child_count() > 0:
		return
	_blueprint = live.duplicate(true)
	stages = live.size()
	_wings.clear()
	for child in get_children():
		child.free()
	var service := Hardware.new()
	service.bus()
	var module := service.finish("PressureModule", paint)
	module.position.y = -4.718
	add_child(module)
	var docking := Hardware.new()
	docking.dock()
	add_child(docking.finish("Dock", paint))
	var capsule := Hull.new()
	capsule.build_capsule()
	var crew := capsule.finish("Crew", paint)
	crew.position.y = -3.09
	add_child(crew)
	for side in [-1, 1]:
		var lattice := Hardware.new()
		lattice.wing(side)
		var wing := lattice.finish("Collector" + str(side), paint)
		wing.position = Vector3(side * 2.01, module.position.y, 0)
		_wings.append(wing)
		add_child(wing)
	length_m = 6.46
	var next := 1.115
	for i in range(stages - 1, -1, -1):
		var part: Dictionary = live[i]
		var radius := sqrt(float(part.get("area_m2", 0)) / PI)
		radius = next if radius == 0 else radius
		var volume := float(part.get("fuel_kg", 0)) / (1000.0 * PI * radius * radius)
		var h := 4.35 + 1.62 * pow(volume, 1.0 / 3.0)
		var hull := Hull.new()
		hull.build_stage(h, next / radius, i == 0 and stages > 1, i, i + 1 < stages)
		var cylinder := hull.finish("Tank" + str(i), paint)
		length_m += h * radius
		cylinder.position.y = -length_m
		cylinder.scale = Vector3.ONE * radius
		add_child(cylinder)
		next = radius


func point_collectors(star: Vector3) -> void:
	var light := basis.inverse() * star
	for wing in _wings:
		wing.rotation.x = atan2(-light.y, light.z)
