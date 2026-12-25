extends Control
## The panel reads an approach/1 snapshot. Only the flight controller can act on its intent.

signal retreat_requested

const INK := Color("ebf6ff")
const MUTED := Color("a6bfd1")
const MINT := Color("78f3cd")
const GOLD := Color("ffbf72")
const LINE := Color("28425a")
const BACK := Color("081524")
const RESPONSE_S := 1.0
const CAPTURE_M := 0.25
const LIMIT_MPS := 0.20
const DWELL_TICKS := 240
const FIELDS := ["Right", "Up", "Drift", "Angle", "Rate", "Dwell"]
const TITLES := ["Right", "Up", "Drift", "Axis error", "Rotation", "Capture ticks"]

var large_text := false:
	set(value):
		large_text = value
		if is_node_ready():
			_layout()
			queue_redraw()

var _labels := {}
var _retreat := Button.new()
var _text_button := Button.new()
var _offset := Vector2.ZERO
var _drift := Vector2.ZERO
var _dwell := 0
var _warning := false


func _ready() -> void:
	size = Vector2(760, 800)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for id in ["Frame", "Clearance", "RangeLabel", "ClosureLabel", "BrakingLabel",
			"Range", "Closure", "Braking", "Advisory", "Advice", "Escape"] + FIELDS:
		_add_label(id)
	for i in FIELDS.size():
		_add_label(FIELDS[i] + "Label")
		_labels[FIELDS[i] + "Label"].text = TITLES[i]
	_labels.Frame.text = "LOOM    /    PORT RELATIVE"
	_labels.RangeLabel.text = "Range"
	_labels.ClosureLabel.text = "Closure"
	_labels.BrakingLabel.text = "Brake distance"
	_labels.Escape.text = "Escape along the outward axis"
	_retreat.name = "Retreat"
	_retreat.text = "Retreat"
	_retreat.pressed.connect(func(): retreat_requested.emit())
	var style := StyleBoxFlat.new()
	style.bg_color = Color("1e3248")
	style.set_corner_radius_all(8)
	style.border_color = MUTED
	style.set_border_width_all(1)
	_text_button.name = "LargeText"
	_text_button.position = Vector2(614, 16)
	_text_button.size = Vector2(110, 48)
	_text_button.add_theme_font_size_override("font_size", 22)
	_text_button.pressed.connect(func(): large_text = not large_text)
	for button in [_retreat, _text_button]:
		button.focus_mode = Control.FOCUS_ALL
		button.add_theme_stylebox_override("normal", style)
		button.add_theme_color_override("font_color", INK)
		add_child(button)
	_layout()


func _add_label(id: String) -> void:
	var label := Label.new()
	label.name = id
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_labels[id] = label
	add_child(label)


func _place(id: String, x: int, y: int, w: int, h: int, pt: int, color: Color,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var label: Label = _labels[id]
	label.position = Vector2(x, y)
	label.add_theme_font_size_override("font_size", pt)
	label.add_theme_color_override("font_color", color)
	label.horizontal_alignment = align
	label.size = Vector2(w, h)


func _layout() -> void:
	var big := large_text
	_text_button.text = "Aa −" if big else "Aa +"
	_text_button.tooltip_text = "Restore regular text" if big else "Show larger text"
	_text_button.accessibility_name = _text_button.tooltip_text
	_place("Frame", 36, 16, 330, 48, 25 if big else 18, MINT)
	_place("Clearance", 374, 16, 220, 48, 30 if big else 19, INK, HORIZONTAL_ALIGNMENT_RIGHT)
	var names := ["Range", "Closure", "Braking"]
	for i in names.size():
		var x := 36 + i * 234
		_place(names[i] + "Label", x, 84, 222, 42, 30 if big else 18, MUTED)
		_place(names[i], x, 126, 222, 62, 38 if big else 32, INK)
	for i in FIELDS.size():
		if big:
			var x := 36 + (i % 3) * 234
			var y := 223 if i < 3 else 352
			_place(FIELDS[i] + "Label", x, y, 222, 42, 30, MUTED)
			_place(FIELDS[i], x, y + 42, 222, 60, 36, INK)
		else:
			var y := 229 + i * 51
			_place(FIELDS[i] + "Label", 410, y, 145, 40, 17, MUTED)
			_place(FIELDS[i], 558, y, 166, 40, 20, INK, HORIZONTAL_ALIGNMENT_RIGHT)
	_place("Advisory", 96, 508 if big else 581, 618, 43, 36 if big else 23, INK)
	_place("Advice", 58, 563 if big else 624, 654, 112 if big else 42, 30 if big else 19, INK)
	_labels.Advice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place("Escape", 36, 701, 474, 72, 29 if big else 18, MUTED)
	_labels.Escape.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_retreat.add_theme_font_size_override("font_size", 32 if big else 20)
	_retreat.position = Vector2(526, 705)
	_retreat.size = Vector2(198, 64)


func present(state: Dictionary) -> void:
	var distance: float = state.range_m
	var closure: float = state.closing_mps
	var decel: float = state.brake_mps2
	_offset = Vector2(state.lateral_m[0], state.lateral_m[1])
	_drift = Vector2(state.lateral_mps[0], state.lateral_mps[1])
	_dwell = state.dwell_ticks
	_retreat.disabled = state.locked
	var incoming := maxf(closure, 0)
	var braking := incoming * incoming / (2 * decel) if decel > 0 else INF
	_labels.Range.text = "%.2f m" % distance
	_labels.Closure.text = "%+.2f m/s" % closure
	_labels.Braking.text = "%.2f m" % braking if decel > 0 else "Unavailable"
	_labels.Clearance.text = "Cleared" if state.clearance else "No clearance"
	_labels.Right.text = "%+.2f m" % _offset.x
	_labels.Up.text = "%+.2f m" % _offset.y
	_labels.Drift.text = "%.2f m/s" % _drift.length()
	_labels.Angle.text = "%.1f°" % state.axis_error_deg
	_labels.Rate.text = "%.1f°/s" % state.angular_rate_deg_s
	_labels.Dwell.text = "%d / %d" % [_dwell, DWELL_TICKS]
	# The range display shows unpadded stopping distance. Warn a reaction interval early.
	var brake_now := closure > LIMIT_MPS and distance <= braking + incoming * RESPONSE_S + CAPTURE_M
	if state.locked:
		_advise("LOCKED", "Contact confirmed. The berth is secure.")
	elif state.get("missed", false):
		_advise("MISSED APPROACH", "Retreat clear of the port, then try again.", true)
	elif decel <= 0:
		_advise("BRAKES OFFLINE", "No braking available. Request assistance.", true)
	elif brake_now:
		_advise("BRAKE NOW", "Retreat if you cannot stop before the port.", true)
	elif not state.clearance:
		_advise("HOLD", "Request clearance before docking.", true)
	elif _dwell > 0:
		_advise("SOFT CAPTURE", "Hold alignment for two seconds to lock.")
	elif closure < 0:
		_advise("OPENING", "Moving away from the port.")
	elif distance <= 50.0 and closure >= 1.0:
		_advise("EXCESS SPEED", "Retreat. Enter the final 50 m below 1 m/s.", true)
	elif distance <= 50.0 and (absf(state.axis_error_deg) > 3 or absf(state.angular_rate_deg_s) > 1):
		_advise("ALIGN", "Align within 3° and slow rotation to 1°/s.", true)
	elif distance <= 50.0 and (_offset.length() > 0.08 or _drift.length() > LIMIT_MPS):
		_advise("ALIGN", "Center the tug and cancel lateral drift.", true)
	elif distance <= 50.0:
		_advise("FINAL APPROACH", "Match speed to 0.20 m/s or less at contact.")
	else:
		_advise("APPROACH", "Slow below 1 m/s before the final 50 m.")
	queue_redraw()


func _advise(title: String, body: String, warning := false) -> void:
	_labels.Advisory.text = title
	_labels.Advice.text = body
	_warning = warning


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), BACK)
	for y in [75, 200]:
		draw_line(Vector2(36, y), Vector2(724, y), LINE, 1)
	if not large_text:
		_draw_scope()
		for row in 5:
			var y := 275 + row * 51
			draw_line(Vector2(410, y), Vector2(724, y), LINE, 1)
	var strip := 489 if large_text else 565
	var accent := GOLD if _warning else MINT
	draw_rect(Rect2(36, strip, 688, 116 if not large_text else 192),
			Color("412b20") if _warning else Color("123341"))
	draw_rect(Rect2(36, strip, 4, 116 if not large_text else 192), accent)
	var p := Vector2(68, strip + (45 if large_text else 42))
	if _warning:
		draw_polyline(PackedVector2Array([p + Vector2(0, -15), p + Vector2(16, 13),
			p + Vector2(-16, 13), p + Vector2(0, -15)]), GOLD, 2.5, true)
		draw_line(p + Vector2(0, -5), p + Vector2(0, 3), GOLD, 3)
		draw_circle(p + Vector2(0, 8), 1.6, GOLD)
	else:
		draw_circle(p, 12, MINT, false, 2.5, true)
		draw_circle(p, 4, MINT)
	var progress := clampf(float(_dwell) / DWELL_TICKS, 0, 1)
	draw_rect(Rect2(36, 686, 688 * progress, 4), MINT)


func _draw_scope() -> void:
	var center := Vector2(208, 365)
	draw_circle(center, 145, Color("0d2032"))
	for radius in [45, 93, 145]:
		draw_arc(center, radius, 0, TAU, 96, LINE, 1.5, true)
	for i in 48:
		var ray := Vector2.RIGHT.rotated(TAU * i / 48)
		draw_line(center + ray * 145, center + ray * (132 if i % 4 == 0 else 139), MUTED, 1.5, true)
	for ray in [Vector2.LEFT, Vector2.UP, Vector2.RIGHT, Vector2.DOWN]:
		draw_line(center + ray * 14, center + ray * 129, LINE, 1, true)
	# The inner ring is the 8 cm capture tolerance. Saturate outlying offsets at the rim.
	var scale_px := 45.0 / 0.08
	var to_screen := Vector2(1, -1) * scale_px
	var marker := center + (_offset * to_screen).limit_length(126)
	var drift_end := center + ((_offset + _drift) * to_screen).limit_length(130)
	draw_circle(center, 45, MINT, false, 2.0, true)
	draw_line(marker, drift_end, GOLD, 2.5, true)
	draw_circle(drift_end, 3, GOLD)
	var diamond := PackedVector2Array([marker + Vector2.UP * 10, marker + Vector2.RIGHT * 10,
			marker + Vector2.DOWN * 10, marker + Vector2.LEFT * 10])
	draw_colored_polygon(diamond, INK)
	draw_string(ThemeDB.fallback_font, Vector2(36, 541), "Offset   /   8 cm ring   /   1 s drift",
			HORIZONTAL_ALIGNMENT_CENTER, 344, 17, MUTED)
