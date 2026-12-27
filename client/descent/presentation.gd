extends "res://client/descent/layout.gd"
## Render detached measurements and controller status. No flight commands.
var reading := {}
var proposal := {}
var issue := ""
var accepted := false
var aiming := false
var next_s := INF


func _crossing(s: Dictionary, armed: bool) -> void:
	var m := reading
	$Subpoint.text = Instruments.coords(m.track)
	$Predicted.text = ""
	$Crossing.text = ""
	match m.status:
		"grounded":
			$Event.text = "Secured" if s.secured else "On surface"
			$Crossing.text = "Support points   %d" % s.contact_count
			$Predicted.text = "Peak impact  %.2f m/s" % s.impact_mps
		"approach":
			var hit: Dictionary = m.contact
			$Event.text = "Coast contact in %.2f s" % hit.delay_s
			$Crossing.text = "Coast     " + Instruments.coords(hit.track)
			$Predicted.text = "V %+.1f    H %.1f m/s" % [hit.track.vertical_mps, hit.track.horizontal_mps]
		"transition":
			$Event.text = "Leaving local frame"
			$Crossing.text = "%s in %.1f s" % [m.transition.destination.capitalize(), m.transition.time_s]
		"clear":
			$Event.text = "No contact this pass"
			$Crossing.text = "Ballistic ground track"
		"no_surface": $Event.text = "No surface"
		_: $Event.text = "Unknown contact"
	var qualifiers := ["Smooth sphere"]
	if m.atmosphere:
		qualifiers.append("drag omitted")
	if armed or m.powered:
		qualifiers.append("burns omitted")
	if m.attitude_model == "fixed":
		qualifiers.append("attitude held")
	qualifiers.append("terrain is visual only")
	$Uncertainty.text = "   ·   ".join(qualifiers)


func _targets() -> void:
	var mark: Dictionary = reading.target
	$SiteRange.text = Instruments.distance(mark.get("distance_m"))
	$Along.text = Instruments.distance(mark.get("along_m"))
	$Cross.text = Instruments.distance(mark.get("cross_m"))
	$Bearing.text = "Click the track or enter coordinates."
	if mark:
		var frame := "ground course" if reading.track.heading_rad != null else "north"
		$Bearing.text = "Bearing  %s    ·    axes follow %s" % [Instruments.bearing(mark.bearing_rad), frame]
	$Miss.text = "Coast miss    " + Instruments.distance(reading.contact.get("miss", {}).get("distance_m"))
	$Clear.disabled = not mark


func _show_mode(button: Button, selected: bool, active: bool) -> void:
	button.disabled = active
	button.set_pressed_no_signal(selected)
	button.get_node("Selection").visible = selected
	button.accessibility_name = button.text + (", selected" if selected else "")
	UI.paint(button, Color("194842") if selected else UI.EDGE, UI.SEA if selected else UI.TEXT)


func _rehearsal_controls(active: bool, calculating: bool) -> void:
	_show_mode($Free, not aiming, active)
	_show_mode($Aim, aiming, active)
	$Simulate.text = "Cancel" if calculating else "Rehearse"
	# On atmospheric worlds the action still explains the planner's refusal.
	var primary: bool = calculating or not reading.atmosphere
	UI.paint($Simulate, UI.PRIMARY if primary else UI.EDGE, UI.DARK if primary else UI.TEXT)
	var hint := "Fly a copy. The mark is for comparison only."
	if calculating:
		hint = "Cancel the rehearsal. Keep the live flight and scheduled burns unchanged."
	elif aiming:
		hint = "On a copy, adjust the release burn toward the marked site."
	$Simulate.tooltip_text = hint
	$Simulate.accessibility_description = hint
	$Delay.editable = not calculating and not active and not reading.contact
	$Delay.tooltip_text = "This approach uses no release delay." if reading.contact else "Time to orbital release in seconds."
	$Delay.accessibility_description = $Delay.tooltip_text


func _controls(s: Dictionary, queue: Dictionary, flying: bool, calculating: bool, auto: bool) -> void:
	var active: bool = queue.get("armed", false)
	var nodes: Array = queue.get("nodes", [])
	next_s = INF
	for node in nodes:
		if node.epoch_s > s.elapsed_s:
			next_s = node.epoch_s
			break
	$Track.text = "Track up" if chart.track_up else "North up"
	$Burns.disabled = queue.is_empty()
	_rehearsal_controls(active, calculating)
	$Play.text = "Pause" if flying else "Play   Space"
	$Simulate.disabled = not calculating and (not queue or active or auto or flying)
	$Use.disabled = not proposal or accepted or calculating or active or flying or auto
	$Use.text = "Replace burns" if nodes and not accepted else "Use burns"
	$Arm.disabled = nodes.is_empty() or calculating
	$Arm.text = "Cancel burns" if active else "Arm"
	$Next.disabled = not is_finite(next_s) or not active
	$Touch.disabled = not active or not accepted or proposal.get("arrival_s", 0.0) <= s.elapsed_s
	$Manual.disabled = not active and not auto
	$Stage.disabled = s.stage < 0
	$Gear.text = "Retract   G" if s.controls.gear > 0 else "Deploy   G"
	$Anchor.text = "Secure on contact"
	if s.secured:
		$Anchor.text = "Release"
	elif reading.status == "grounded":
		$Anchor.text = "Secure now"
	elif s.secure_on_contact:
		$Anchor.text = "Restraint armed"
	UI.paint($Arm, UI.SUN if not $Arm.disabled else UI.EDGE, UI.DARK if not $Arm.disabled else UI.TEXT)
	UI.paint($Use, UI.SEA if not $Use.disabled else UI.EDGE, UI.DARK if not $Use.disabled else UI.TEXT)
	UI.paint($Anchor, Color("194842") if s.secured or s.secure_on_contact else UI.EDGE,
		UI.SEA if s.secured or s.secure_on_contact else UI.TEXT)


func _program(s: Dictionary, queue: Dictionary, calculating: bool) -> void:
	var active: bool = queue.get("armed", false)
	var status: String = queue.get("status", "Manual")
	var next_mode := "Next rehearsal   ·   " + ("Aim at site" if aiming else "Free site")
	$Status.text = "Complete" if status == "Maneuver complete" else status
	$Status.tooltip_text = status
	$Analysis.text = ""
	$Footprint.text = ""
	if calculating:
		$Report.text = "Flying a copy of this vehicle…"
		$Measure.text = "Live controls remain available."
		$Footprint.text = "Checking ignition, thrust and contact."
	elif proposal:
		var burns := "1 burn" if proposal.nodes.size() == 1 else "%d burns" % proposal.nodes.size()
		$Report.text = "%s   ·   %.1f kg propellant" % [burns, proposal.propellant_kg]
		$Measure.text = "Contact   V %+.2f   H %.2f m/s" % [proposal.vertical_mps, proposal.horizontal_mps]
		var state := "Trial"
		if accepted:
			state = "Armed" if active else "Draft"
		$Footprint.text = state + "   ·   " + Instruments.coords(proposal.site)
		var offset := Survey.Ground.offset(proposal.site, reading.site)
		var miss := "   ·   Miss " + Instruments.distance(offset.distance_m) if offset else ""
		$Analysis.text = "T+ %.2f s" % proposal.arrival_s + miss
		if proposal.has("miss"):
			$Report.text = "%s  ·  %.1f kg  ·  T+ %.2f s" % [burns, proposal.propellant_kg, proposal.arrival_s]
			$Analysis.text = "Miss %s    Cross %s" % [Instruments.distance(proposal.miss.distance_m),
				Instruments.distance(proposal.miss.cross_m)]
	elif active or queue.get("nodes", []):
		$Report.text = "%s   ·   %d remaining" % [status, queue.nodes.size()]
		$Measure.text = "Next in %.2f s" % (next_s-s.elapsed_s) if is_finite(next_s) else "Final maneuver"
		if active and queue.progress:
			$Footprint.text = "%.2f m/s remaining" % queue.progress.left_mps
		$Analysis.text = next_mode
	else:
		$Report.text = next_mode
		$Measure.text = "Refine release toward the marked site." if aiming else "The marked site is for comparison."
		if reading.atmosphere:
			$Footprint.text = "Airless surfaces only."
		elif reading.status == "grounded":
			$Footprint.text = "Already on the surface."
		elif aiming and not reading.site:
			$Footprint.text = "Mark a site on the survey."
		elif reading.contact:
			$Footprint.text = "Use Free site on this approach." if aiming else "Braking from this approach."
		else:
			$Footprint.text = "Set a delay for orbital release."
		$Analysis.text = "Review burns before arming."


func present(ship, queue: Dictionary, rate: float, jumping: bool, calculating: bool, auto: bool) -> void:
	var s: Dictionary = ship.state
	var active: bool = queue.get("armed", false)
	$Vehicle.text = "%s   /   %s" % [reading.primary.capitalize() if reading.primary else "Local", s.name]
	$Rate.text = "Advancing" if jumping else ("Paused" if rate == 0 else "%.1f×" % rate)
	$Clock.text = "T+ " + UI.clock(s.elapsed_s) + ".%02d" % floori(fmod(s.elapsed_s, 1.0)*100.0)
	$Power.text = "Demand %.1f%%     Thrust %.2f kN     Fuel %.1f kg" % [
		s.controls.throttle*100.0, s.thrust_n/1000.0, s.fuel_kg]
	instruments.present(reading)
	chart.show_flight(reading, ship, proposal.get("site", {}))
	_crossing(s, active or auto)
	_targets()
	_controls(s, queue, rate > 0.0 or jumping, calculating, auto)
	_program(s, queue, calculating)
	var note := "Click to place a site. Wheel to zoom. Coast shows the path with engines off."
	if active or auto:
		note = "Guidance active. Manual flight inputs will interrupt it."
	elif proposal.has("miss"):
		var basis := "north" if proposal.miss.axes == "north" else "release track"
		note = "Site from predicted contact, relative to %s    ·    Forward %s    ·    Right %s    ·    Review before arming." % [
			basis, Instruments.distance(proposal.miss.along_m), Instruments.distance(proposal.miss.cross_m)]
	elif proposal:
		note = "Free-site burns ignore the mark. Review the miss and impact speeds before arming."
	elif reading.atmosphere:
		note = "This world has an atmosphere. Coast and braking estimates omit drag. Rehearsal requires an airless world."
	elif reading.drive.thrust_n <= 0.0:
		note = "No usable thrust on this stage. Check ignition and propellant."
	elif reading.brake.get("hover_fraction", 0.0) != null and reading.brake.get("hover_fraction", 0.0) >= 1.0:
		note = "Available thrust cannot overcome local gravity at this mass."
	$Notice.text = issue if issue else note
	$Notice.add_theme_color_override("font_color", UI.SUN if issue or active or auto else UI.SUB)
