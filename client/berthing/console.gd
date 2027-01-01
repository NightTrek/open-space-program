extends Control
## Panel layout in the 1280 × 724 space below the program navigation.
const UI = preload("res://client/program/palette.gd")
const Fields = preload("res://client/controls/inputs.gd")
const Glass = preload("res://client/berthing/glass.gd")
const KEYS := {
	KEY_A: ["Left","A  Left","right",-1.0], KEY_D: ["Right","D  Right","right",1.0],
	KEY_UP: ["PitchUp","↑  Pitch","pitch",1.0], KEY_DOWN: ["PitchDown","↓  Pitch","pitch",-1.0],
	KEY_W: ["Up","W  Up","up",1.0], KEY_S: ["Down","S  Down","up",-1.0],
	KEY_LEFT: ["YawLeft","←  Yaw","yaw",-1.0], KEY_RIGHT: ["YawRight","→  Yaw","yaw",1.0],
	KEY_R: ["In","R  In","forward",1.0], KEY_F: ["Out","F  Out","forward",-1.0],
	KEY_Q: ["RollLeft","Q  Roll","roll",-1.0], KEY_E: ["RollRight","E  Roll","roll",1.0]}
const MODES := ["Exterior","Port","Instruments","Chase"]
const STEERING := {
	"Brake":"Match relative velocity. Press B.",
	"Hold":"Maintain the current gap or the distance you enter. Press H.",
	"Retreat":"Move clear or use the distance you enter.",
	"Manual":"Clear steering commands and take manual control.",
	"Guide":"Steer toward the receiving port. Press G. Manual input takes control."
}
var panel
var labels := {}
var buttons := {}
var interval: LineEdit
var distance: LineEdit
var gain: LineEdit
var _styles := {}
var _captions := {}
var _command_state := []


func _text(key: String, rect: Rect2, copy := "", points := 14, color := UI.SUB, right := false) -> Label:
	var label := UI.text(self,rect,copy,points,color,right)
	if key:
		labels[key] = label
		label.name = key
	return label


func _button(id: String, rect: Rect2, copy: String, action: Callable, points := 15) -> Button:
	var button := UI.button(self,id,rect,copy,action,false,points)
	buttons[id] = button
	return button


func _describe(item: Control, title: String, detail: String) -> void:
	item.accessibility_name = title
	item.accessibility_description = detail
	item.tooltip_text = detail


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.panel(self,Rect2(14,8,1252,46))
	_button("Return",Rect2(24,15,99,32),"‹  Range",panel.leave)
	_text("",Rect2(142,12,119,38),"Docking",21,UI.TEXT)
	_text("Names",Rect2(255,12,272,38),"",16,UI.SEA)
	for i in MODES.size():
		_button(MODES[i],Rect2(534+i*108,15,101,32),MODES[i],panel.camera.bind(i),14)
	_button("Fit",Rect2(966,15,56,32),"Fit",panel.eye.reset,14)
	_text("Clock",Rect2(1030,12,218,38),"",15,UI.TEXT,true)
	UI.panel(self,Rect2(916,64,350,254))
	_text("Mode",Rect2(931,72,194,30),"",16,UI.SEA)
	_button("Ports",Rect2(1127,72,124,30),"Collars",panel.pick_ports,14)
	_text("GapTitle",Rect2(931,110,142,18),"AXIAL GAP",12)
	_text("",Rect2(1096,110,154,18),"SIDE OFFSET",12,UI.SUB,true)
	_text("Gap",Rect2(931,128,157,31),"",23,UI.TEXT)
	_text("Offset",Rect2(1090,128,160,31),"",23,UI.TEXT,true)
	for i in 5:
		var y := 167+i*28
		_text("TiltTitle" if i==2 else "",Rect2(931,y,80,24),["Right","Up","Axis tilt","Speed","Mono"][i])
		_text("Value%d"%i,Rect2(1002,y,100,24),"",15,UI.TEXT,true)
		_text("Detail%d"%i,Rect2(1105,y,145,24),"",14,UI.SUB,true)
	var hints := Theme.new()
	var surface := UI.box(UI.PANEL,5,UI.RIM)
	surface.set_content_margin_all(8)
	hints.set_stylebox("panel","TooltipPanel",surface)
	hints.set_color("font_color","TooltipLabel",UI.TEXT)
	hints.set_font_size("font_size","TooltipLabel",15)
	# Keep the three-line Stop explanation between Closure and the dial.
	var stop_hints: Theme = hints.duplicate()
	var stop_box: StyleBoxFlat = surface.duplicate()
	stop_box.content_margin_top = 3
	stop_box.content_margin_bottom = 3
	stop_hints.set_stylebox("panel","TooltipPanel",stop_box)
	stop_hints.set_font_size("font_size","TooltipLabel",14)
	stop_hints.set_constant("line_spacing","TooltipLabel",0)
	for item: Label in [labels.Value0,labels.Value1,labels.Value2,labels.Detail2,labels.Detail3]:
		item.mouse_filter = Control.MOUSE_FILTER_PASS
		item.theme = stop_hints if item==labels.Detail3 else hints
		item.child_entered_tree.connect(_offset_child)
	labels.Value2.accessibility_description = "0° = face-to-face collar axes."
	labels.Value2.tooltip_text = labels.Value2.accessibility_description
	labels.Detail2.accessibility_description = "0° = matched collar twist."
	labels.Detail2.tooltip_text = labels.Detail2.accessibility_description
	UI.panel(self,Rect2(916,328,350,278))
	_text("",Rect2(931,337,151,23),"TRANSLATE",13,UI.SEA)
	_text("",Rect2(1094,337,157,23),"ROTATE",13,UI.SEA)
	var i := 0
	for key in KEYS:
		var item: Array = KEYS[key]
		var b := _button(item[0],Rect2(930+(i%4)*82,365+floori(i/4.0)*40,76,34),item[1],func():pass,14)
		b.button_down.connect(panel.touch.bind(key,true))
		b.button_up.connect(panel.touch.bind(key,false))
		i += 1
	_text("",Rect2(931,490,74,34),"Input %",14)
	gain = Fields.field(self,"Gain",Rect2(1008,490,79,34),"%", "100")
	_describe(gain,"Steering input percentage","Set manual steering authority from 0 to 100 percent.")
	_button("Zero",Rect2(1095,490,157,34),"Clear commands",panel.issue.bind("manual"),14)
	_text("Hands",Rect2(931,533,319,25),"",14,UI.TEXT)
	_text("Jets",Rect2(931,565,319,26),"",14,UI.SUB)
	UI.panel(self,Rect2(14,616,1252,94))
	_button("Play",Rect2(27,628,132,36),"Play   Space",panel.play)
	interval = Fields.field(self,"Interval",Rect2(167,628,110,36),"s","1")
	_text("",Rect2(282,628,13,36),"s",15)
	_describe(interval,"Advance interval in seconds","Press Enter to advance by this many seconds, then pause.")
	interval.text_submitted.connect(func(_value):panel.step())
	_button("Advance",Rect2(298,628,86,36),"Advance",panel.step)
	_describe(buttons.Advance,"Advance","Advance all flights for the entered seconds, then pause.")
	_button("Brake",Rect2(406,628,98,36),"Brake   B",panel.issue.bind("brake"))
	_button("Hold",Rect2(512,628,94,36),"Hold   H",panel.issue.bind("hold"))
	_button("Retreat",Rect2(614,628,104,36),"Retreat",panel.issue.bind("retreat"))
	distance = Fields.field(self,"StandOff",Rect2(726,628,101,36),"Gap in m","",14)
	_describe(distance,"Target gap in metres","Optional gap for Hold or Retreat. Leave empty for automatic spacing.")
	_button("Manual",Rect2(835,628,103,36),"Manual",panel.issue.bind("manual"))
	_button("Guide",Rect2(946,628,148,36),"Guide in   G",panel.issue.bind("guide"))
	_button("Release",Rect2(1116,628,137,36),"Release",panel.issue.bind("release"))
	for id in STEERING:
		_captions[id] = buttons[id].text
	_text("Hint",Rect2(28,671,803,31),"",14,UI.TEXT)
	labels.Hint.accessibility_name = "Docking status"
	_text("Event",Rect2(839,671,410,31),"",14,UI.SUB,true)


func _paint(id: String, ink: Color, fg: Color) -> void:
	if _styles.get(id)==ink:
		return
	_styles[id] = ink
	UI.paint(buttons[id],ink,fg)


func advise(note: String, color := UI.SUB) -> void:
	labels.Hint.text = note
	labels.Hint.tooltip_text = note
	labels.Hint.accessibility_description = note
	labels.Hint.add_theme_color_override("font_color",color)


func _commands(s: Dictionary) -> void:
	# Time and steering are independent. A timed advance also reports running.
	var state := [panel.running, s.mode, s.locked]
	if state == _command_state:
		return
	_command_state = state
	var clock := "Pause" if panel.running else "Play"
	buttons.Play.text = clock + "   Space"
	_describe(buttons.Play,clock,"Pause all flights. Press Space." if panel.running else "Start the range clock. Press Space.")
	_paint("Play",UI.SUN if panel.running else UI.SEA,UI.DARK)
	var locked_help := "Release the joint to steer."
	for key in KEYS:
		var axis: Button = buttons[KEYS[key][0]]
		axis.disabled = s.locked
		_describe(axis,axis.text,locked_help if s.locked else
			"Click while paused to set a command. Hold during play to steer.")
	for id in STEERING:
		var selected: bool = s.mode == id.to_lower()
		var button: Button = buttons[id]
		button.disabled = s.locked
		button.text = ("✓ " if selected else "") + _captions[id]
		var title: String = "Guide in" if id == "Guide" else id
		var detail: String = STEERING[id] + ("" if panel.running else " The clock stays paused.")
		_describe(button,title + (", selected" if selected else ""),locked_help if s.locked else detail)
		_paint(id,Color("194842") if selected else UI.EDGE,UI.SEA if selected else UI.TEXT)
	buttons.Zero.disabled = s.locked
	_describe(buttons.Zero,"Clear commands",locked_help if s.locked else STEERING.Manual)
	buttons.Release.disabled = not s.locked
	_describe(buttons.Release,"Release","Separate the ships now without changing the clock." if s.locked else "Available when the ports lock.")
	_paint("Release",Color("49372a") if s.locked else UI.EDGE,UI.SUN if s.locked else UI.TEXT)


# A cursor-relative tooltip covers neighboring readouts.
# Keep the standard dwell and dismissal, then place it below Closure.
func _offset_child(child: Node) -> void:
	if child is PopupPanel and child.theme_type_variation == &"TooltipPanel":
		child.visibility_changed.connect(_show_offset.bind(child),CONNECT_ONE_SHOT)


func _show_offset(tip: PopupPanel) -> void:
	if not tip.visible or not tip.is_embedded():
		return
	tip.size_changed.connect(_place_offset.bind(tip))
	_place_offset(tip)


func _place_offset(tip: PopupPanel) -> void:
	# Embedded windows use logical coordinates even on scaled displays.
	var stop: bool = tip.get_parent()==labels.Detail3
	var top := 138 if stop else 144
	var corner := get_global_transform_with_canvas() * Vector2(908,top)
	var at := Vector2i(corner) - Vector2i(tip.size.x,0)
	if stop and panel.eye.mode==1:
		# Glass._optic draws the 26 px cross only inside this part of the sight.
		var eye = panel.eye
		var p: Vector2 = eye.project(1)
		if Rect2(Vector2(24,62),eye.size-Vector2(48,106)).has_point(p):
			var lens: Transform2D = eye.get_global_transform_with_canvas()
			var target := lens*p
			var box := Rect2(at,tip.size)
			if target.distance_to(target.clamp(box.position,box.end))<=26.0:
				var center: Vector2 = lens*(eye.size*0.5)
				at.x = roundi(2.0*center.x)-at.x-tip.size.x
	if tip.position!=at and get_viewport().get_visible_rect().encloses(Rect2(at,tip.size)):
		tip.position = at


func _refresh_offset_tip(label: Label, full: String) -> void:
	# Godot copies the text on opening. The metres can change while
	# the pointer is still and the rounded number stays the same.
	for child in label.get_children():
		if child is PopupPanel and child.visible and child.theme_type_variation == &"TooltipPanel":
			var caption := child.get_child(0) as Label if child.get_child_count()==1 else null
			if caption and caption.text!=full:
				caption.text = full
				child.reset_size()
			if label==labels.Detail3 and child.is_embedded():
				_place_offset(child)


func _offset(label: Label, axis: String, metres: float) -> void:
	var full := Glass.motion_text(metres) + " m"
	if label.accessibility_description != full:
		_describe(label,axis + " offset",full)
		if label.get_child_count()>0:
			_refresh_offset_tip(label,full)
	if absf(metres)<1000.0 or not is_finite(metres):
		label.text = full
		return
	label.text = ("+" if metres>0.0 else "") + Glass.length_text(metres)


func _stop(metres: Variant) -> void:
	var label: Label = labels.Detail3
	label.text = "No braking" if metres==null else "Stop  "+Glass.length_text(metres)
	var help := "No reverse thrust to\ncounter the closing speed." if metres==null else \
		"Ideal stop uses available\nreverse thrust. Excludes\nactuator delay and rotation."
	if label.accessibility_description != help:
		_describe(label,label.text,help)
	elif label.accessibility_name != label.text:
		label.accessibility_name = label.text
	# The target can move while the explanation stays the same.
	if label.get_child_count()>0:
		_refresh_offset_tip(label,help)


func refresh() -> void:
	var s: Dictionary = panel.reading
	for i in MODES.size():
		_paint(MODES[i],Color("1a4a4b") if panel.eye.mode==i else UI.EDGE,UI.SEA if panel.eye.mode==i else UI.TEXT)
	buttons.Fit.disabled = panel.eye.mode==2
	var names := "%s    →    %s"%[s.primary_name,s.target_name]
	labels.Names.text = names
	labels.Names.tooltip_text = names
	labels.Clock.text = "T+%.2f s    /    %s"%[s.elapsed_s,"Live" if panel.running else "Paused"]
	labels.Mode.text = s.status
	labels.Mode.tooltip_text = s.status
	buttons.Ports.text = "Ports  %d → %d"%[s.a.id,s.b.id]
	buttons.Ports.tooltip_text = "%s #%d    →    %s #%d    ·    Choose exposed collars"%[s.a.name,s.a.id,s.b.name,s.b.id]
	var compressed: bool = s.locked and s.gap_m<0.0
	labels.GapTitle.text = "COMPRESSION" if compressed else "AXIAL GAP"
	labels.Gap.text = Glass.length_text(absf(s.gap_m) if compressed else s.gap_m)
	labels.Offset.text = Glass.length_text(s.lateral_m)
	_offset(labels.Value0,"Right",s.right_m)
	_offset(labels.Value1,"Up",s.up_m)
	labels.Value2.text = "%.2f°"%s.alignment_deg
	labels.Value3.text = "%.3f m/s"%s.speed_mps
	labels.Value4.text = "%.2f kg"%s.fuel_kg
	labels.Detail0.text = Glass.motion_text(s.right_mps) + " m/s"
	labels.Detail1.text = Glass.motion_text(s.up_mps) + " m/s"
	labels.Detail2.text = "Collar roll  %+.2f°"%s.roll_deg
	var tilt_name: String = "Axis tilt, " + labels.Value2.text
	var roll_name := "Collar roll, %+.2f°"%s.roll_deg
	if labels.Value2.accessibility_name != tilt_name:
		labels.Value2.accessibility_name = tilt_name
	if labels.Detail2.accessibility_name != roll_name:
		labels.Detail2.accessibility_name = roll_name
	_stop(s.brake_distance_m)
	labels.Detail4.text = "%.3f kg used"%s.used_kg
	labels.Hands.text = "Hold arrows or keys to steer." if panel.running else "Click to set inputs for the next step."
	labels.Jets.text = "%d jets    ·    %.1f N    ·    Brake %.3f m/s²"%[s.jet_count,s.thrust_n,s.braking_mps2]
	if s.locked:
		labels.Hands.text = "Joint locked. Release to fly apart."
		labels.Jets.text = "Contact at %.3f m/s    ·    %.3f J lost"%[s.impact_mps,s.dissipated_j]
	_commands(s)
	for key in KEYS:
		var item: Array = KEYS[key]
		var lit: bool = s.controls[item[2]]*item[3]>0.0
		_paint(item[0],UI.SUN if lit else UI.EDGE,UI.DARK if lit else UI.TEXT)
	labels.Event.text = "C    Camera     •     Esc    Back"
	if s.events:
		var last: Dictionary = s.events.back()
		labels.Event.text = "T+%.2f s    /    %s"%[last.time_s,last.kind]
	labels.Event.tooltip_text = labels.Event.text
	if panel.warning:
		advise(panel.warning,UI.SUN)
	elif s.locked:
		advise("Locked    /    %.2f N·s impulse    ·    %.3f J dissipated    ·    Release to separate."%[s.impulse_ns,s.dissipated_j],UI.SEA)
	elif s.jet_count == 0:
		advise("No active jets. Use Flights to activate fitted jets or change the chaser.", UI.SUN)
	elif s.fuel_kg == 0.0:
		advise("No usable monopropellant. Open Flights → End approach and switch chasers for a rescue.", UI.SUN)
	elif Glass.separating(s):
		advise("Ports separating." if panel.running else "Ports separating. Play or Advance to open the gap.", UI.SEA)
	elif s.gap_m<0.0:
		advise("Past the receiving face. Retreat to a positive gap or guide around for another approach.",UI.SUN)
	elif s.closure_mps>0.0 and (s.brake_distance_m==null or s.brake_distance_m>=s.gap_m):
		advise("The ideal stopping distance exceeds the gap. Brake or retreat now.",UI.SUN)
	elif s.mode in ["hold","retreat"]:
		var action := "active" if panel.running else "selected"
		var gap := "%s %s. Target gap %s." % [s.mode.capitalize(),action,Glass.length_text(s.hold_m)]
		advise(gap + ("" if panel.running else " Play or Advance to move."),UI.SEA)
	elif s.mode=="guide":
		advise("Guide in active. Steer manually to take control." if panel.running else
			"Guide in selected. Play or Advance to approach.",UI.SEA)
	elif s.mode=="brake":
		advise("Brake active. Matching relative velocity." if panel.running else
			"Brake selected. Play or Advance to match velocity.")
	else:
		advise("Manual steering. Choose Guide in for assistance." if panel.running else
			"Manual steering. Set inputs or choose Guide in, then Play or Advance.")
