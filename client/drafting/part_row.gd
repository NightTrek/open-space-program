extends Button
## Compact vector profiles remain sharp at non-integer desktop scales.
const Catalog = preload("res://core/parts/catalog.gd")
const UI = preload("res://client/program/palette.gd")
var part := {}
var pinned := false
var chosen := false
var subtitle := ""


func bind(data: Dictionary, active: bool, favourite: bool) -> void:
	part = data
	pinned = favourite
	chosen = active
	visible = not part.is_empty()
	if not visible:
		return
	var kind := str(part.category)
	if part.engine.has("feeds"):
		kind = "%.1f kN at deck" % (Catalog.performance(part, Catalog.P0).thrust_n * 0.001)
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
	UI.paint(self, Color("194343") if active else Color("142c40"))
	queue_redraw()


static func kg(mass: float) -> String:
	if mass >= 1000:
		return "%.2f t" % (mass * 0.001)
	return ("%.1f kg" if mass != floorf(mass) else "%.0f kg") % mass


func _get_drag_data(_at_position: Vector2) -> Variant:
	if part.is_empty():
		return null
	var ghost := Label.new()
	ghost.text = "  +  " + part.name + "  "
	ghost.add_theme_stylebox_override("normal", UI.box(UI.SEA))
	ghost.add_theme_color_override("font_color", UI.DARK)
	set_drag_preview(ghost)
	return {"source": "hardware", "part_id": part.id}


func _draw() -> void:
	if part.is_empty():
		return
	var font := get_theme_default_font()
	var hue: Color = part.accent
	var fg := UI.SEA if chosen else UI.TEXT
	var secondary := Color("bddee0") if chosen else UI.SUB
	draw_style_box(UI.box(Color("081927"), 6), Rect2(7, 5, 40, 40))
	if chosen:
		draw_rect(Rect2(1, 8, 3, 34), UI.SEA)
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
		"engine", "jet", "booster":
			if part.engine.has("feeds"):
				var oxidizer: String = part.engine.feeds.keys()[1]
				draw_rect(Rect2(7, -9, 3, 11), Catalog.species_color(oxidizer))
			draw_rect(Rect2(-10, -14, 20, 4), c)
			draw_rect(Rect2(-7, -9, 14, 6), steel)
			draw_rect(Rect2(-8, -8, 3, 11), shadow)
			draw_rect(Rect2(-4, -4, 8, 7), c)
			draw_colored_polygon(PackedVector2Array([Vector2(-4, 1), Vector2(4, 1), Vector2(10, 13), Vector2(-10, 13)]), steel)
			draw_rect(Rect2(-11, 12, 22, 3), shadow)
		"tank", "fuselage", "cabin", "sphere":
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
