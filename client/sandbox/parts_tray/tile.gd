extends Button
## One reusable hardware slot. A drag remains a request to the studio, even
## if it started on the selected part. The drop target owns every edit.
const Catalog = preload("res://core/parts/catalog.gd")
const GOLD := Color("ffce59")
const PALE := Color("f1f4fa")
const ACTIONS := "Click or Enter to choose. Drag to attach"
const DETAILS := "Right-click, Menu or Shift+F10 for details"
var part := {}
var chosen := false
var mass := ""
var capability := ""


static func box(fill: Color, edge: Color, weight := 1) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.set_corner_radius_all(4)
	style.bg_color = fill
	style.set_border_width_all(weight)
	style.border_color = edge
	return style


static func focus_ring() -> StyleBoxFlat:
	return box(Color.TRANSPARENT, Color("9ff4ff"), 2)


static func finish(button: Button, tint: Color) -> void:
	button.add_theme_stylebox_override("normal", box(tint, Color.TRANSPARENT, 0))
	button.add_theme_stylebox_override("pressed", box(Color("374352"), Color("90a4b9")))
	button.add_theme_stylebox_override("hover", box(Color("5f7081"), Color("a6bdcf")))
	button.add_theme_stylebox_override("focus", focus_ring())
	button.add_theme_stylebox_override("disabled", box(Color("343a44"), Color("494f58")))
	button.add_theme_color_override("font_color", PALE)
	button.add_theme_color_override("font_disabled_color", Color("a2adbb"))
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND


static func rating(p: Dictionary) -> String:
	var spec: Dictionary = p.specs
	if p.engine:
		var condition := "static" if p.engine.kind == "jet" else "vacuum"
		return "%s kN %s thrust" % [String.num(p.engine.thrust_n / 1000.0, 3), condition]
	if p.fuel_kg > 0:
		return "%s kg of %s" % [String.num(p.fuel_kg, 2), Catalog.species_name(p.propellant)]
	if p.surfaces:
		return "%.2f m² lifting area" % p.surfaces[0].area_m2
	if spec.has("seats"):
		return "%d seat%s" % [spec.seats, "" if spec.seats == 1 else "s"]
	if spec.has("capacity_j"):
		return "%s MJ storage" % String.num(spec.capacity_j * 1e-6, 3)
	if spec.has("generation_w"):
		return "%s W generation" % String.num(spec.generation_w, 1)
	if spec.has("intake_m2"):
		return "%.3f m² intake" % spec.intake_m2
	if spec.has("release_ns"):
		return "%s N·s release impulse" % String.num(spec.release_ns, 2)
	if spec.has("axial_n"):
		return "%s kN axial load" % String.num(spec.axial_n / 1000.0, 2)
	if spec.has("range_m"):
		return "%s km range" % String.num(spec.range_m / 1000.0, 2)
	return "%s  ·  %d K limit" % [p.material.capitalize(), p.temperature_k]


func bind(value: Dictionary, picked: String, hint: String = "") -> void:
	# Disarm the old press before this slot starts showing another part.
	if is_pressed() and part.get("id") != value.get("id"):
		disabled = true
		disabled = false
	part = value
	visible = not part.is_empty()
	chosen = visible and part.id == picked
	if not visible:
		accessibility_name = ""
		accessibility_description = ""
		return
	mass = "%s kg dry   ·   %s m long" % [String.num(part.dry_kg, 3), String.num(part.length_m, 3)]
	capability = rating(part)
	accessibility_name = part.name + (" (selected)" if chosen else "")
	var action := hint if chosen and hint else ACTIONS
	accessibility_description = "%s, %s, %s. %s. %s. %s. %s." % [
		part.id, part.category, part.family, mass, capability, action, DETAILS]
	queue_redraw()


func _draw() -> void:
	if chosen:
		# Leave a strip of slate between the folded corner and the focus ring.
		draw_rect(Rect2(4, 4, 2, size.y - 8), GOLD)
		draw_colored_polygon(PackedVector2Array([Vector2(4, 4), Vector2(20, 4), Vector2(4, 20)]), GOLD)


func _ready() -> void:
	set_process_input(false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_DRAG_END:
		set_process_input(false)


func _input(event: InputEvent) -> void:
	# Only the source tile listens for Escape, and only during its drag.
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().gui_cancel_drag()
		get_viewport().set_input_as_handled()


func _get_drag_data(_at: Vector2) -> Variant:
	# The viewport can still request a drag after the button was disarmed.
	if not is_pressed() or part.is_empty() or disabled or not is_visible_in_tree():
		return null
	var ghost := Label.new()
	ghost.text = "  " + part.name + "  "
	ghost.add_theme_stylebox_override("normal", box(Color("222932"), GOLD))
	ghost.add_theme_color_override("font_color", PALE)
	set_drag_preview(ghost)
	set_process_input(true)
	return {"source": "hardware", "part_id": part.id}
