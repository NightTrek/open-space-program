extends Control
## Quantities always use the selected craft, even when detached paths cross.

const UI = preload("res://client/program/palette.gd")
const Catalog = preload("res://core/parts/catalog.gd")
const NAMES := {"AP":"Apoapsis","PE":"Periapsis","CONTACT":"Ground crossing",
	"ENTRY":"Atmosphere in","EXIT":"Atmosphere out"}
const COLORS := {"AP":UI.SEA,"PE":Color("7edcff"),"CONTACT":UI.RED,
	"ENTRY":UI.SUN,"EXIT":UI.SUN}
var chart
var _assembly := []
var _solids := []


static func compact(number: float) -> String:
	var power := floorf(log(absf(number))/log(10.0))
	return "%.2fe%.0f"%[number/pow(10.0,power),power]


static func delay(t: float) -> String:
	if t>86400.0*1e4:
		return "+"+compact(t/86400.0)+" d"
	if t<60.0:
		return "+%.1f s"%t
	if t<3600.0:
		return "+%dm %02ds"%[floori(t/60.0),floori(t)%60]
	if t<86400.0:
		return "+%dh %02dm"%[floori(t/3600.0),floori(t/60.0)%60]
	return "+%.2f d"%(t/86400.0)


# Use the Gm scale of the flight map. Below 10 Gm keep the 10 km
# resolution previously shown by two decimal places in Mm.
static func map_distance(m: float) -> String:
	var magnitude := absf(m)
	if magnitude >= 1.0e9 and magnitude < 1.0e13:
		if magnitude < 1.0e10:
			return String.num(m / 1.0e9, 5).trim_suffix(".0") + " Gm"
		return "%.3f Gm" % (m / 1.0e9)
	return distance(m)


static func distance(m: float, precise := true) -> String:
	if absf(m) >= 1e10:
		return compact(m)+" m"
	if absf(m) < 1 and m!=0:
		return "%.1f cm"%(m*100)
	if absf(m) >= 1e6:
		return ("%.2f Mm" if precise else "%.1f Mm")%(m/1e6)
	if absf(m) >= 1000.0:
		return ("%.2f km" if precise else "%.0f km")%(m/1000.0)
	return ("%.2f m" if precise else "%.0f m")%m


static func coordinate(rad: float, axis: String) -> String:
	var letter := axis[0] if rad >= 0.0 else axis[1]
	return "%.2f° %s"%[absf(rad_to_deg(rad)),letter]


func _text(at: Vector2, value: String, size_px: int, color: Color, width := -1.0, right := false) -> void:
	var align := HORIZONTAL_ALIGNMENT_RIGHT if right else HORIZONTAL_ALIGNMENT_LEFT
	draw_string(ThemeDB.fallback_font,at,value,align,width,size_px,color)


func _powered_model(parts: Array) -> String:
	# Selection, separation and restore can replace parts with identical IDs.
	# Resolve motors once per assembly and read their private grain live.
	if not is_same(parts, _assembly):
		_assembly = parts
		_solids.clear()
		for part in parts:
			var spec := Catalog.get_part(part.part_id)
			if spec.get("propellant") == "solid" and spec.engine:
				_solids.append(part)
	for motor in _solids:
		if motor.enabled and motor.lit and motor.fuel_kg > 0.0:
			return "Solid burns on · plot omits thrust and drag"
	return "Cutoff now   ·   no further thrust or drag"


func _draw() -> void:
	if not chart or not chart.coast:
		return
	var orbit = chart.coast
	var value: Dictionary = chart.probe if not chart.probe.is_empty() else orbit.initial
	var name: String = chart.camera_name()
	draw_style_box(UI.box(Color("091a2bc9"),7,UI.EDGE),Rect2(272,46,736,56))
	_text(Vector2(286,69),chart.primary_name+"   /   "+name,19,UI.TEXT)
	var model := "Gravity only   ·   atmospheric drag excluded" if orbit.atmosphere else "Gravity only"
	if orbit.kind == "Grounded":
		model = "Ground support   ·   no free coast yet"
	elif chart.powered:
		model = _powered_model(chart._ship.state.parts)
	_text(Vector2(286,89),model,13,UI.SUB,306)
	var summary: String = orbit.kind
	if orbit.inclination_deg != null and orbit.kind != "Grounded":
		summary += "    /    i  %.1f°"%orbit.inclination_deg
	if orbit.eccentricity != null:
		if orbit.inclination_deg==null:
			summary = "Radial flight"
		else:
			var shape := "%.3f"%orbit.eccentricity
			if shape=="1.000" and orbit.eccentricity!=1.0:
				shape = "< 1" if orbit.eccentricity<1.0 else "> 1"
			summary += "    /    e  "+shape
	_text(Vector2(621,68),summary,15,UI.SEA,373,true)
	var window := "Forecast  "+delay(chart.end_s)
	if orbit.period_s != null and not orbit.events.has("CONTACT"):
		window += "   ·   period  "+delay(orbit.period_s).substr(1)
		if chart.end_s>orbit.period_s:
			var pass_id: float = chart.pass_index+1.0
			window += "   ·   pass "+(compact(pass_id) if pass_id>=1e5 else "%.0f"%pass_id)
	elif orbit.kind in ["Hyperbola","Parabola"]:
		window += "   ·   open path"
	if chart.traces.size()>1:
		window += "   ·   %d paths"%chart.traces.size()
	_text(Vector2(603,89),window,13,UI.SUB,391,true)
	draw_rect(chart.PLOT,UI.EDGE,false,1)
	draw_style_box(UI.box(Color("091a2bec"),7,UI.EDGE),Rect2(272,450,736,83))
	var first := "Now" if chart.probe.is_empty() else ("Pinned" if chart.pinned else "Preview")
	_reading(286,first.to_upper(),delay(value.time_s),UI.SUN if chart.pinned else UI.SEA)
	_reading(426,"CENTRE ALTITUDE",distance(value.altitude_m),UI.TEXT)
	_reading(583,"INERTIAL SPEED","%.1f m/s"%value.speed_mps,UI.TEXT)
	_text(Vector2(766,470),"GROUND POSITION",12,UI.SUB)
	_text(Vector2(766,494),coordinate(value.lat_rad,"NS")+"   "+coordinate(value.lon_rad,"EW"),15,UI.TEXT)
	_slider(value)
	var can_sample: bool = chart.end_s>0.0
	var gestures := PackedStringArray(["Drag to pan"])
	if not chart.tracking:
		gestures.append("Right-drag to rotate")
	gestures.append("Wheel to zoom")
	if can_sample:
		gestures.append("Click to pin")
	gestures.append("Double-click to fit")
	var gap := "    /    " if chart.tracking else "   /   "
	_text(Vector2(282,553),gap.join(gestures),13,UI.SUB,723)
	if can_sample:
		_text(Vector2(282,570),"Shift + wheel adjusts the forecast",12,UI.SUB)
	var x := 992.0
	if chart.traces.size()>1:
		x = _swatch(x,"Other paths",Color("b593e8"))
	if orbit.atmosphere:
		x = _swatch(x,"In air",UI.SUN)
	x = _swatch(x,"Coast",UI.SEA)
	if can_sample:
		_swatch(x,"Drag time ruler",UI.TEXT)


func _swatch(x: float, title: String, tint: Color) -> float:
	var width := ThemeDB.fallback_font.get_string_size(title,HORIZONTAL_ALIGNMENT_LEFT,-1,12).x
	var at := Vector2(x-width,570)
	_text(at,title,12,UI.SUB)
	draw_line(at-Vector2(21,4),at-Vector2(7,4),tint,2.4,true)
	return at.x-39


func _reading(x: float, title: String, value: String, color: Color) -> void:
	_text(Vector2(x,470),title,12,UI.SUB)
	_text(Vector2(x,495),value,17,color)


func _slider(value: Dictionary) -> void:
	var a := Vector2(chart.SCRUB.position.x,518)
	var b := Vector2(chart.SCRUB.end.x,518)
	draw_line(a,b,UI.EDGE,4.0,true)
	if chart.end_s>0.0:
		for i in 25:
			var p := a.lerp(b,i/24.0)
			var n := 5 if i%6==0 else 2
			draw_line(p-Vector2.DOWN*n,p+Vector2.DOWN*n,UI.SUB,1.0)
		var pin := a.lerp(b,value.time_s/chart.end_s)
		draw_line(a,pin,UI.SEA,2.1,true)
		for key in chart.markers:
			var event: Dictionary = chart.markers[key]
			if event.time_s<=chart.end_s:
				draw_circle(a.lerp(b,event.time_s/chart.end_s),4,COLORS[key])
		draw_circle(pin,7,UI.DARK)
		draw_circle(pin,5,UI.SUN if chart.pinned else UI.TEXT)
