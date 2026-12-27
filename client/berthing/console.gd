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
var panel
var labels := {}
var buttons := {}
var interval: LineEdit
var distance: LineEdit
var gain: LineEdit
var _styles := {}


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
		_text("",Rect2(931,y,80,24),["Right","Up","Tilt","Speed","Mono"][i])
		_text("Value%d"%i,Rect2(1002,y,100,24),"",15,UI.TEXT,true)
		_text("Detail%d"%i,Rect2(1105,y,145,24),"",14,UI.SUB,true)
	labels.Detail3.tooltip_text = "Ideal stop uses available reverse thrust. Excludes actuator delay and rotation."
	UI.panel(self,Rect2(916,328,350,278))
	_text("",Rect2(931,337,151,23),"TRANSLATE",13,UI.SEA)
	_text("",Rect2(1094,337,157,23),"ROTATE",13,UI.SEA)
	var i := 0
	for key in KEYS:
		var item: Array = KEYS[key]
		var b := _button(item[0],Rect2(930+(i%4)*82,365+floori(i/4.0)*40,76,34),item[1],func():pass,14)
		b.button_down.connect(panel.touch.bind(key,true))
		b.button_up.connect(panel.touch.bind(key,false))
		b.tooltip_text = "Click while paused to set a command. Hold during play to steer."
		i += 1
	_text("",Rect2(931,490,74,34),"Input %",14)
	gain = Fields.field(self,"Gain",Rect2(1008,490,79,34),"%", "100")
	_button("Zero",Rect2(1095,490,157,34),"Clear commands",panel.issue.bind("manual"),14)
	_text("Hands",Rect2(931,533,319,25),"",14,UI.TEXT)
	_text("Jets",Rect2(931,565,319,26),"",14,UI.SUB)
	UI.panel(self,Rect2(14,616,1252,94))
	_button("Play",Rect2(27,628,132,36),"Play   Space",panel.play)
	interval = Fields.field(self,"Interval",Rect2(167,628,110,36),"s","1")
	_text("",Rect2(282,628,13,36),"s",15)
	interval.tooltip_text = "Elapsed seconds"
	interval.text_submitted.connect(func(_value):panel.step())
	_button("Advance",Rect2(298,628,86,36),"Advance",panel.step)
	_button("Brake",Rect2(392,628,88,36),"Brake   B",panel.issue.bind("brake"))
	_button("Hold",Rect2(488,628,88,36),"Hold   H",panel.issue.bind("hold"))
	_button("Retreat",Rect2(585,628,105,36),"Retreat",panel.issue.bind("retreat"))
	distance = Fields.field(self,"StandOff",Rect2(698,628,101,36),"Gap in m","",14)
	distance.tooltip_text = "Optional target gap in metres for Hold or Retreat. Leave empty for automatic spacing."
	_button("Manual",Rect2(823,628,103,36),"Manual",panel.issue.bind("manual"))
	_button("Guide",Rect2(934,628,174,36),"Guide in   G",panel.issue.bind("guide"))
	_button("Release",Rect2(1116,628,137,36),"Release",panel.issue.bind("release"))
	_text("Hint",Rect2(28,671,814,31),"",14,UI.TEXT)
	_text("Event",Rect2(839,671,410,31),"",14,UI.SUB,true)


func _paint(id: String, ink: Color, fg: Color) -> void:
	if _styles.get(id)==ink:
		return
	_styles[id] = ink
	UI.paint(buttons[id],ink,fg)


func advise(note: String, color := UI.SUB) -> void:
	labels.Hint.text = note
	labels.Hint.tooltip_text = note
	labels.Hint.add_theme_color_override("font_color",color)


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
	labels.Value0.text = Glass.motion_text(s.right_m) + " m"
	labels.Value1.text = Glass.motion_text(s.up_m) + " m"
	labels.Value2.text = "%.2f°"%s.alignment_deg
	labels.Value3.text = "%.3f m/s"%s.speed_mps
	labels.Value4.text = "%.2f kg"%s.fuel_kg
	labels.Detail0.text = Glass.motion_text(s.right_mps) + " m/s"
	labels.Detail1.text = Glass.motion_text(s.up_mps) + " m/s"
	labels.Detail2.text = "Roll  %+.2f°"%s.roll_deg
	labels.Detail3.text = "No braking" if s.brake_distance_m==null else "Stop  "+Glass.length_text(s.brake_distance_m)
	labels.Detail4.text = "%.3f kg used"%s.used_kg
	labels.Hands.text = "Hold arrows or keys to steer." if panel.running else "Click to set inputs for the next step."
	labels.Jets.text = "%d jets    ·    %.1f N    ·    Brake %.3f m/s²"%[s.jet_count,s.thrust_n,s.braking_mps2]
	if s.locked:
		labels.Hands.text = "Joint locked. Release to fly apart."
		labels.Jets.text = "Contact at %.3f m/s    ·    %.3f J lost"%[s.impact_mps,s.dissipated_j]
	buttons.Play.text = "Pause   Space" if panel.running else "Play   Space"
	_paint("Play",UI.SUN if panel.running else UI.SEA,UI.DARK)
	for key in KEYS:
		var item: Array = KEYS[key]
		var lit: bool = s.controls[item[2]]*item[3]>0.0
		_paint(item[0],UI.SUN if lit else UI.EDGE,UI.DARK if lit else UI.TEXT)
		buttons[item[0]].disabled = s.locked
	for id in ["Guide","Manual","Hold","Brake","Retreat","Zero"]:
		buttons[id].disabled = s.locked
		var selected: bool = s.mode==id.to_lower()
		if id=="Guide" and not selected:
			_paint(id,UI.SEA,UI.DARK)
		else:
			_paint(id,Color("17665e") if selected else UI.EDGE,UI.SEA if selected else UI.TEXT)
	buttons.Release.disabled = not s.locked
	_paint("Release",UI.SEA if s.locked else UI.EDGE,UI.DARK if s.locked else UI.TEXT)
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
	elif s.gap_m<0.0:
		advise("Past the receiving face. Retreat to a positive gap or guide around for another approach.",UI.SUN)
	elif s.closure_mps>0.0 and (s.brake_distance_m==null or s.brake_distance_m>=s.gap_m):
		advise("The ideal stopping distance exceeds the gap. Brake or retreat now.",UI.SUN)
	elif s.mode in ["hold","retreat"]:
		advise("Requested standoff   %s    /    Play or advance to fly."%Glass.length_text(s.hold_m),UI.SEA)
	elif s.mode=="guide":
		advise("Guidance active. Play or advance to approach. A manual input takes control.",UI.SEA)
	elif s.mode=="brake":
		advise("Matching relative velocity. Use Hold to control your distance.")
	else:
		advise("Guide in or steer manually. Hold and Retreat accept an optional gap in metres.")
