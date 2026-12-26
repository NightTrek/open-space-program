extends Control
## Docking uses the same range clock and navigation as the flight desk.
## Reopening or hiding the presentation leaves both flights in the range.
const View = preload("res://client/berthing/view.gd")
const Approach = preload("res://client/flightline/approach.gd")
const Pairing = preload("res://client/flightline/pairing.gd")
signal advance(seconds: float)
signal play_requested(enabled: bool)
signal back()
var _deck
var _setup: Pairing
var _plan: Approach
var _view: View


func connect_range(host: Control) -> void:
	_deck = host
	visibility_changed.connect(_visibility)


func open(page: String) -> void:
	if page == "resume":
		_fly()
		return
	if not _setup:
		_setup = Pairing.new()
		_setup.name = "Pairing"
		_setup.cancel.connect(back.emit)
		_setup.confirm.connect(_confirm)
		_setup.plan.connect(_prepare)
		add_child(_setup)
	_setup.present(_deck.session, page == "practice")


func _prepare(a: Dictionary, b: Dictionary, setup: Dictionary) -> void:
	if not _plan:
		_plan = Approach.new()
		_plan.name = "Approach"
		_plan.hide()
		add_child(_plan)
		_plan.connect_range(_deck)
		_plan.advance.connect(advance.emit)
		_plan.back.connect(_pairing)
		_plan.handoff.connect(_handoff)
	if _plan.present(a, b, setup):
		_setup.hide()
	else:
		_setup.explain(_plan.plan.reason)


func _pairing() -> void:
	_plan.hide()
	_setup.resume()


func _handoff(a: Dictionary, b: Dictionary, setup: Dictionary) -> void:
	_confirm(false, a, b, setup)


func _confirm(practice: bool, a: Dictionary, b: Dictionary, setup: Dictionary) -> void:
	var line = _deck.session.line
	var ok: bool
	if practice:
		ok = line.rehearse(a.design, b.design, a.port, b.port, setup)
	else:
		ok = line.pair_flights(a.id, b.id, a.port, b.port, setup)
	if ok:
		_deck._last_event = -1
		_setup.hide()
		if _plan:
			_plan.hide()
		_fly()
	elif _plan and _plan.visible:
		_plan.sync_flight(line.reason)
	else:
		_setup.explain(line.reason)


func _fly() -> void:
	if not _view:
		_view = View.new()
		_view.name = "Flight"
		_view.command_requested.connect(_request)
		_view.advance.connect(advance.emit)
		_view.play_requested.connect(_play)
		_view.back.connect(back.emit)
		add_child(_view)
	_view.show()
	sync_flight()


func sync_flight(issue := "") -> void:
	if _plan and _plan.visible:
		_plan.sync_flight(issue)
	elif _view and _view.visible:
		_view.present(_deck.session.line.berthing(), _deck.busy() or _deck.rate > 0.0, issue)


func _request(action: String, args: Dictionary) -> void:
	var line = _deck.session.line
	if line.berthing() != _view.pair:
		return
	var ok: bool = line.berth(action, args)
	sync_flight("" if ok else line.reason)


func _play(enabled: bool) -> void:
	if _deck.session.line.berthing() == _view.pair:
		play_requested.emit(enabled)


func _visibility() -> void:
	# The host can replace the workshop while this instrument is hidden.
	# Reopen only the requested child against the newly selected launch.
	if not visible:
		if _plan:
			_plan.hide()
		if _setup:
			_setup.hide()
		if _view:
			_view.hide()


func keyboard(event: InputEventKey) -> void:
	if _plan and _plan.visible:
		_plan.keyboard(event)
		return
	# The flight optics process their own pilot keys, including Escape.
	if not _setup or not _setup.visible or not event.pressed or event.keycode != KEY_ESCAPE:
		return
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit:
		focus.release_focus()
	else:
		back.emit()
	get_viewport().set_input_as_handled()
