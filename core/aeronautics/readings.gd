extends RefCounted
## Render-independent projection. Predictions and actuator probes use
## detached controls and zero exposure time in the real force model.
const Craft = preload("res://core/rigid/craft.gd")
const Course = preload("res://core/aeronautics/course.gd")
const AirData = preload("res://core/aeronautics/air_data.gd")
const Surfaces = preload("res://core/aeronautics/surfaces.gd")
const Trim = preload("res://core/aeronautics/trim.gd")


static func _guidance(s: Dictionary, data: Dictionary, run: Dictionary) -> Dictionary:
	if not run:
		return {}
	var g := Course.guide(s, data, run)
	return {"bank_deg": rad_to_deg(g.bank), "course_deg": rad_to_deg(g.course), "speed_mps": g.speed,
		"climb_mps": g.climb, "gear": g.gear, "flap": g.flap,
		"turn_radius_m": g.radius if is_finite(g.radius) else null,
		"base_gate_m": g.base_gate if is_finite(g.base_gate) else null}


static func _warnings(d: Dictionary) -> Array:
	var notes := []
	if d.density_kg_m3 == 0.0:
		notes.append("No air for aerodynamic control.")
	if not d.lit:
		notes.append("No engine lit. Stage explicitly for powered flight.")
	elif d.starved:
		notes.append("One or more engines lack propellant.")
	if d.wing.area_m2 == 0.0:
		notes.append("No horizontal lifting area detected.")
	elif not d.on_ground and d.airspeed_mps < d.wing_speed_mps:
		notes.append("Airspeed is below the estimated wing support speed.")
	if d.wing.wheels.is_empty():
		notes.append("No landing gear installed.")
	for axis in ["pitch", "roll", "yaw"]:
		if not d.wing.controls[axis]:
			notes.append("No enabled %s surface." % axis)
	if d.mode == "circuit" and d.guidance.turn_radius_m == null:
		notes.append("The chosen bank cannot produce a steady level turn.")
	if d.lit and d.trim and not d.trim.converged:
		notes.append("No steady level trim found for that cruise setting.")
	if d.lit and d.approach_trim and not d.approach_trim.converged:
		notes.append("No steady descending trim found for that approach.")
	if d.on_ground and not d.over:
		notes.append("Surface contact outside the selected strip.")
	return notes


static func _preview(run: Dictionary, draft: Dictionary, environment: Dictionary, pad: Dictionary) -> Dictionary:
	if not run:
		return Course.settings(draft, environment, pad)
	if not draft:
		return run.options
	# Editing one field leaves the live approach and its strip intact.
	var settings: Dictionary = run.options.duplicate()
	settings.merge(draft, true)
	if draft.get("runway") is Dictionary:
		settings.runway = run.options.runway.duplicate()
		settings.runway.merge(draft.runway, true)
	return Course.settings(settings)


static func view(craft: Craft, run: Dictionary, status: String, reason: String,
		draft: Dictionary, pad := {}) -> Dictionary:
	if not craft or craft.state.is_empty():
		return {}
	var s := craft.state
	# In manual flight the preview is the reference strip. An active
	# controller retains its own saved target while a pilot edits a draft.
	var trial := _preview(run, draft, s.environment, pad)
	if not trial:
		return {}
	var current: Dictionary = run.options if run else trial
	var wing := AirData.profile(craft)
	var out := AirData.sample(craft, current.runway, wing)
	out.runway_deg = Course.Runway.bearing_deg(current.runway)
	var surfaces := Surfaces.new(craft, out.air, s.controls.flap, s.controls.gear)
	var slope := deg_to_rad(trial.slope_deg)
	var cruise := Trim.solve(craft, trial.airspeed_mps, {"altitude_m": trial.altitude_m,
		"gear": 0.0, "flap": 0.0}, wing)
	var approach := Trim.solve(craft, trial.approach_mps, {"altitude_m": 0.0,
		"gear": 1.0, "flap": 0.18, "climb_mps": -trial.approach_mps * sin(slope)}, wing)
	out.merge({"status": status, "reason": reason, "active": not run.is_empty(), "mode": run.get("mode", ""),
		"options": current, "trial": trial, "wing": wing, "authority": surfaces.authority(),
		"lit": craft._layout.has_lit_motor(), "guidance": _guidance(s, out, run),
		"trim": cruise, "approach_trim": approach, "rotation_mps": 1.5 * out.wing_speed_mps,
		"used_kg": s.burned_kg - run.get("fuel_start", 0.0)})
	for key in ["name", "altitude_m", "elapsed_s", "mass_kg", "fuel_kg", "stage", "controls",
		"impact_mps", "contact_count", "ground_n", "thrust_n", "density_kg_m3", "dynamic_pressure_pa",
		"starved", "flow_kg_s", "stall_ratio", "burned_kg", "secured"]:
		out[key] = s[key]
	for angle in ["alpha", "beta", "pitch", "bank", "gamma", "track", "nose"]:
		out[angle + "_deg"] = rad_to_deg(out[angle])
	out.warnings = _warnings(out)
	out.erase("air")
	return out.duplicate(true)
