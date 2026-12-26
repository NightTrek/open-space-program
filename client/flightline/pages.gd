extends RefCounted
## One full-width instrument at a time below the persistent sandbox nav.
## A switch between instruments retains the original camera and controls.
## The host owns the page nodes. This coordinator only records visibility.
var current
var _previous: Array[Control] = []


func open(host: Control, id: String, kind: Script):
	host.pause()
	var next = host.get_node_or_null(id)
	if not next:
		next = kind.new()
		next.hide()
		host._mount(next, id, Rect2(0, 76, 1280, 724))
		next.connect_range(host)
		next.back.connect(_back.bind(host))
		next.advance.connect(host.advance)
		next.play_requested.connect(_play.bind(host))
	if current:
		current.hide()
	else:
		for item in host.get_children():
			if item is Control and item.visible:
				_previous.append(item)
				item.hide()
	current = next
	current.show()
	current.sync_flight()
	return current


func put_away() -> void:
	if not current:
		return
	current.hide()
	current = null
	for control in _previous:
		control.show()
	_previous.clear()


func _play(enabled: bool, host: Control) -> void:
	host.set_speed(1.0 if enabled else 0.0)


func _back(host: Control) -> void:
	host.pause()
	put_away()
	host.refresh()
