extends "res://core/crew/roster.gd"
## Crew ledger adapter. Include a tethered person exactly once in the
## inertia of the host system, while the roster records their own location.
const Context = preload("res://core/crew/context.gd")


func supported_kg(tag: String) -> float:
	var kg := manifest_kg(tag)
	for person in state.people:
		var actor: Dictionary = state.people[person]
		if actor.bay == tag and actor.outside.get("kind") == "tether":
			kg += person_mass_kg(person)
	return kg


func pilot_kg(tag: String) -> float:
	var person := pilot(tag)
	return person_mass_kg(person) if person else 0.0


func match_sortie(local, tag: String) -> void:
	local.passengers_kg = supported_kg(tag)
	local.operator_kg = pilot_kg(tag)
	if local.trip:
		local.trip.operator_kg = local.operator_kg


func reconcile(world) -> void:
	for i in world.ships.size():
		var local = world.sorties[i]
		var prior: float = local.passengers_kg
		match_sortie(local, world.pod_tag(i))
		if local.passengers_kg != prior:
			world._cargo_changed(i)
	for i in world.aircraft.size():
		var plane = world.aircraft[i]
		var expected: float = plane.DEFAULTS.dry_kg + supported_kg(world.air.tag(i))
		var delta: float = expected - plane.state.design.dry_kg
		if delta != 0.0:
			plane.state.design.dry_kg = expected
			plane.state.mass_kg += delta
			plane._readouts()
	world._update_station_mass()
