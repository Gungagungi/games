extends Enemy

var landing: Vector3
var launch: Vector3
var flight := 0.0
var arms: Array[Node3D] = []
var punch := 0.0
var laser: MeshInstance3D
var reload_time := randf_range(1.0, 3.0)
var target: Vector3

func _build_body() -> void:
	height = 2.45
	launch = position
	look_at(Vector3(landing.x, position.y, landing.z))
	var gold := type_id == "gold_robot"
	var plate := Shapes.glow_mat(Color("ffce09"), 1.65) if gold else skin(Color("92acc9"), .65, .35)
	var joint := skin(Color("192338"), .6)
	var light := Shapes.glow_mat(Color("fff693") if gold else Color("ff3449"), 3)
	Shapes.box(_body, Vector3(.53,.63,.36), Vector3.UP*1.35, joint)
	Shapes.box(_body, Vector3(.86,.47,.48), Vector3.UP*1.72, plate)
	Shapes.box(_body, Vector3(.44,.4,.43), Vector3.UP*2.19, plate)
	Shapes.box(_body, Vector3(.47,.16,.46), Vector3.UP*2.2, joint)
	Shapes.box(_body, Vector3(.36,.07,.05), Vector3(0,2.2,-.24), light)
	Shapes.sphere(_body,.13,Vector3(0,1.74,-.23),light)
	for side in [-1,1]:
		var hip := Shapes.pivot(_body,Vector3(.22*side,1.1,0))
		_legs.append(hip)
		Shapes.box(hip,Vector3(.26,.97,.28),Vector3.DOWN*.49,joint)
		Shapes.box(hip,Vector3(.31,.43,.34),Vector3(0,-.77,-.03),plate)
		Shapes.box(hip,Vector3(.33,.17,.5),Vector3(0,-1,-.09),joint)
		var arm := Shapes.pivot(_body,Vector3(.57*side,1.8,0))
		arms.append(arm)
		Shapes.box(arm,Vector3(.32,.33,.41),Vector3.ZERO,plate)
		Shapes.box(arm,Vector3(.21,.72,.24),Vector3.DOWN*.39,joint)
		Shapes.box(arm,Vector3(.31,.4,.34),Vector3(0,-.66,-.08),plate)
		Shapes.box(arm,Vector3(.29,.26,.31),Vector3(0,-.94,-.15),joint)
	laser = Shapes.unit_box(self, Shapes.glow_mat(Color("ff2044"), 3))
	laser.top_level = true
	laser.hide()

func _behaviour(delta: float) -> void:
	if flight < 1:
		flight = minf(1, flight + delta)
		position = launch.lerp(landing, minf(1, flight * 2))
		position.y = launch.y * (1 - flight * flight)
		return
	laser.hide()
	if distance_to_mech() < 2.2:
		_hold(delta)
	else:
		_chase(delta)
	reload_time -= delta
	if reload_time > .5:
		return
	var origin := to_global(Vector3(0,1.74,-.34))
	if distance_to_mech() < 3 or distance_to_mech() > 19 or not sees_mech():
		reload_time = .6
		return
	if reload_time + delta > .5:
		target = mech.center()
	if Village.current.segment_hit(origin,target) != null:
		reload_time = .6
		return
	Shapes.stretch(laser,origin,target,.025 if reload_time > .14 else .14)
	if reload_time <= .14 and reload_time + delta > .14:
		if Geometry3D.get_closest_point_to_segment(mech.center(),origin,target).distance_to(mech.center()) < Mech.RADIUS:
			mech.take_damage(5)
	if reload_time <= 0:
		reload_time = randf_range(3.2,5.0)

func _deals_no_contact_damage() -> bool:
	return flight < 1 or not sees_mech()

func _on_contact() -> void:
	punch = 1

func _animate(delta: float) -> void:
	super(delta)
	punch = maxf(0,punch-delta*3)
	arms[0].rotation.x = -_legs[0].rotation.x*.6
	arms[1].rotation.x = lerpf(-_legs[1].rotation.x*.6,1.65,punch)
