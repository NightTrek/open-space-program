extends "res://client/attitude/view.gd"
## Only the range owns the pilot, companion identities and shared clock.
const Guidance = preload("res://client/controls/guidance.gd")
var _deck


func connect_range(host: Control) -> void:
	_deck = host
	command_requested.connect(_request)


func sync_flight(issue := "") -> void:
	var line = _deck.session.line
	present(line.active(), line.attitude(), line.attitude_targets(), _deck.busy() or _deck.rate > 0.0, issue, Guidance.read(line))


func _request(action: String, args: Dictionary) -> void:
	var line = _deck.session.line
	if line.active() != _craft or line.attitude() != _pilot:
		sync_flight("The active body changed. Review the current heading first.")
		return
	var ok: bool = line.steer(action, args)
	sync_flight("" if ok else line.reason)
