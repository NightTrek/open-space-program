extends "res://tests/rigid/passive_drag.gd"
## Inspect one tick at several rates, always sampling at the same solved ages.


func _trace(label: String, c: Craft, ticks: int) -> bool:
	var initial := reading(c)
	var result := {"case": label, "hz": c.state.hz, "wind_mps": c.state.environment.wind_mps,
		"density_kg_m3": c.state.density_kg_m3, "start": initial, "samples": []}
	if label == "single":
		# Uniform-density limit for projected side area 1 m², C_d = 0.82.
		var b: float = 0.5 * c.state.density_kg_m3 * 0.82 / c.state.mass_kg
		result.uniform_mps = 1000.0 / (1.0 + 1000.0 * b / 120.0)
	c.record_loads(true)
	var prior := initial
	for i in range(1, ticks + 1):
		if not c.advance_to_tick(i * int(c.state.hz / 120.0)):
			printerr(c.reason)
			return false
		var current := reading(c)
		var load: Dictionary = c.load_observation().sample
		current.last_step_s = load.dt_s
		current.work_j = current.energy_j - prior.energy_j
		current.age_s = c.state.elapsed_s
		current.contact_count = c.state.contact_count
		result.samples.append(current)
		prior = current
	print("PASSIVE ", JSON.stringify(result, "", true, true))
	return true


func _initialize() -> void:
	for hz in [120, 240, 480, 960, 1920, 3840, 7680, 15360, 30720]:
		if not _trace("single", cubes(false, hz, STILL), 1) \
				or not _trace("pair", cubes(true, hz, STILL), 4) \
				or not _trace("wind", cubes(true, hz, WIND), 4):
			quit(1)
			return
	quit()
