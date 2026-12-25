extends Control
## Ship systems inspector. All mutations go through the campaign API.

signal navigate(page: String)
signal message(text: String)
signal jump(seconds: float)

const UI = preload("res://client/program/palette.gd")
const SkyPlot = preload("res://client/relay/sky.gd")
const LOADS := {"command": "Command", "life": "Life support", "radio": "Radio", "science": "Science"}
const SWITCHES := {
	"Antenna": "Transmit and receive this vessel’s radio signals.",
	"Relay": "Forward signals for the rest of the fleet when this radio has power.",
	"Loom": "Use the orbiting station as a relay for all vessels.",
	"Delay": "Include light travel time for all radio paths. Data rate still affects transfer time.",
	"Point": "Track the other antenna. An unpointed antenna cannot exchange signals.",
}

var _world
var _network
var _last_state := {}
var _tag := ""
var _reading := {}
var _buttons := {}
var _fields := {}
var _history := []
var _selected_id := ""
var _notice := ""
var _failed := false
var _uplink_id := ""


func _ready() -> void:
	size = Vector2(1280, 800)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_button("GoHome", "Program  →", Rect2(777, 95, 113, 41), navigate.emit.bind("Home"))
	_button("GoRoutes", "Routes", Rect2(777, 95, 113, 41), navigate.emit.bind("Routes"))
	_button("GoFlight", "Flight", Rect2(900, 95, 96, 41), navigate.emit.bind("Flight"))
	_button("Jump60", "+ 60 s", Rect2(1006, 95, 112, 41), jump.emit.bind(60.0))
	_button("Jump600", "+ 600 s", Rect2(1128, 95, 128, 41), jump.emit.bind(600.0))
	_field("SolarW", Rect2(44, 304, 163, 39))
	_field("Capacity", Rect2(220, 304, 164, 39))
	var row := 0
	for key in LOADS:
		var suffix: String = key.capitalize()
		var y := 399 + row * 50
		_button("Load" + suffix, LOADS[key], Rect2(44, y, 117, 38), _toggle_load.bind(key))
		_field("Watts" + suffix, Rect2(171, y, 68, 38))
		_field("Rank" + suffix, Rect2(249, y, 55, 38))
		_fields["Rank" + suffix].tooltip_text = "Lower numbers draw first. Tied loads share the available power."
		row += 1
	_button("SetPower", "Apply settings", Rect2(44, 642, 155, 44), _power, true)
	_button("Recharge", "Shore power", Rect2(209, 642, 175, 44), _recharge)
	var labels := ["Antenna", "Relay", "Loom", "Delay"]
	for i in labels.size():
		var id: String = labels[i]
		_button(id, id, Rect2(440 + i * 102, 467, 94, 40), _switch.bind(id))
	_field("Band", Rect2(440, 552, 68, 38))
	_field("RadioRate", Rect2(518, 552, 119, 38))
	_field("RangeKm", Rect2(647, 552, 193, 38))
	_button("Point", "Tracking", Rect2(440, 609, 149, 40), _switch.bind("Point"))
	_button("SetRadio", "Apply radio settings", Rect2(599, 609, 241, 40), _radio)
	_field("Instrument", Rect2(896, 249, 191, 40), "Orbit scan")
	_field("Bytes", Rect2(1096, 249, 140, 40), "65536")
	_button("Observe", "Record observation", Rect2(896, 301, 340, 43), _observe, true)
	_button("PrevRecord", "‹", Rect2(1152, 368, 37, 37), _choose.bind(-1))
	_button("NextRecord", "›", Rect2(1199, 368, 37, 37), _choose.bind(1))
	_field("Validity", Rect2(896, 641, 106, 44), "120")
	_button("RemoteScience", "Send science switch", Rect2(1012, 641, 224, 44), _remote)
	_fields.Validity.tooltip_text = "Seconds from now until an undelivered command expires."
	_fields.Capacity.tooltip_text = "Increasing capacity preserves the original charge. Shrinking it removes any excess."
	_fields.Band.tooltip_text = "Both antennas need the same band. Cairn and Loom use X."
	_refresh(false)


func _button(id: String, title: String, rect: Rect2, action: Callable, accent := false) -> void:
	_buttons[id] = UI.button(self, id, rect, title, action, accent, 15)


func _field(id: String, rect: Rect2, initial := "") -> void:
	var f := LineEdit.new()
	f.name = id
	f.position = rect.position
	f.size = rect.size
	f.alignment = HORIZONTAL_ALIGNMENT_CENTER
	f.text = initial
	f.add_theme_stylebox_override("normal", UI.box(UI.DARK, 7, UI.EDGE))
	f.add_theme_stylebox_override("focus", UI.box(Color.TRANSPARENT, 7, UI.SEA))
	f.add_theme_color_override("font_color", UI.TEXT)
	f.add_theme_font_size_override("font_size", 16)
	add_child(f)
	_fields[id] = f


func present(world) -> void:
	var tag: String = world.pod_tag(world.selected) if world.selected >= 0 else ""
	var changed: bool = _tag != tag or not is_same(_last_state, world.network.state)
	_world = world
	_network = world.network
	_last_state = _network.state
	_tag = tag
	if changed:
		_notice = ""
		_uplink_id = ""
		_selected_id = ""
	_refresh(changed)


func _toggle(button: Button, active: bool) -> void:
	if button.name in SWITCHES:
		button.text = ("● " if active else "○ ") + String(button.name)
		button.tooltip_text = ("On. " if active else "Off. ") + SWITCHES[button.name]
	if button.get_meta("active", not active) == active:
		return
	button.set_meta("active", active)
	UI.paint(button, Color("194943") if active else Color("1b2b3c"), UI.SEA if active else UI.SUB)


func _refresh(read_back: bool) -> void:
	_reading = _network.inspect(_tag) if _network else {}
	var available := not _reading.is_empty()
	for c in get_children():
		c.visible = not available if c == _buttons.GoHome else available
	queue_redraw()
	if not available:
		return
	var state: Dictionary = _network.state
	var n: Dictionary = state.nodes[_tag]
	var port: String = _world.port(_world.selected) if _world.has_method("port") else ""
	_buttons.Recharge.disabled = port.is_empty()
	_buttons.Recharge.text = "Shore power"
	_buttons.Recharge.tooltip_text = "Connect at a port to use its energy store."
	if port:
		var store: int = _world.exchange.state.ports[port].energy_j
		var amount: float = minf(store, floor(n.capacity_j - n.charge_j))
		_buttons.Recharge.text = "Draw %.2f kJ" % (amount / 1000.0) if amount > 0 else "Shore power"
		_buttons.Recharge.tooltip_text = "%s has %d J available. Refill from Trade → Workshop." % [port.capitalize(), store]
	if read_back:
		_fields.SolarW.text = str(n.solar_w)
		_fields.Capacity.text = str(n.capacity_j / 1000.0)
		_fields.Band.text = n.radio.band
		_fields.RadioRate.text = str(n.radio.rate_bps / 1000.0)
		_fields.RangeKm.text = str(n.radio.range_m / 1000.0)
		for key in LOADS:
			_fields["Watts" + key.capitalize()].text = str(n.loads[key].watts)
			_fields["Rank" + key.capitalize()].text = str(int(n.loads[key].priority))
	for key in LOADS:
		var b: Button = _buttons["Load" + key.capitalize()]
		var active: bool = n.loads[key].enabled
		_toggle(b, active)
		b.tooltip_text = ("Disable " if active else "Enable ") + LOADS[key]
	_toggle(_buttons.Antenna, n.radio.enabled)
	_toggle(_buttons.Relay, n.radio.repeater)
	_toggle(_buttons.Loom, state.hubs.loom.radio.enabled)
	_toggle(_buttons.Delay, state.light_delay)
	_toggle(_buttons.Point, n.radio.pointed)
	_buttons.Point.text = "● Tracking" if n.radio.pointed else "○ Unpointed"
	_buttons.RemoteScience.text = "Send science " + ("off" if n.loads.science.enabled else "on")
	_history = []
	for id in state.observations:
		if state.observations[id].tag == _tag:
			_history.append(id)
	if not _history.has(_selected_id):
		_selected_id = _history.back() if _history else ""
	_buttons.PrevRecord.disabled = _history.size() < 2
	_buttons.NextRecord.disabled = _history.size() < 2
	for id in state.commands:
		if state.commands[id].tag == _tag:
			_uplink_id = id


func _choose(step: int) -> void:
	_selected_id = _history[posmod(_history.find(_selected_id) + step, _history.size())]
	queue_redraw()


func _say(text: String, error := false) -> void:
	_notice = text
	_failed = error
	message.emit(text)
	queue_redraw()


func _issue(kind: String, args: Array, success: String) -> bool:
	var response: Dictionary = _world.telemetry(kind, args)
	if not response.ok:
		_say(response.reason, true)
		return false
	if kind == "observe":
		_selected_id = response.id
	_refresh(false)
	_say(success)
	return true


func _recharge() -> void:
	var receipt: Dictionary = _world.telemetry("recharge", [])
	if receipt.ok:
		_say("%s supplied %d J to %s." % [receipt.port.capitalize(), receipt.joules, _tag])
	else:
		_say(receipt.reason, true)
	_refresh(false)


func _toggle_load(key: String) -> void:
	var device: Dictionary = _network.state.nodes[_tag].loads[key]
	_issue("load", [key, device.watts, device.priority, not device.enabled], LOADS[key] + " switch updated")


func _switch(id: String) -> void:
	var state: Dictionary = _network.state
	match id:
		"Loom": _issue("loom", [not state.hubs.loom.radio.enabled], "Station relay updated")
		"Delay": _issue("delay", [not state.light_delay], "Signal propagation updated")
		_:
			var r: Dictionary = state.nodes[_tag].radio.duplicate()
			match id:
				"Point": r.pointed = not r.pointed
				"Relay": r.repeater = not r.repeater
				"Antenna": r.enabled = not r.enabled
			_issue("radio", [r.enabled, r.repeater, r.pointed, r.range_m, r.rate_bps, r.band], "Radio updated")


func _number(id: String) -> float:
	var value: String = _fields[id].text.strip_edges()
	return value.to_float() if value.is_valid_float() else NAN


func _power() -> void:
	var watts := _number("SolarW")
	var capacity := 1000.0 * _number("Capacity")
	if not is_finite(watts + capacity) or watts < 0 or capacity < 0:
		_say("Enter nonnegative solar power and capacity.", true)
		return
	var n: Dictionary = _network.state.nodes[_tag]
	var loads := {}
	for key in LOADS:
		var suffix: String = key.capitalize()
		var w := _number("Watts" + suffix)
		var rank: String = _fields["Rank" + suffix].text.strip_edges()
		if not is_finite(w) or w < 0 or not rank.is_valid_int() or rank.to_int() != rank.to_float():
			_say("Enter nonnegative watts and whole priority numbers.", true)
			return
		loads[key] = {"watts": w, "priority": rank.to_int(), "enabled": n.loads[key].enabled}
	_issue("power", [watts, capacity, loads], "Power settings applied")


func _radio() -> void:
	var r: Dictionary = _network.state.nodes[_tag].radio
	var rate := _number("RadioRate") * 1000.0
	var reach := _number("RangeKm") * 1000.0
	var band: String = _fields.Band.text.strip_edges()
	_issue("radio", [r.enabled, r.repeater, r.pointed, reach, rate, band], "Radio settings applied")


func _observe() -> void:
	var bytes: String = _fields.Bytes.text.strip_edges()
	if not bytes.is_valid_int() or bytes.to_int() <= 0 or bytes.to_int() != bytes.to_float():
		_say("Observation size must be a positive whole number of bytes.", true)
		return
	_issue("observe", [_fields.Instrument.text.strip_edges(), bytes.to_int()], "Observation recorded")


func _remote() -> void:
	var stamp: float = _network.state.clock_s + _number("Validity")
	var enabled: bool = _network.state.nodes[_tag].loads.science.enabled
	_issue("remote", [not enabled, stamp], "Science command requested")


func _label(x: int, y: int, w: int, text: String, size_px := 16, color := UI.TEXT,
		align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	var font := ThemeDB.fallback_font
	if font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > w:
		var low := 0
		var high := text.length()
		while low + 1 < high:
			var mid := (low + high) >> 1
			if font.get_string_size(text.left(mid) + "…", HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x > w:
				high = mid
			else:
				low = mid
		text = text.left(low) + "…"
	draw_string(font, Vector2(x, y), text, align, w, size_px, color)


func _right(x: int, y: int, w: int, text: String, px := 16, color := UI.TEXT) -> void:
	_label(x, y, w, text, px, color, HORIZONTAL_ALIGNMENT_RIGHT)


func _bar(x: int, y: int, w: int, ratio: float, color := UI.SEA) -> void:
	draw_style_box(UI.box(UI.EDGE, 4), Rect2(x, y, w, 8))
	if ratio > 0.0:
		draw_style_box(UI.box(color, 4), Rect2(x, y, w * clampf(ratio, 0.0, 1.0), 8))


func _line(x: int, y: int, w: int) -> void:
	draw_line(Vector2(x, y), Vector2(x + w, y), UI.EDGE)


static func _duration(seconds: float) -> String:
	if seconds < 60.0:
		return "%.1f s" % seconds
	if seconds < 3600.0:
		return "%dm %02ds" % [floori(seconds / 60.0), floori(fmod(seconds, 60))]
	if seconds < 86400.0:
		return "%dh %02dm" % [floori(seconds / 3600.0), floori(fmod(seconds, 3600) / 60.0)]
	return "%.1f d" % (seconds / 86400.0)


func _draw() -> void:
	draw_rect(Rect2(0, 72, 1280, 728), UI.DARK)
	_label(25, 124, 164, "Systems", 29)
	for panel in [Rect2(24, 162, 380, 547), Rect2(420, 162, 440, 547), Rect2(876, 162, 380, 547)]:
		draw_style_box(UI.box(UI.PANEL, 12, UI.EDGE), panel)
	_line(24, 148, 1232)
	_line(24, 728, 1232)
	if _reading.is_empty():
		_label(44, 219, 340, "No vessel selected", 22)
		_label(44, 267, 340, "Choose a vessel on the Program page", 16, UI.SUB)
		_label(44, 297, 340, "to inspect its power and radio links.", 16, UI.SUB)
		_label(440, 219, 400, "Power follows the solar cycle.", 20, UI.SUN)
		_label(440, 267, 400, "Set the priority of onboard equipment.", 16, UI.SUB)
		_label(896, 219, 340, "Science travels by radio.", 20, UI.SEA)
		_label(896, 267, 340, "Observations wait for a clear path.", 16, UI.SUB)
		return
	var position_now: Dictionary = _reading.position
	_label(185, 122, 316, "%s    /    %s" % [_tag, position_now.body.capitalize()], 19, UI.SUB)
	var forecast := "Continuous sunlight" if not _reading.shadow else "In shadow"
	if is_finite(_reading.next_s):
		forecast = _reading.event + " in " + _duration(_reading.next_s)
	_right(502, 122, 248, forecast, 17, UI.SUN)
	_power_readings()
	_orbit()
	_observations()
	var hint := "Set load priorities, capture a reading and follow the signal to the sea decks."
	_label(24, 771, 932, _notice if _notice else hint, 16, (UI.RED if _failed else UI.SEA) if _notice else UI.SUB)
	_right(966, 771, 289, "T + %.1f s" % _network.state.clock_s, 17, UI.SUB)


func _power_readings() -> void:
	var p := _reading
	_label(44, 199, 144, "Power", 22)
	_right(173, 198, 211, "%.1f / %.1f kJ" % [p.charge_j / 1000, p.capacity_j / 1000], 18, UI.SEA)
	_bar(44, 215, 340, p.charge_j / p.capacity_j if p.capacity_j > 0 else 0.0)
	_label(44, 255, 115, "+%.1f W in" % p.generation_w, 16, UI.SUN)
	_label(158, 255, 135, "%.1f W load" % p.demand_w, 16, UI.SUB)
	_right(280, 255, 104, "%+.1f W" % p.net_w, 17, UI.RED if p.net_w < 0 else UI.SEA)
	_label(44, 292, 169, "Solar array  /  W", 14, UI.SUB)
	_label(220, 292, 164, "Capacity  /  kJ", 14, UI.SUB)
	_label(44, 381, 117, "SWITCH", 13, UI.SUB)
	_label(171, 381, 72, "WATTS", 13, UI.SUB)
	_label(249, 381, 58, "RANK", 13, UI.SUB)
	_right(304, 381, 80, "GIVEN", 13, UI.SUB)
	var row := 0
	for key in LOADS:
		var y := 424 + row * 50
		var load_data: Dictionary = _network.state.nodes[_tag].loads[key]
		var given: float = p.granted[key]
		var color := UI.SUB if not load_data.enabled else UI.RED if given < load_data.watts else UI.SEA
		_right(307, y, 77, "%.1f W" % given if load_data.enabled else "Off", 16, color)
		row += 1
	var hint := "Lower ranks draw first. Ties share power."
	if p.empty_in_s < p.next_s:
		hint = "Battery empty in " + _duration(p.empty_in_s)
	elif p.full_in_s > 0.0 and p.full_in_s < p.next_s:
		hint = "Battery full in " + _duration(p.full_in_s)
	elif p.charge_j <= 0.0 and p.net_w < 0.0:
		hint = "Battery empty. Priority allocation active."
	_label(44, 621, 340, hint, 15, UI.SUB)


func _orbit() -> void:
	var link: Dictionary = _reading.link
	_label(440, 199, 205, "Signal path", 22)
	_right(651, 197, 189, "ECLIPSE" if _reading.shadow else "SUNLIT", 14, UI.SUB if _reading.shadow else UI.SUN)
	SkyPlot.draw(self, _network.state, _reading)
	var txt: String = link.reason
	if link.ok:
		txt = " → ".join(link.path)
	_label(440, 436, 264, txt, 16, UI.SEA if link.ok else UI.RED)
	var delay: String = "%.3f s" % link.light_s if link.ok else "Offline"
	_right(713, 436, 127, delay, 16, UI.SUB)
	_label(440, 540, 73, "Band", 14, UI.SUB)
	_label(518, 540, 120, "Rate  /  kbps", 14, UI.SUB)
	_label(647, 540, 193, "Range  /  km", 14, UI.SUB)
	var info := "Filled switches are on."
	if link.ok:
		info = "%.1f kbps   ·   %.1f km to Cairn" % [link.rate_bps / 1000.0, link.distance_m / 1000.0]
	_label(440, 684, 400, info, 15, UI.SUB)


func _row(y: int, title: String, value: String, color := UI.TEXT) -> void:
	_label(896, y, 113, title, 15, UI.SUB)
	_right(1010, y, 226, value, 15, color)


func _observations() -> void:
	_label(896, 199, 230, "Observations", 22)
	_right(1128, 198, 108, "%d queued" % _reading.queue_size, 15, UI.SEA)
	_label(896, 237, 191, "Instrument", 14, UI.SUB)
	_label(1096, 237, 140, "Data  /  bytes", 14, UI.SUB)
	_line(896, 357, 340)
	_label(896, 393, 245, "Observation log" if not _selected_id else _selected_id, 17)
	if _selected_id:
		var m: Dictionary = _network.state.observations[_selected_id]
		_label(896, 436, 212, m.kind, 18)
		_right(1110, 436, 126, m.status.capitalize(), 15, UI.SEA if m.status == "received" else UI.SUN)
		_row(470, "Source", "%s  /  %.1f s" % [m.body.capitalize(), m.epoch_s])
		if m.details.has("site"):
			_row(501, "Site", str(m.details.site))
		else:
			_row(501, "Altitude", UI.distance(m.altitude_m))
		var span := "%.0f bytes" % (m.remaining_bits / 8.0)
		if m.status == "received":
			_row(532, "Received", "T + %.3f s" % m.received_s, UI.SEA)
		elif m.status == "in_flight":
			_row(532, "Arrival", "T + %.3f s" % m.arrival_s, UI.SUN)
		else:
			_row(532, "Remaining", span, UI.SUN)
		_bar(896, 552, 340, 1.0 - m.remaining_bits / (8.0 * m.size_bytes))
	else:
		_label(896, 444, 340, "No observations yet.", 18)
		_label(896, 484, 340, "A reading stays on board until there", 15, UI.SUB)
		_label(896, 511, 340, "is a clear, powered path to Cairn.", 15, UI.SUB)
	_line(896, 582, 340)
	_label(896, 623, 129, "Valid for  /  s", 14, UI.SUB)
	var status := "Remote command"
	if _uplink_id:
		status = "Uplink   /   " + _network.state.commands[_uplink_id].status.capitalize()
	_right(1031, 623, 205, status, 15, UI.SEA)
