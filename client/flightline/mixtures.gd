extends Control
## A paused instrument view. Selecting another vehicle changes the source;
## inspecting a reading never commands a valve or advances the flight.
const UI := preload("res://client/program/palette.gd")
const Catalog := preload("res://core/parts/catalog.gd")
const BudgetCard := preload("res://client/drafting/budget_card.gd")
const Controls = preload("res://client/flightline/report_controls.gd")
signal view_changed
const FeedCard := preload("res://client/drafting/feed_card.gd")
var _data := {}
var _total := 0.0


func choices(craft) -> Array:
	_data = craft.propellants()
	_total = craft.state.fuel_kg
	var result := [{"label": "On board     /     %.2f kg" % _total, "id": 0}]
	for id in _data.engines:
		var info: Dictionary = _data.engines[id]
		var status := "In use" if info.thrust_n > 0 else ("Idle" if info.lit else "Ready")
		if not info.enabled:
			status = "Isolated"
		elif info.missing:
			status = "Needs " + FeedCard.names(info.missing)
		result.append({"label": "#%d    %s    ·    %s" % [id, info.name, status], "id": id})
	return result


func _clear() -> void:
	for child in get_children():
		remove_child(child)
		child.queue_free()


# These are the last controls on the Propellants tab. Automatic navigation
# from here also finds the flight deck beneath the paused report.
func _edges(button: Button, above: NodePath, below: NodePath) -> void:
	button.focus_neighbor_left = ^"../../Focus0"
	button.focus_neighbor_right = ^"../../Close"
	button.focus_neighbor_top = above
	button.focus_neighbor_bottom = below
	button.focus_next = below


func _budget() -> void:
	_clear()
	var card := BudgetCard.new()
	card.name = "Budget"
	add_child(card)
	card.present(_data.vacuum)
	var stores := UI.button(self, "Stores", Rect2(147, 1, 140, 34), "‹  All stores", _stores, false, 14)
	Controls.navigation(stores)
	Controls.quiet(stores)
	var details := card.add_details()
	_edges(stores, ^"../../Propellants", ^"../StageFuels" if details else ^"../../Close")
	if details:
		_edges(details, ^"../Stores", ^"../../Close")
	view_changed.emit()
	stores.grab_focus()


func _stores() -> void:
	present(0)
	view_changed.emit()
	$Vacuum.grab_focus()


func present(id: int) -> void:
	_clear()
	if id == 0:
		_inventory()
	else:
		var card := FeedCard.new()
		card.name = "FeedCard"
		add_child(card)
		card.present(id, _data.engines[id])


func _inventory() -> void:
	UI.text(self, Rect2(0, 0, 300, 35), "Propellant on board", 20)
	UI.text(self, Rect2(307, 0, 197, 35), "%.2f kg" % _total, 19, UI.SEA, true)
	var label := "Usable by running motors"
	var sub := "%.2f kg" % _data.usable_kg
	if not _data.engines:
		label = "No installed motors"
	elif _data.missing:
		label = "Missing feed"
		sub = FeedCard.names(_data.missing)
	elif _data.usable_kg <= 0.0:
		label = "Usable in vacuum"
		sub = "%.2f kg" % _data.vacuum.usable_kg
	var title := "Vacuum Δv    ·    %.0f m/s    ›    Stages and trapped mass" % _data.vacuum.dv_mps
	var button := UI.button(self, "Vacuum", Rect2(0, 362, 504, 39), title, _budget, false, 15)
	_edges(button, ^"../../Propellants", ^"../../Close")
	Controls.navigation(button)
	Controls.quiet(button)
	button.add_theme_color_override("font_color", Controls.ACTIVE)
	UI.text(self, Rect2(0, 36, 237, 30), label, 15, UI.SUB)
	UI.text(self, Rect2(240, 36, 264, 30), sub, 15, UI.SUN if _data.missing else UI.TEXT, true).name = "Usable"
	if not _data.contents_kg:
		UI.text(self, Rect2(0, 114, 504, 37), "No propellant tanks on this body.", 16, UI.SUB)
		return
	UI.text(self, Rect2(0, 80, 175, 27), "Resource", 14, UI.SUB)
	UI.text(self, Rect2(170, 80, 166, 27), "Remaining / loaded", 14, UI.SUB, true)
	UI.text(self, Rect2(355, 80, 130, 27), "Current flow", 14, UI.SUB, true)
	var scroll := ScrollContainer.new()
	scroll.position = Vector2(0, 110)
	scroll.size = Vector2(504, 241)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var list := Control.new()
	list.custom_minimum_size = Vector2(485, _data.contents_kg.size() * 60)
	scroll.add_child(list)
	var y := 0
	for species in _data.contents_kg:
		var amount: float = _data.contents_kg[species]
		var loaded: float = _data.loaded_kg[species]
		var rate: float = _data.flow_kg_s.get(species, 0.0)
		var color := Catalog.species_color(species)
		var flow := ("%.4f" if rate > 0 and rate < 0.1 else "%.2f") % rate
		UI.text(list, Rect2(0, y, 142, 31), Catalog.species_name(species), 15, color)
		UI.text(list, Rect2(140, y, 196, 31), "%.2f / %.2f kg" % [amount, loaded], 15, UI.TEXT, true)
		UI.text(list, Rect2(343, y, 142, 31), flow + " kg/s", 15, UI.TEXT, true)
		FeedCard.bar(list, Rect2(0, y + 36, 485, 6), amount, loaded, color)
		y += 60
