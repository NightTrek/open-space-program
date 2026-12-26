extends "res://client/aeronautics/view.gd"
## The shared clock, selected launch and control handover live on the range.
var _deck


func connect_range(host: Control) -> void:
	_deck = host
	command_requested.connect(_request)


func sync_flight(issue := "") -> void:
	var line = _deck.session.line
	var craft = line.active()
	present(craft, line.aircraft(), _deck.busy() or _deck.rate > 0.0, issue,
		line.current().local_pad(craft) if craft else {})


func _request(action: String, args: Dictionary) -> void:
	var line = _deck.session.line
	if line.active() != _craft or line.aircraft() != _pilot:
		sync_flight("A different aircraft is selected. Review its settings before engaging.")
		return
	var ok: bool = line.fly_aircraft(action, args)
	sync_flight("" if ok else line.reason)
