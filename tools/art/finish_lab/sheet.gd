extends SubViewport
## Assemble a labeled contact sheet after metering the raw, unannotated frames.
const WHITE := Color("f5f0e2")
const QUIET := Color("9bb9cd")
const ACCENT := Color("f4ad62")
const WIDTH := 624


func _panel(rect: Rect2i, color: Color) -> void:
	var panel := ColorRect.new()
	panel.position = rect.position
	panel.size = rect.size
	panel.color = color
	add_child(panel)


func _label(x: int, y: int, text: String, px: int, color: Color, width := 0) -> void:
	var label := Label.new()
	label.text = text
	label.position = Vector2(x, y)
	label.add_theme_font_size_override("font_size", px)
	label.add_theme_color_override("font_color", color)
	if width:
		label.size.x = width
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(label)


func layout(pairs: Array) -> void:
	size = Vector2i(1440, 1440)
	disable_3d = true
	render_target_update_mode = SubViewport.UPDATE_ONCE
	_panel(Rect2i(Vector2i.ZERO, size), Color("101c26"))
	_panel(Rect2i(28, 27, 6, 42), ACCENT)
	_label(51, 19, "Spacecraft finishes", 38, WHITE)
	_label(1040, 35, "OPEN ORBIT    /    MATERIAL STUDY", 18, QUIET)
	for col in 2:
		var x := 152 + col * 640
		_label(x, 92, ["Current flight shader", "Estimated PBR settings"][col], 24, WHITE)
		var names := ["Ceramic", "Metal", "Paint", "Glass", "Gray"]
		for i in names.size():
			_label(x + [80, 217, 353, 490, 583][i] - 40, 138, names[i], 17, QUIET, 80)
	for j in pairs.size():
		var pair: Dictionary = pairs[j]
		var y := 172 + 184 * j
		var height := 88 if pair.low else 180
		var centre := y + floori(height / 2.0)
		_label(23, centre - 28, "Low detail" if pair.low else pair.rig.capitalize(), 19, WHITE)
		_label(23, centre + 2, "Workshop" if pair.low else "%d°" % pair.angle, 18, ACCENT)
		for col in 2:
			var x := 152 + col * 640
			_panel(Rect2i(x, y, WIDTH, height), Color("1c2d3b"))
			var picture := TextureRect.new()
			picture.texture = ImageTexture.create_from_image(pair.images[col])
			picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			picture.position = Vector2(x + 208, y + 14) if pair.low else Vector2(x, y)
			picture.size = Vector2(208, 60) if pair.low else Vector2(WIDTH, height)
			add_child(picture)
	_label(152, 1389, "Covers  Ø 0.80 m     •     Fixed exposure  1.0     •     Neutral cards  80% / 18% / 4%", 17, QUIET)
	_label(1127, 1389, "Low detail  208 × 60 px", 17, QUIET)
