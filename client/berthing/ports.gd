extends Control
## Compare the exposed faces and relative state before requesting a change.
const UI = preload("res://client/program/palette.gd")
const Pair = preload("res://core/berthing/pair.gd")
const Glass = preload("res://client/berthing/glass.gd")
var panel
var _rows := []
var _index := [0,0]
var _names := []
var _titles := []
var _data := []
var _summary: Label
var _distance: Label
var _target: Label
var _notice: Label


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	var shade := ColorRect.new()
	shade.size = size
	shade.color = Color("020912a8")
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	UI.panel(self,Rect2(240,110,800,465),UI.PANEL)
	UI.text(self,Rect2(268,129,524,38),"Choose docking collars",23,UI.TEXT)
	UI.button(self,"Close",Rect2(887,131,125,34),"Close   Esc",hide)
	_target = UI.text(self,Rect2(268,175,735,24),"",15,UI.SUB)
	for i in 2:
		var x := 267+377*i
		UI.panel(self,Rect2(x,217,367,186),UI.DARK)
		_names.append(UI.text(self,Rect2(x+16,229,331,28),"",17,UI.SEA))
		for step in [-1,1]:
			var label := ("Chaser" if not i else "Target")+("Next" if step==1 else "Previous")
			UI.button(self,label,Rect2(x+(306 if step==1 else 16),270,44,35),"›" if step==1 else "‹",_change.bind(i,step),false,23)
		var heading := UI.text(self,Rect2(x+66,270,234,35),"",16)
		heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_titles.append(heading)
		_data.append(UI.text(self,Rect2(x+16,321,334,62),"",15,UI.SUB))
	_distance = UI.text(self,Rect2(268,424,741,26),"",17,UI.TEXT)
	_summary = UI.text(self,Rect2(268,457,741,25),"",15,UI.SUB)
	UI.button(self,"UsePorts",Rect2(796,508,214,41),"Use these collars",_choose,true)
	_notice = UI.text(self,Rect2(268,508,497,41),"",15,UI.SUB)


func open() -> void:
	var pair = panel.pair
	# The receiver can cross a sphere boundary before the chaser.
	var receiver := Pair.Frames.receiver(pair.primary, pair.target)
	var targets := []
	for fitting in Pair.Ports.fittings(pair.target):
		targets.append(Pair.Ports.face(receiver, fitting))
	_rows = [Pair.ports(pair.primary), targets]
	var s: Dictionary = panel.reading
	_target.text = "Receiving flight follows a prescribed orbit." if s.prescribed else "Both vehicles respond to the docking impulse."
	for i in 2:
		var port: Dictionary = s.a if not i else s.b
		_index[i] = maxi(0,_rows[i].find_custom(func(row):return row.id==port.id))
		var owner_name: String = s.primary_name if not i else s.target_name
		_names[i].text = ("Chaser" if not i else "Target")+"    /    "+owner_name
		_names[i].tooltip_text = owner_name
		for direction in ["Previous","Next"]:
			get_node(("Chaser" if not i else "Target")+direction).disabled = _rows[i].size()<2
	$UsePorts.disabled = s.locked
	_notice.text = "Release before changing collars." if s.locked else "Changing the pair returns guidance to manual."
	_refresh()
	show()


func _change(side: int, step: int) -> void:
	_index[side] = posmod(_index[side]+step,_rows[side].size())
	_refresh()


func _refresh() -> void:
	for i in 2:
		var face: Dictionary = _rows[i][_index[i]]
		_titles[i].text = "#%d   ·   %s"%[face.id,face.name]
		_data[i].text = "%d of %d     /     %s face     /     Ø %s\nRated axial load    %.2f kN"%[
			_index[i]+1,_rows[i].size(),face.side,Glass.length_text(2.0*face.radius_m),face.axial_n*0.001]
	var v := Pair.Ports.relative(_rows[0][_index[0]],_rows[1][_index[1]])
	_distance.text = "Range    %s       /       Closure    %+.3f m/s       /       Axis error    %.2f°"%[
		Glass.length_text(v.distance_m),v.closure_mps,v.alignment_deg]
	_summary.text = "Capture radius    %s       /       Pair axial rating    %.2f kN"%[
		Glass.length_text(v.capture_m),v.axial_n*0.001]


func _choose() -> void:
	hide()
	panel.request("ports",{"primary_port":_rows[0][_index[0]].id,"target_port":_rows[1][_index[1]].id})
