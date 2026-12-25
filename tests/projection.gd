extends SceneTree
## Analytic references are independent of the drawing and of rendering speed.

const Coast = preload("res://core/projection/coast.gd")
const F = preload("res://core/rigid/frame.gd")
const Orbit = preload("res://core/rigid/orbit.gd")
const MU := 2.4e13
const R := 1600000.0
const INNER := 1800000.0
const OUTER := 2400000.0
var checks := 0
var failures := 0


func check(id: String, actual: Variant, expected: Variant, tolerance := 0.0) -> void:
	var ok: bool = actual == expected
	if tolerance > 0.0:
		ok = is_finite(actual) and absf(actual-expected) <= tolerance
	checks += 1
	failures += int(not ok)
	print("CASE ",JSON.stringify({"id":"PROJ."+id,"ok":ok,"actual":actual,
		"expected":expected,"tolerance":tolerance}))


func source(radius: float, radial: float, tangent: float, options := {}) -> Dictionary:
	return {"position_m":[0.0,radius,0.0],"velocity_mps":[0.0,radial,-tangent],
		"environment":Orbit.environment(options),"tick":0,"hz":120,"elapsed_s":0.0,"phase":"coast"}


func offset(a: Array, b: Array) -> float:
	return F.norm(F.add(a,b,-1.0))


func first_freight() -> void:
	var coast := Coast.new()
	var a := 0.5*(INNER+OUTER)
	var v := sqrt(MU*(2.0/INNER - 1.0/a))
	var design := source(INNER,0.0,v)
	var backup := design.duplicate(true)
	check("ellipse.read",coast.read(design),true)
	check("ellipse.kind",coast.kind,"Ellipse")
	check("ellipse.e",coast.eccentricity,1.0/7.0,1e-14)
	check("ellipse.ap",coast.apo_m,OUTER-R,1e-7)
	check("ellipse.pe",coast.peri_m,INNER-R,1e-7)
	check("ellipse.inclination",coast.inclination_deg,0.0,1e-8)
	var half := PI*sqrt(a*a*a/MU)
	check("ellipse.ap_eta",coast.events.AP.time_s,1951.520842,0.000001)
	check("ellipse.period",coast.period_s,2.0*half,1e-9)
	var far := coast.at(half)
	check("ellipse.ap_position",offset(far.position_m,[0.0,-OUTER,0.0]),0.0,1e-6)
	check("ellipse.ap_speed",far.speed_mps,sqrt(MU*(2.0/OUTER - 1.0/a)),1e-8)
	check("ellipse.insert",sqrt(MU/OUTER)-far.speed_mps,234.577441,0.000001)
	check("ellipse.longitude",absf(far.lon_rad),PI,1e-12)
	check("ellipse.no_contact",coast.events.has("CONTACT"),false)
	var track := coast.curve(161)
	check("ellipse.count",track.size(),162)
	check("ellipse.closed",offset(track.back().position_m,design.position_m),0.0,1e-5)
	check("ellipse.immutable",design,backup)
	design.position_m[1] = R
	check("ellipse.independent",coast.at(0.0).position_m[1],INNER)
	var rewind := coast.at(-half)
	check("ellipse.reverse",offset(far.position_m,rewind.position_m),0.0,1e-5)


func circular() -> void:
	var v := sqrt(MU/INNER)
	var rate := v/INNER
	var coast := Coast.new()
	var env := {"rotation_rps":[-rate,0.0,0.0]}
	check("circle.read",coast.read(source(INNER,0.0,v,env)),true)
	check("circle.kind",coast.kind,"Circular")
	check("circle.unique_apsides",coast.events.size(),0)
	check("circle.radius",coast.at(coast.period_s*0.69).altitude_m,INNER-R,1e-7)
	check("circle.stationary",coast.at(coast.period_s*0.742).lon_rad,0.0,1e-12)
	var pole := source(INNER,0.0,v)
	pole.velocity_mps = [-v,0.0,0.0]
	coast.read(pole)
	check("polar.inclination",coast.inclination_deg,90.0,1e-10)
	check("polar.north",coast.at(coast.period_s*0.25).lat_rad,PI/2,1e-12)
	coast.read(source(INNER,0.0,-v))
	check("retrograde.inclination",coast.inclination_deg,180.0,1e-10)
	check("retrograde.longitude",coast.at(coast.period_s/4.0).lon_rad,-PI/2,1e-12)


func impact() -> void:
	var coast := Coast.new()
	check("impact.read",coast.read(source(INNER,-340.0,1820.0)),true)
	check("impact.entry",coast.events.has("ENTRY"),true)
	check("impact.entry_h",coast.events.ENTRY.altitude_m,80000.0,1e-6)
	check("impact.first",coast.events.ENTRY.time_s<coast.events.CONTACT.time_s,true)
	check("impact.contact",coast.at(coast.span_s).altitude_m,0.0,1e-6)
	check("impact.no_future_peri",coast.events.has("PE"),false)
	check("impact.no_future_apo",coast.events.has("AP"),false)
	check("impact.truncate",coast.curve(32,coast.span_s*2).back().time_s,coast.span_s,1e-7)
	var hop := source(R+100.0,1550.0,0.0)
	check("radial.read",coast.read(hop),true)
	check("radial.inclination",coast.inclination_deg,null)
	check("radial.ascending",coast.events.EXIT.time_s < coast.events.AP.time_s,true)
	check("radial.inbound",coast.events.AP.time_s < coast.events.ENTRY.time_s,true)
	check("radial.energy",coast.events.AP.altitude_m,1.0/(1.0/(R+100.0)-1550.0*1550.0/(2.0*MU))-R,1e-6)
	check("radial.turn",coast.events.AP.speed_mps,0.0,1e-8)
	check("radial.land",coast.events.CONTACT.altitude_m,0.0,1e-6)
	coast.read(source(INNER,0.0,0.0))
	var fall := sqrt(INNER**3/(2*MU))*(acos(sqrt(R/INNER)) + sqrt(R/INNER*(1-R/INNER)))
	check("radial.fall",coast.span_s,fall,1e-9)
	var parked := source(R+2.5,0.0,0.0)
	parked.phase = "runway"
	coast.read(parked)
	check("parked.kind",coast.kind,"Grounded")
	check("parked.no_fake_arc",coast.curve(37).size(),1)
	check("parked.events",coast.events.size(),0)


func escape() -> void:
	var coast := Coast.new()
	var parabolic := sqrt(2.0*MU/INNER)
	check("parabola.read",coast.read(source(INNER,0.0,parabolic)),true)
	check("parabola.kind",coast.kind,"Parabola")
	check("parabola.no_apo",coast.apo_m,null)
	check("parabola.no_period",coast.period_s,null)
	var barker := sqrt(2.0*INNER**3/MU)*(1.0+1.0/3.0)
	var quarter := coast.at(barker)
	check("parabola.barker",offset(quarter.position_m,[0.0,0.0,-INNER*2.0]),0.0,1e-6)
	check("parabola.outbound",coast.events.has("AP"),false)
	check("parabola.extend",coast.curve(48,barker*3.0).back().time_s,barker*3.0,1e-6)
	for i in 3:
		var factor: float = [1.0-1e-10,1.0+1e-10,1.37][i]
		var start := source(INNER,0.0,parabolic*factor)
		coast.read(start)
		var sampled := coast.at(923.25)
		var reference := Orbit.arc(start.position_m,start.velocity_mps,start.environment,120,110790)
		check("limit.%d.p"%i,offset(sampled.position_m,reference[1]),0.0,1e-5)
		check("limit.%d.v"%i,offset(sampled.velocity_mps,reference[2]),0.0,1e-7)
	check("open.kind",coast.kind,"Hyperbola")
	check("open.no_apo",coast.events.has("AP"),false)
	check("open.no_fake_return",coast.period_s,null)
	coast.read(source(INNER,-840.0,1.3*parabolic))
	check("open.approach",coast.events.PE.time_s > 0.0,true)
	check("open.pe_altitude",coast.events.PE.altitude_m,coast.peri_m,1e-6)
	coast.read(source(INNER,-7200.0,0.0))
	check("open.radial",coast.events.CONTACT.altitude_m,0.0,1e-5)
	coast.read(source(INNER,0.0,127.0,{"mu":0.0}))
	check("linear.kind",coast.kind,"Linear")
	check("linear.sample",coast.at(100.0).position_m,[0.0,INNER,-12700.0])
	check("linear.period",coast.period_s,null)
	coast.read(source(INNER,-100.0,0.0,{"mu":0.0}))
	check("linear.contact",coast.span_s,2000.0,1e-10)


func edge_cases() -> void:
	var coast := Coast.new()
	var v := sqrt(MU/INNER)
	var slow_e := source(INNER,1e-8*v,v*(1.0+1e-8))
	coast.read(slow_e)
	var expected := Orbit.ellipse(slow_e.position_m,slow_e.velocity_mps,MU,1.0)
	check("ellipse.low_e",offset(coast.at(1.0).position_m,expected[0]),0.0,1e-6)
	coast.read(source(R,-300.0,1300.0))
	check("surface.inbound",coast.span_s,0.0,1e-10)
	coast.read(source(1.02*R,-90.0,0.0,{"surface":false}))
	check("singularity.events",not coast.events.has("PE"),true)
	coast.read(source(R+100.0,1270.0,1.2))
	check("surface.beyond",coast.at(coast.span_s+1.0),{})
	var samples := coast.curve(30)
	var previous := -1.0
	for point in samples:
		if point.time_s<=previous:
			previous = -1.0
			break
		previous = point.time_s
	check("surface.increasing",previous,coast.span_s)
	check("invalid.empty",coast.read({}),false)
	check("invalid.no_old_data",coast.curve(47),[])


func coverage() -> void:
	var coast := Coast.new()
	var v := sqrt(MU/INNER)
	var origin := source(INNER,0.0,v,{"rotation_rps":[-0.00015,0.0,0.0]})
	origin.tick = 240000
	coast.read(origin)
	check("spin.origin",coast.initial.lon_rad,-0.3,1e-12)
	var eta: float = coast.period_s * 0.125
	check("spin.future",coast.at(eta).lon_rad,TAU*0.125-0.3-0.00015*eta,1e-12)
	var round_trip := coast.at(coast.period_s*8.125)
	check("cycle.position",offset(round_trip.position_m,coast.at(eta).position_m),0.0,1e-6)
	check("cycle.longitude",absf(round_trip.lon_rad-coast.at(eta).lon_rad)>0.1,true)
	var retro := source(INNER,0.0,v,{"rotation_rps":[0.0,-0.25,0.0],"mu":0.0})
	retro.tick = 1200
	coast.read(retro)
	var fixed := F.rotate(F.spin(F.IDENTITY,retro.environment.rotation_rps,-15.0),[0.0,INNER,-5.0*v])
	check("tilt.latitude",coast.at(5.0).lat_rad,asin(-fixed[0]/F.norm(fixed)),1e-12)
	check("tilt.longitude",coast.at(5.0).lon_rad,atan2(-fixed[2],fixed[1]),1e-12)
	var shell := source(R+80000.0,-160.0,1850.0)
	coast.read(shell)
	check("shell.in",coast.events.get("ENTRY",{}).get("time_s",INF),0.0,1e-10)
	coast.read(source(R+80000.0,1550.0,-980.0))
	check("shell.out",coast.events.get("EXIT",{}).get("time_s",INF),0.0,1e-10)
	coast.read(source(INNER,-140.0,1800.0,{"density_kg_m3":0.0}))
	check("vacuum.no_entry",coast.events.has("ENTRY"),false)
	coast.read(source(R,0.0,sqrt(MU/R)))
	check("surface.circular",coast.span_s,0.0)
	coast.read(source(INNER,0.0,v))
	check("early.turns",coast.curve(5,2.5*coast.period_s).back().time_s,coast.period_s*2.5,1e-9)
	check("epoch.invalid",coast.read({"position_m":[1,2,3],"velocity_mps":[1,2,3],
		"environment":{},"elapsed_s":INF}),false)


func _initialize() -> void:
	first_freight()
	circular()
	impact()
	escape()
	edge_cases()
	coverage()
	check("run.complete",checks,88)
	print("DONE ",checks)
	quit(1 if failures else 0)
