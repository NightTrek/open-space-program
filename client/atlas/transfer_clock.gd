extends Control
## The transfer schedule uses flight epochs. The separate ruler uses delays.
const UI = preload("res://client/program/palette.gd")
const BURNS := ["Depart", "Correct", "Capture"]
const DAY := 86400.0
var _offer := {}
var _seconds := false
var _heading: Label
var _units: Button


func _ready() -> void:
	name = "TransferClock"
	position = Vector2(944, 279)
	size = Vector2(305, 88)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_heading = UI.text(self, Rect2(0, 0, 200, 28), "", 16, UI.SUN)
	_units = UI.button(self, "Units", Rect2(200, 0, 105, 28), "Show seconds", _switch, false, 14)
	_units.flat = true
	UI.paint(_units, UI.ROW, UI.SEA)
	_units.tooltip_text = "T+ is time since rollout. Days round to the nearest minute. Seconds show hundredths."
	visibility_changed.connect(_cancel_press)
	for id in BURNS:
		var key := UI.text(self, Rect2(1, 0, 90, 20), id + "   T+", 14, UI.SUB)
		var value := UI.text(self, Rect2(92, 0, 212, 20), "", 14, UI.TEXT, true)
		key.name = id + "Key"
		value.name = id
		key.size.y = 20
		value.size.y = 20
	hide()


static func readable(epoch_s: float) -> String:
	if epoch_s < DAY:
		return "%.2f s" % epoch_s
	# Round once before splitting to carry 23:59:30 into the following day.
	var minutes := roundi(epoch_s / 60.0)
	return "≈ %dd %02dh %02dm" % [floori(minutes / 1440.0), floori(minutes / 60.0) % 24, minutes % 60]


func present(offer: Dictionary) -> void:
	if is_same(_offer, offer) or (not offer and not _offer):
		return
	_cancel_press()
	_offer = offer
	_seconds = false
	visible = not offer.is_empty()
	_units.visible = visible and offer.nodes.back().epoch_s >= DAY
	_heading.size.x = 200 if _units.visible else size.x
	_heading.text = ""
	if visible:
		var kind := "Engine rehearsal" if offer.finite else "Impulse estimate"
		_heading.text = kind + " / " + offer.destination.capitalize()
	_rows()


# A held press belongs to this visible offer. Hiding a button can
# synthesize a release before the physical mouse button comes up.
func _cancel_press() -> void:
	if not _units.disabled and _units.is_pressed():
		_units.disabled = true
		_units.disabled = false


func _switch() -> void:
	_seconds = not _seconds
	_rows()


func _rows() -> void:
	_units.text = "Show days" if _seconds else "Show seconds"
	# AccessKit reads the visible labels, including rounded days. Offer
	# the exact schedule on the same button that switches the display.
	var speech := _units.tooltip_text
	for i in BURNS.size():
		var id: String = BURNS[i]
		var key: Label = get_node(id + "Key")
		var value: Label = get_node(id)
		key.visible = visible and (i != 1 or _offer.nodes.size() > 2)
		value.visible = key.visible
		if not key.visible:
			value.text = ""
			value.accessibility_name = ""
			continue
		var y := 28 + i * 20
		if i == 0 and _offer.nodes.size() == 2:
			y += 10
		key.position.y = y
		value.position.y = y
		var epoch: float = _offer.nodes[-1 if i == 2 else i].epoch_s
		value.text = "%.2f s" % epoch if _seconds else readable(epoch)
		var reading := "%s, T plus %.2f seconds" % [id, epoch]
		value.accessibility_name = reading + " since rollout"
		speech += " " + reading + "."
	_units.accessibility_description = speech + " Enter changes units. Space controls the flight clock." if _units.visible else ""
