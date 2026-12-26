extends "res://client/relaunch/layout.gd"
## Formatting and button availability depend only on current readings.
const Launch = preload("res://core/autopilot/readings.gd")
const Catalog = preload("res://core/parts/catalog.gd")
const F = Launch.F
const EMPTY := "—"
var reading := {}


static func _degrees(value: Variant) -> String:
	return "%.3f°" % value if value != null else EMPTY


static func _signed(value: float) -> String:
	return "0.00" if is_zero_approx(snappedf(value, 0.01)) else "%+.2f" % value


static func _energy(value: float) -> String:
	return "%.3f kJ/kg" % (value/1000.0)


static func _period(seconds: float) -> String:
	# UI.clock uses signed integer seconds. Keep very long reference
	# periods readable without wrapping an otherwise valid target.
	if not is_finite(seconds):
		return EMPTY
	if seconds >= 9223372036854775808.0:
		return String.num_scientific(seconds) + " s"
	return UI.clock(seconds)


func _orbit(s: Dictionary) -> void:
	$Phase.text = s.phase.capitalize()
	$Altitude.text = Format.distance(s.altitude_m)
	$Vertical.text = _signed(reading.track.vertical_mps)
	$Horizontal.text = "%.2f" % reading.track.horizontal_mps
	$Low.text = Format.distance(s.periapsis_m)
	$High.text = Format.distance(s.apoapsis_m)
	$Tilt.text = _degrees(s.inclination_deg)
	$Spin.text = "%.3f°/s" % rad_to_deg(F.norm(s.angular_rps))
	$Energy.text = _energy(reading.energy_j_kg)
	$Thrust.text = "%.2f kN" % (s.thrust_n/1000.0)
	$Budget.text = "%.2f m/s" % reading.drive.available_mps if reading.drive.thrust_n > 0 else EMPTY
	$Fuel.text = "%.2f kg" % s.fuel_kg
	$Spent.text = "%.2f kg" % reading.spent_kg
	$Here.text = Format.coords(reading.track)
	$Track.text = "Surface track   " + Format.bearing(reading.track.heading_rad)
	$Power.text = "Demand %.1f%%     Thrust %.2f kN     Gravity %.3f m/s²" % [
		s.controls.throttle*100.0, s.thrust_n/1000.0, reading.gravity_mps2]


func _reference(active: bool) -> void:
	var plan: Dictionary = reading.plan
	# Follow the same unrounded direction as the cyan ray. With guidance
	# active that is the current tangent, not the locked launch request.
	var bearing = plan.get("heading_deg")
	var presets := [$North, $East, $South, $West]
	for i in presets.size():
		var button: Button = presets[i]
		var marker: ColorRect = button.get_node("Selected")
		var selected: bool = bearing == i*90.0
		if marker.visible != selected:
			marker.visible = selected
			button.accessibility_description = "Selected direction" if selected else ""
			button.add_theme_color_override("font_color", UI.LIME if selected else UI.TEXT)
	if not plan:
		for label in [$Plane, $Circular, $Period, $TargetEnergy, $Rotation, $Ideal, $Ray, $Sense]:
			label.text = EMPTY
		return
	$Ray.text = ("Plane tangent   " if active else "Selected bearing   ") + "%.2f°" % plan.heading_deg
	$Plane.text = _degrees(plan.inclination_deg)
	$Circular.text = "%.2f m/s" % plan.circular_mps
	$Period.text = _period(plan.period_s)
	$TargetEnergy.text = _energy(plan.energy_j_kg)
	$Rotation.text = _signed(plan.inherited_mps) + " m/s"
	$Ideal.text = "%.1f m/s" % plan.ideal_mps
	if absf(plan.normal[0]) <= Launch.Ground.ROUND:
		$Sense.text = "Polar"
	else:
		$Sense.text = "Prograde" if plan.normal[0] < 0.0 else "Retrograde"


func _availability(s: Dictionary, pilot, schedule, flying: bool) -> void:
	var active: bool = pilot != null and pilot.active()
	var armed: bool = schedule != null and schedule.active()
	$Play.text = "Pause" if flying else "Play   Space"
	$Burns.disabled = schedule == null
	$Height.editable = not active
	$Bearing.editable = not active
	for button in [$North, $East, $South, $West]:
		button.disabled = active
	$Guide.disabled = active or pilot == null
	$Manual.disabled = not active and not armed
	$Next.disabled = not active or pilot.state.phase != "transfer" or pilot.state.next_tick <= s.tick
	$Gear.text = "Retract   G" if s.controls.gear > 0.0 else "Deploy   G"
	$Stage.disabled = s.stage < 0
	$Anchor.disabled = not s.secured and s.phase not in ["pad", "runway"]
	$Anchor.text = "Release restraint" if s.secured else "Secure on ground"
	$Hint.text = "Drag or click to choose a compass direction. North is up."
	if active:
		$Hint.text = "The selected orbit stays fixed while the local horizon rotates."


# Drive readings only include active engines. A single pending event may
# both activate a motor and release a branch, even with the clock paused.
static func _stage_warning(s: Dictionary) -> String:
	if s.stage < 0:
		return ""
	var separates := false
	var activates := false
	var solid := false
	for part: Dictionary in s.parts:
		if part.stage != s.stage or not part.enabled:
			continue
		var spec := Catalog.get_part(part.part_id)
		if part.parent != 0 and not part.released and spec.specs.has("release_ns"):
			separates = true
		if not part.lit and not spec.engine.is_empty():
			activates = true
			if spec.propellant == "solid" and part.fuel_kg > 0.0:
				solid = true
	if solid:
		return "Stage drops a branch and lights a solid motor that cannot restart." if separates \
			else "Stage lights a solid motor that cannot restart."
	if separates:
		return "Stage activates an engine and drops a branch." if activates else "Stage drops a branch without starting an engine."
	return ""


func _command_hints(station: Dictionary, warning: String, guide: String, secured: bool) -> void:
	if station.id == "locked":
		for button in [$Guide, $Manual, $Gear, $Stage, $Cut, $Full, $Anchor]:
			_describe(button, "Release the docking joint before commanding this vehicle.")
		return
	var takeover := ""
	var manual := "No active controller." if $Manual.disabled else "Interrupt active guidance."
	var power := ""
	if station.id == "ascent":
		manual = "Cancel launch guidance and cut throttle. Lit solid motors keep burning."
		takeover = " If accepted, this cancels launch guidance and cuts throttle. Lit solid motors keep burning."
		power = " This ends launch guidance."
	elif station.id in ["aircraft", "burn", "berthing"]:
		takeover = " If accepted, this releases the active controller."
		power = takeover
	var stage := warning if warning else "Activate the next stage."
	var anchor := "Release the restraint." if secured else "Secure on the ground with propulsion off."
	_describe($Guide, guide)
	_describe($Manual, manual)
	_describe($Gear, "Toggle the landing gear command." + takeover)
	_describe($Stage, "No remaining stage actions." if $Stage.disabled else stage + takeover)
	_describe($Anchor, anchor + takeover)
	_describe($Full, "Set throttle to full." + power)
	_describe($Cut, "Cut throttle. Lit solid motors keep burning." + power)


func present(ship, pilot, schedule, rate: float, jumping: bool, issue: String, station: Dictionary) -> void:
	var s: Dictionary = ship.state
	var active: bool = pilot != null and pilot.active()
	var armed: bool = schedule != null and schedule.active()
	$Vehicle.text = "%s   /   %s" % [reading.primary.capitalize() if reading.primary else "Local", s.name]
	$Clock.text = "T+ " + UI.clock(s.elapsed_s) + ".%02d" % floori(fmod(s.elapsed_s, 1.0)*100.0)
	$Rate.text = "Advancing" if jumping else ("Paused" if rate == 0 else "%.1f×" % rate)
	_orbit(s)
	_reference(active)
	var flying := rate > 0.0 or jumping
	_availability(s, pilot, schedule, flying)
	dial.present(reading, ship, not active)
	$Status.text = pilot.status if pilot else "Manual control"
	# A completed launch is a historical receipt once the maneuver
	# pilot or the player has taken the vehicle out of orbit.
	if pilot and pilot.status == pilot.COMPLETE and s.phase != "orbit":
		$Status.text = pilot.MANUAL
	$Cue.text = "Time is running. Pause to review." if flying else "Guide arms the pilot. Play starts flight."
	var note := "Bearing measures clockwise from local north. The plane uses the inertial launch tangent."
	var guide := "Request guidance on the next flight step." if flying else "Arm the selected launch guidance."
	var warning := _stage_warning(s)
	var engine_issue := Launch.Airless.issue(reading.drive) if reading.airless else ""
	if engine_issue and warning and not reading.drive.solid:
		# Don't direct the player to stage when the pending event is irreversible.
		engine_issue = "Airless insertion needs a fueled engine that can cut and restart."
	var primary: Button
	if not pilot:
		$Cue.text = "Select the primary flight for guidance."
		guide = $Cue.text
	elif active:
		primary = $Play
		guide = "Launch guidance is already active."
		$Cue.text = "Powered guidance" if s.thrust_n > 0.0 else "Automatic guidance"
		if pilot.state.phase == "transfer":
			var wait: float = (pilot.state.next_tick-s.tick-s.partial_tick)/float(s.hz)
			$Cue.text = "Insertion sequence in %.2f s" % maxf(wait, 0.0)
		note = "Manual inputs interrupt launch guidance."
		if s.secured:
			note = "Resuming releases the restraint and starts thrust."
		if not flying:
			note = "Paused. Use Play. Space works outside the header and fields. " + note
	elif armed:
		$Status.text = schedule.status
		$Cue.text = "Scheduled maneuvers active"
		note = "Guide to orbit will interrupt the active maneuver sequence."
		guide = note
	elif station.id == "locked":
		$Guide.disabled = true
		$Status.text = station.label
		$Cue.text = "The vehicles share a joint."
		note = "Release the joint in Flights before requesting independent steering."
	elif station.assisted:
		$Manual.disabled = false
		$Status.text = station.label
		$Cue.text = "Another controller is active."
		if station.id == "attitude":
			$Cue.text = "Full and Cut keep hold or tracking on."
		note = "Guide to orbit will replace the active steering controller."
		guide = note
	elif s.fuel_kg <= 0.0 and s.phase != "orbit":
		# A dry engine still has a stage. Consuming it cannot start the climb.
		engine_issue = "Load propellant before departure."
		$Cue.text = engine_issue
		note = "Check the engine and fuel supply in Assembly before rolling out."
	elif pilot.reason:
		note = pilot.reason
	elif not reading.plan:
		$Cue.text = "Check the height and bearing."
		guide = $Cue.text
	elif s.phase == "orbit":
		$Cue.text = "Orbit measured in the current frame."
		note = "Return to flight to inspect the map or plan a transfer."
	else:
		if not engine_issue:
			primary = $Guide
		elif reading.drive.solid:
			$Cue.text = "Solid motor active."
			if not flying and s.thrust_n == 0.0 and reading.drive.thrust_n > 0.0:
				$Cue.text = "Solid motor lit. Play starts thrust."
			note = engine_issue
		elif warning:
			$Cue.text = "Check the next stage."
			note = engine_issue
		else:
			if not $Stage.disabled:
				primary = $Stage
			$Cue.text = "A fueled engine stage is required."
			note = engine_issue
		if s.secured:
			$Cue.text = "Surface restraint engaged."
			if primary == $Guide:
				note = "Guide arms an airless departure. The restraint releases when time advances." if reading.airless \
					else "Guidance releases the restraint when time advances."
	if engine_issue and not $Guide.disabled:
		guide = engine_issue
	if issue:
		# A rejected request can repeat the advice already shown in gray.
		note = "Guidance unavailable. " + issue if issue == engine_issue else issue
	if warning and station.id != "locked":
		note = note + " " + warning if active else warning + " " + note
	_emphasize(primary)
	_command_hints(station, warning, guide, s.secured)
	_sync_focus()
	$Status.tooltip_text = $Status.text
	$Notice.text = note
	$Notice.add_theme_color_override("font_color", UI.SUN if issue or station.assisted or station.id == "locked" else UI.SUB)
