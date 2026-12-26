extends SceneTree
## Load this adapter in a disposable copy of core. Inputs contain no reference answers.
const Craft := preload("res://core/rigid/craft.gd")
const Plan := preload("res://core/drafting/plan.gd")
const Motors := Craft.Propulsion
const SPACE := {"position_m": [0.0, 1800000.0, 0.0],
	"environment": {"mu": 0.0, "density_kg_m3": 0.0, "pressure_pa": 0.0}}
const PAIR := ["pod", "ethanol_160", "ethanol_160", "propane_160", "oxygen_160", "oxygen_160"]
const PACK := ["pod", "drum", "drum", "kite"]


func _stack(ids: Array) -> Plan:
	var plan := Plan.new()
	for id in ids:
		if not plan.place(id, plan.selected):
			return null
	return plan


func _template(ids: Array) -> Array:
	var plan := _stack(ids)
	return Craft.Assembly.resolve(plan.resolved(), Craft.Catalog) if plan else []


# The initial residuals and full spool are prescribed test inputs. Bind
# fresh catalogue hardware so the real feed graph and tanks are exercised.
func _interval(parts: Array, trial: Dictionary) -> Dictionary:
	for i in trial.tanks.size():
		parts[i + 1].fuel_kg = trial.tanks[i]
		parts[i + 1].enabled = i != trial.disabled
	for i in range(trial.tanks.size() + 1, parts.size()):
		parts[i].lit = true
		parts[i].spool = 1.0
	var rows := Craft.Assembly.bind(parts, Craft.Catalog)
	if not rows:
		return {}
	var air := {"pressure": 0.0, "rho": 0.0, "mach": 0.0}
	var groups := Motors.demand(rows, {"throttle": 1.0}, air, Craft.Catalog)
	var seconds := Motors.duration(groups, float(trial.numerator) / trial.denominator)
	var burn := Motors.fire(groups, Craft.Assembly.properties(rows), Vector3.ZERO, seconds)
	var tanks := []
	for i in trial.tanks.size():
		tanks.append(parts[i + 1].fuel_kg)
	return {"name": trial.name, "used_kg": burn.used, "seconds": seconds, "flow_kg_s": burn.flow,
		"depleted": burn.depleted, "starved": burn.starved, "tanks": tanks}


func _ledger(craft: Craft) -> Dictionary:
	var s := craft.state
	var parts := []
	for part in s.parts:
		parts.append([part.id, part.part_id, part.fuel_kg])
	return {"parts": parts, "fuel_kg": s.fuel_kg, "burned_kg": s.burned_kg, "mass_kg": s.mass_kg,
		"tick": s.tick, "partial_tick": s.partial_tick}


# Use ordinary stage, throttle, advancement, and snapshot APIs. No preset
# spool or prescribed consumption for these complete vehicle integrations.
func _flight(trial: Dictionary) -> Dictionary:
	var plan := _stack(["pod", "ethanol_160", "cinderleaf_160", trial.collar, "oxygen_160",
		"propane_160", "highwind_160"])
	var craft := Craft.new()
	var highwind := 0 if trial.get("both", false) else 1
	if not plan or not plan.edit(4, {"stage": 1}) or not plan.edit(7, {"stage": highwind}) \
			or not plan.edit(2, {"fill": trial.ethanol / 1200.0}) \
			or not plan.edit(5, {"fill": trial.oxygen / 1800.0}) \
			or not craft.configure(plan.resolved(), SPACE.merged({"hz": trial.hz})):
		return {}
	var out := {"start": [_ledger(craft)], "events": [], "cut": [], "finish": []}
	craft.stage()
	if not craft.command("throttle", 1.0) or not craft.advance(0.5, func(kind, time_s):
		if kind == "Fuel depleted":
			out.events.append(time_s)):
		return {}
	out.before = [_ledger(craft)]
	var released := craft.stage()
	if released.size() != 1:
		return {}
	for vessel in [craft, released[0]]:
		var cut := _ledger(vessel)
		out.cut.append(cut)
		var copy := Craft.new()
		if not copy.restore(bytes_to_var(var_to_bytes(vessel.snapshot()))) or _ledger(copy) != cut:
			return {}
		# The restored copy stops between ticks. At the common endpoint its
		# ledger must agree exactly with a single advance on the original.
		if not vessel.advance(0.5) or not copy.advance(0.03125) or not copy.advance(0.46875) \
				or _ledger(copy) != _ledger(vessel):
			return {}
		out.finish.append(_ledger(vessel))
	return out


func _initialize() -> void:
	var trials: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://inputs.json"))
	var templates := {"pair": _template(PAIR + ["cinderleaf_160", "highwind_160"]),
		"reverse": _template(PAIR + ["highwind_160", "cinderleaf_160"]), "pack": _template(PACK)}
	var output := []
	for trial in trials.intervals:
		var template: Array = templates["reverse" if trial.reverse else trial.kind]
		var row := _interval(template.duplicate(true), trial)
		if not row:
			quit(1)
			return
		output.append(row)
	var flights := []
	for trial in trials.flights:
		var data := _flight(trial)
		if not data:
			printerr("Flight observation failed ", trial)
			quit(1)
			return
		flights.append(data)
	var file := FileAccess.open("res://observations.json", FileAccess.WRITE)
	file.store_string(JSON.stringify({"intervals": output, "flights": flights}, "", true, true))
	file.close()
	quit(0)
