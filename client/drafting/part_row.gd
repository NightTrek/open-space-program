extends Button
## Compact vector profiles remain sharp at non-integer desktop scales.
const Catalog = preload("res://core/parts/catalog.gd")
const UI = preload("res://client/program/palette.gd")
const Style = preload("res://client/drafting/workshop_style.gd")
const Sites = preload("res://client/drafting/sites.gd")
var part := {}
var pinned := false
var chosen := false
var subtitle := ""


func cancel_press() -> void:
	# Disabling a button clears its pending click without firing pressed.
	if not disabled and is_pressed():
		disabled = true
		disabled = false


func bind(data: Dictionary, active: bool, favourite: bool, site := {}) -> void:
	if part.get("id") != data.get("id"):
		cancel_press()
	part = data
	pinned = favourite
	chosen = active
	visible = not part.is_empty()
	if not visible:
		return
	var kind := str(part.category)
	if part.engine.has("feeds") or (site and part.engine):
		kind = "%.1f kN at deck" % (Sites.engine(part, site).thrust_n * 0.001)
	elif not part.engine.is_empty():
		kind = "%.1f kN" % (part.engine.thrust_n * 0.001)
	elif part.fuel_kg > 0.0:
		var fill: String = Catalog.PROPELLANTS[part.propellant].get("role", part.propellant.capitalize())
		kind = "%s   %s" % [kg(part.fuel_kg), fill]
	elif not part.surfaces.is_empty():
		kind = "%.2f m²" % part.surfaces[0].area_m2
	subtitle = "%s   ·   %s" % [kg(part.dry_kg), kind]
	tooltip_text = "%s   /   %s\n%s\n%s   ·   %.2f m long\nChoose to preview or drag onto the vehicle." % [
		part.name, part.id, subtitle, part.material.capitalize(), part.length_m]
	accessibility_name = part.name + ", " + subtitle
	Style.row(self, active)
	queue_redraw()


static func kg(mass: float) -> String:
	if mass >= 1000:
		return "%.2f t" % (mass * 0.001)
	return ("%.1f kg" if mass != floorf(mass) else "%.0f kg") % mass


func _get_drag_data(_at_position: Vector2) -> Variant:
	# The viewport can still ask for a drag after the old press was cancelled.
	if not is_pressed() or part.is_empty() or disabled or not is_visible_in_tree():
		return null
	var ghost := Label.new()
	ghost.text = "  +  " + part.name + "  "
	ghost.add_theme_stylebox_override("normal", UI.box(UI.LIME))
	ghost.add_theme_color_override("font_color", UI.DARK)
	set_drag_preview(ghost)
	return {"source": "hardware", "part_id": part.id}


func _draw() -> void:
	if part.is_empty():
		return
	var font := get_theme_default_font()
	var hue: Color = part.accent
	var fg := UI.LIME if chosen else UI.TEXT
	var secondary := UI.TEXT if chosen else UI.SUB
	if chosen:
		draw_rect(Rect2(1, 8, 3, 34), UI.LIME)
	var label := str(part.name)
	var available := size.x - (77 if pinned else 62)
	var font_size := 15
	if font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > available:
		font_size = 13
	draw_string(font, Vector2(56, 20), label, HORIZONTAL_ALIGNMENT_LEFT, available, font_size, fg)
	draw_string(font, Vector2(56, 39), subtitle, HORIZONTAL_ALIGNMENT_LEFT, size.x - 62, 12, secondary)
	if pinned:
		draw_string(font, Vector2(size.x - 21, 21), "★", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, UI.SUN)
	_profile(hue)


func _profile(c: Color) -> void:
	var steel := Color("c6d6dd")
	var shadow := Color("567284")
	var dark := Color("172939")
	draw_set_transform(Vector2(27, 25))
	match part.shape:
		"engine", "thruster", "booster":
			_motor(c)
		"jet":
			draw_circle(Vector2.ZERO, 15, steel, true, -1.0, true)
			draw_circle(Vector2.ZERO, 13, dark, true, -1.0, true)
			for i in 12:
				var blade := TAU * i / 12.0
				draw_line(Vector2.RIGHT.rotated(blade) * 4, Vector2.RIGHT.rotated(blade + 0.28) * 11, shadow, 2, true)
			draw_circle(Vector2.ZERO, 4, c, true, -1.0, true)
		"tank", "sphere":
			var radius := 13 if part.shape == "sphere" else 10
			draw_style_box(UI.box(shadow, radius), Rect2(-radius, -15, 2 * radius, 30))
			draw_style_box(UI.box(steel, radius), Rect2(1 - radius, -15, 2 * radius - 5, 29))
			_band(-10, 10, radius, steel)
			_band(-6, 6, radius, c)
			for y in [-11, 9]:
				_band(y, y + 2, radius + 1, Color("7c8990"))
			draw_line(Vector2(-radius + 2, -11), Vector2(-radius + 2, 10), steel, 1.4, true)
		"fuselage", "cabin":
			draw_style_box(UI.box(steel, 7), Rect2(-10, -15, 20, 30))
			draw_rect(Rect2(-10, -8, 20, 16), c)
			draw_rect(Rect2(5, -12, 4, 24), Color(0.06, 0.13, 0.19, 0.36))
			draw_rect(Rect2(-6, -12, 2, 24), Color(1, 1, 1, 0.35))
			for y in [-9, 8]:
				draw_rect(Rect2(-11, y, 22, 2), shadow)
		"wing", "fin", "control":
			draw_colored_polygon(PackedVector2Array([Vector2(-14, 9), Vector2(11, -14), Vector2(14, -10),
				Vector2(6, 8), Vector2(-7, 14)]), c)
			draw_line(Vector2(7, -7), Vector2(-5, 10), steel, 2, true)
		"capsule", "cockpit", "cone", "fairing":
			draw_colored_polygon(PackedVector2Array([Vector2(-12, 10), Vector2(-4, -14), Vector2(4, -14),
				Vector2(12, 10)]), steel)
			draw_rect(Rect2(-5, -5, 10, 6), dark)
			draw_rect(Rect2(-13, 9, 26, 5), c)
		"chute":
			draw_arc(Vector2(0, -2), 13, PI, TAU, 26, c, 4, true)
			for x in [-12, 0, 12]:
				draw_line(Vector2(x, -2), Vector2(0, 11), steel, 1, true)
			draw_rect(Rect2(-4, 9, 8, 7), c)
		"gear", "wheel":
			draw_line(Vector2(-6, -15), Vector2(4, 7), c, 4, true)
			draw_circle(Vector2(3, 6), 9, shadow)
			draw_circle(Vector2(3, 6), 5, steel)
		"decoupler", "port", "ring", "adapter":
			draw_arc(Vector2.ZERO, 12, 0, TAU, 24, steel, 3, true)
			draw_arc(Vector2.ZERO, 8, 0, TAU, 24, c, 3, true)
			for i in 4:
				draw_circle(Vector2.RIGHT.rotated(i * PI / 2.0) * 13, 2.2, c)
		_:
			draw_rect(Rect2(-12, -11, 24, 22), shadow)
			draw_rect(Rect2(-10, -9, 20, 18), c)
			draw_rect(Rect2(-6, -6, 12, 12), dark)
			draw_line(Vector2(-13, 0), Vector2(13, 0), steel, 2)
			draw_line(Vector2(0, -12), Vector2(0, 12), steel, 2)
	draw_set_transform(Vector2.ZERO)


# Small catalogue silhouettes use vector paths and interpolated highlights.
# They stay sharp at fractional scales without rendering a scene per row.
func _band(top: float, bottom: float, radius: float, metal: Color) -> void:
	var shine := metal.lightened(0.52)
	var shade := metal.darkened(0.52)
	var seam := -0.37 * radius
	draw_polygon(PackedVector2Array([Vector2(-radius, top), Vector2(seam, top),
		Vector2(seam, bottom), Vector2(-radius, bottom)]), PackedColorArray([metal, shine, shine, metal]))
	draw_polygon(PackedVector2Array([Vector2(seam, top), Vector2(radius, top),
		Vector2(radius, bottom), Vector2(seam, bottom)]), PackedColorArray([shine, shade, shade, shine]))


func _motor(color: Color) -> void:
	var steel := Color("bdc8ce")
	var bronze := Color("be7f54")
	var steering: bool = part.shape == "thruster"
	var extended: bool = part.specs.get("cycle") == "closed expander"
	var wide := 8 if steering else 12
	var top := -4 if extended else 0
	var colors := [color, steel]
	if part.engine.has("feeds"):
		colors = part.engine.feeds.keys().map(Catalog.species_color)
	if part.shape == "booster":
		_band(-16, 0, 9, steel)
		_band(-9, -4, 9, color)
		wide = 8
	else:
		for i in 2:
			var x := (i * 2 - 1) * (wide - 3)
			draw_line(Vector2(x, -14), Vector2(x, top - 4), steel, 2.0, true)
			draw_line(Vector2(x, top - 4), Vector2(0, top - 1), steel, 1.6, true)
			draw_circle(Vector2(x, top - 5), 3.2, steel, true, -1.0, true)
			draw_circle(Vector2(x, top - 5), 2.3, colors[i], true, -1.0, true)
		_band(-15, -12, wide, steel)
		_band(top - 8, top - 1, 4, bronze if steering else steel)
	_band(top - 2, top + 1, 3, bronze)
	var edge := PackedVector2Array()
	var metal := Color("8d9398") if extended else steel
	for i in 13:
		edge.append(Vector2(2, top).bezier_interpolate(Vector2(2, top + 3),
			Vector2(wide - 1, 6), Vector2(wide, 14), i / 12.0))
	for side in [-1, 1]:
		var line := PackedVector2Array()
		for point in edge:
			line.append(Vector2(point.x * side, point.y))
		var face := line.duplicate()
		face.append(Vector2(0, 14))
		face.append(Vector2(0, top))
		var shades := PackedColorArray()
		for i in line.size():
			var tint := bronze if extended and line[i].y < 3 else metal
			shades.append(tint.darkened(0.25 if side < 0 else 0.62))
		shades.append(metal.lightened(0.34))
		shades.append(metal.lightened(0.34))
		draw_polygon(face, shades)
		draw_polyline(line, metal, 1.0, true)
	_band(13, 15, wide + 0.5, steel)
	draw_line(Vector2(-wide, 15), Vector2(wide, 15), Color("6b6462"), 1.0, true)
