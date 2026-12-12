extends Node3D
## Le repère suit l'avenue. +Z va du mécha au Destructeur.
var clock := 0.0
var mech: Mech
var boss: DestroyerBoss
var camera: CameraRig
var beam: MeshInstance3D
var gem: Node3D
var hatch: Node3D
var pilot: Node3D
var arm: Node3D
var glove: Node3D
var chest: Node3D
var knees: Array[Node3D] = []
var flash := ColorRect.new()
var gold := Shapes.glow_mat(Color("ffd21a"),2.4)
var black := Shapes.mat(Color("171e2b"),0.72,0.28)
var steel := Shapes.mat(Color("495a72"),0.7,0.32)
var cyan := Shapes.glow_mat(Color("38ceff"),2.1)

func begin(player: Mech, enemy: DestroyerBoss, cam: CameraRig) -> void:
	mech = player
	boss = enemy
	camera = cam
	mech.show()
	mech.position = position
	mech.aim_yaw = rotation.y + PI
	mech.legs.rotation.y = mech.aim_yaw
	mech.torso.rotation.y = mech.aim_yaw
	mech._animate(0.0,0.0)
	# Le jeu anime normalement les jambes en bloc. Ici chaque tibia
	# pivote sous son genou pour prendre appui sur la chaussée.
	for hip in mech._leg_pivots:
		var knee := Shapes.pivot(hip,Vector3.DOWN*0.85)
		for piece in hip.get_children():
			if piece is MeshInstance3D and piece.position.y < -0.9:
				piece.reparent(knee,true)
			elif piece is MeshInstance3D and piece.mesh is ArrayMesh and piece.material_override != null and piece.material_override.vertex_color_use_as_albedo:
				piece.hide()
		knees.append(knee)
	mech._shield_bubble.hide()
	mech._burn_fx.hide()
	boss.global_position = to_global(Vector3(0,0,12))
	boss.rotation.y = rotation.y
	boss._body.position = Vector3.ZERO
	beam = Shapes.cylinder(self,0.22,1,Vector3.ZERO,gold,16)
	beam.hide()
	gem = Shapes.pivot(self,Vector3.ZERO)
	Shapes.cylinder(gem,0.21,0.26,Vector3.UP*0.13,gold,7,0.09)
	Shapes.cylinder(gem,0.005,0.24,Vector3.DOWN*0.12,gold,7,0.21)
	gem.hide()
	hatch = Shapes.pivot(mech.torso,Vector3(0,1.02,-1.03))
	Shapes.box(hatch,Vector3(1.42,1.24,0.18),Vector3(0,-0.62,0),steel)
	Shapes.box(hatch,Vector3(1.27,1.06,0.1),Vector3(0,-0.62,-0.11),black)
	Shapes.box(hatch,Vector3(1.11,0.15,0.1),Vector3(0,-0.39,-0.17),cyan)
	_build_pilot()
	var layer := CanvasLayer.new()
	layer.layer = 45
	add_child(layer)
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.color = Color.TRANSPARENT
	layer.add_child(flash)
	AudioManager.sfx("titan_charge")
	advance(0.0)

func _build_pilot() -> void:
	pilot = Shapes.pivot(self,Vector3.ZERO)
	pilot.hide()
	chest = Shapes.pivot(pilot,Vector3.UP*0.72)
	# Coque de métal noir articulée, sans vêtement.
	Shapes.cylinder(pilot,0.157,0.44,Vector3.UP*0.93,black,12,0.26)
	Shapes.sphere(pilot,0.168,Vector3.UP*1.36,black,16)
	Shapes.cylinder(pilot,0.072,0.15,Vector3.UP*1.18,steel)
	Shapes.box(pilot,Vector3(0.27,0.052,0.09),Vector3(0,1.37,0.13),cyan)
	Shapes.box(pilot,Vector3(0.11,0.11,0.03),Vector3(0,1.03,0.237),gold).rotation.z=PI/4
	for k in 3:
		Shapes.cylinder(pilot,0.17+k*0.014,0.04,Vector3.UP*(0.78+k*0.066),steel)
	for s in [-1,1]:
		var hip := Shapes.pivot(pilot,Vector3(s*0.11,0.72,0))
		Shapes.cylinder(hip,0.087,0.32,Vector3.DOWN*0.16,black,10,0.104)
		Shapes.sphere(hip,0.091,Vector3.DOWN*0.32,steel)
		Shapes.cylinder(hip,0.067,0.29,Vector3.DOWN*0.51,black,10,0.086)
		Shapes.box(hip,Vector3(0.17,0.12,0.26),Vector3(0,-0.66,0.04),black)
		var shoulder := Shapes.pivot(pilot,Vector3(s*0.26,1.08,0))
		Shapes.sphere(shoulder,0.097,Vector3.ZERO,steel)
		Shapes.cylinder(shoulder,0.061,0.29,Vector3.DOWN*0.155,black,10,0.08)
		Shapes.sphere(shoulder,0.068,Vector3.DOWN*0.30,steel)
		Shapes.cylinder(shoulder,0.063,0.25,Vector3.DOWN*0.45,black,10,0.079)
		var hand := Shapes.pivot(shoulder,Vector3.DOWN*0.63)
		Shapes.box(hand,Vector3(0.15,0.16,0.15),Vector3.ZERO,black)
		for k in 4:
			Shapes.box(hand,Vector3(0.029,0.085,0.05),Vector3(k*0.036-0.054,-0.07,0.064),steel)
		shoulder.reparent(chest,true)
		if s==1:
			arm = shoulder
			glove = hand
	for piece in pilot.get_children():
		if piece is MeshInstance3D:
			piece.reparent(chest,true)
	var fill := OmniLight3D.new()
	fill.position = Vector3(1,2.4,11.5)
	fill.light_color = Color("99dcff")
	fill.light_energy = 4
	fill.omni_range = 4
	add_child(fill)

func _shot(eye: Vector3, focus: Vector3) -> void:
	camera.global_position = to_global(eye)
	camera.look_at(to_global(focus))

func advance(dt: float) -> bool:
	var before := clock
	clock += dt
	var t := clock
	if t < 2.45:
		var origin := to_local(mech._muzzles[0].global_position)
		var core := to_local(boss.anchor_point(DestroyerBoss.CORE))
		var ray := (core-origin)*smoothstep(0.82,1.16,t)
		if t > 0.82:
			beam.show()
			beam.transform = Transform3D(Basis(Quaternion(Vector3.UP,ray.normalized()))*Basis.from_scale(
				Vector3(1,ray.length(),1)),origin+ray*0.5)
		for mat in boss._mats:
			mat.emission = Color("ffb01c")*smoothstep(1.16,2.45,t)*2.1
		_shot(Vector3(-2.2,3.8,-4.7+t*1.2),Vector3(0,4.0,9))
		return false
	if before < 2.45:
		beam.hide()
		Blast.spawn(self,Vector2(0,12),6.5,Color("ffba25"))
		boss.finish()
		gem.show()
	var walk := smoothstep(3.55,5.75,t)
	mech.global_position = to_global(Vector3(0,0,8.35*walk))
	var kneel := smoothstep(5.75,6.85,t)
	var stride := sin(walk*PI*8)*sin(PI*walk)*0.43
	mech._leg_pivots[0].rotation.x = stride+kneel*1.45
	mech._leg_pivots[1].rotation.x = -stride+kneel*0.36
	knees[0].rotation.x = -1.45*kneel
	knees[1].rotation.x = -1.84*kneel
	mech.legs.position.y = -0.75*kneel
	mech.torso.position.y = 2.0-0.75*kneel
	hatch.rotation.x = 1.94*smoothstep(6.88,7.88,t)
	if before<6.88 and t>=6.88:
		AudioManager.sfx("shade_phase")
	var drop := clampf((t-2.45)/1.28,0,1)
	var bounce := maxf(t-3.73,0)
	var floor_point := Vector3(0.26,0.25,10.83)
	gem.position = Vector3(0,5,10.95).lerp(floor_point,drop)+Vector3.UP*(
		4.75*drop*(1-drop)+0.19*absf(sin(bounce*9))*maxf(0,1-bounce*1.7))
	gem.rotation.y = t*2.7
	if t<5.55:
		_shot(Vector3(2.1,3.6,1+walk*4),gem.position.lerp(Vector3(0,2,11),0.46))
	else:
		var exit_time := smoothstep(7.86,9.12,t)
		var bend := smoothstep(9.25,10.2,t)-smoothstep(10.47,11.38,t)
		pilot.visible = t>=7.68 and t<12.36
		pilot.position = Vector3(0,0.81*(1-exit_time)-0.02*bend,9.53+0.69*exit_time)
		chest.rotation.x = bend*0.85
		arm.rotation.x = -1.36*bend-2.32*smoothstep(10.35,11.48,t)
		if t >= 10.1:
			gem.position = floor_point.lerp(to_local(glove.global_position)+Vector3.UP*0.12,smoothstep(10.1,10.38,t))
		var zoom := smoothstep(7.38,9.24,t)
		_shot(Vector3(1.56,1.84,13.3).lerp(Vector3(1.18,1.28,12.12),zoom),
			Vector3(0,1.36,9.1).lerp(Vector3(0,0.87,10.34),zoom))
	if before<11.94 and t>=11.94:
		AudioManager.sfx("titan_ultimate",-4)
	flash.color = Color(1,0.89,0.11,smoothstep(11.94,12.33,t)*(1-smoothstep(12.54,13.28,t)))
	if t>=12.36:
		gem.hide()
	return t>=13.3
