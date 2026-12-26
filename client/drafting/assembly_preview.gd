extends "res://client/studios/view.gd"
## The shared assembly camera keeps preview picking and hardware identical
## to the workshop. The overlay marks only a selected unoccupied socket.
const UI = preload("res://client/program/palette.gd")
var socket := {}
var _marker: Control


func _ready() -> void:
	super()
	focus_mode = FOCUS_ALL
	accessibility_name = "Assembly preview. Drag to rotate, scroll to zoom."
	_marker = Control.new()
	_marker.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_marker)
	_marker.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_marker.draw.connect(_mark)


func show_part(branch: Dictionary, member: int, port: Dictionary, spread: bool) -> void:
	socket = port
	var model := {"bay": branch.bay, "parts": branch.parts}
	var flags := {"axes": true, "exploded": 0.75 if spread else 0.0}
	present(model, member, [], flags)
	_marker.queue_redraw()


func _look() -> void:
	super()
	if _marker:
		_marker.queue_redraw()


func socket_pixel() -> Vector2:
	if not socket or not rig.actors.has(socket.member):
		return ABSENT
	# Recover this member's local socket. The rendered transform includes
	# the hangar rotation, floor offset and any exploded-view displacement.
	var pose: Transform3D = rig.items[socket.member].transform
	var piece: MeshInstance3D = rig.actors[socket.member]
	var anchor := piece.to_global(pose.affine_inverse() * Vector3(socket.position))
	return ABSENT if camera.is_position_behind(anchor) else camera.unproject_position(anchor)


func _mark() -> void:
	var pixel := socket_pixel()
	if not Rect2(Vector2.ZERO, size).has_point(pixel):
		return
	var tint := UI.SEA if socket.get("kind") == "radial" else UI.SUN
	var title: String = "%s   ·   #%d" % [socket.id.capitalize(), socket.member]
	var font := get_theme_default_font()
	var width := font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x + 22
	var dx := 42.0 if pixel.x < size.x/2.0 else -42.0-width
	var at := Vector2(clampf(pixel.x+dx, 6, size.x-width-6), pixel.y+(-48.0 if pixel.y > 64 else 19.0))
	var end := at + Vector2(0.0 if dx > 0 else width, 15.0)
	_marker.draw_line(pixel, end, UI.DARK, 4.0, true)
	_marker.draw_line(pixel, end, tint, 1.5, true)
	_marker.draw_circle(pixel, 8.0, UI.DARK, true, -1.0, true)
	_marker.draw_arc(pixel, 7.0, 0, TAU, 30, tint, 2.0, true)
	_marker.draw_circle(pixel, 2.0, tint, true, -1.0, true)
	_marker.draw_style_box(UI.box(UI.DARK, 6, tint), Rect2(at, Vector2(width,30)))
	_marker.draw_string(font, at+Vector2(11,20), title, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, tint)
