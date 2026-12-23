extends Node3D
## Même pilote dans la cinématique et à pied. Le visage regarde vers +Z.
var chest: Node3D
var arm: Node3D
var glove: Node3D
var gold := Shapes.glow_mat(Color("ffd21a"),2.4)
var black := Shapes.mat(Color("171e2b"),0.72,0.28)
var steel := Shapes.mat(Color("495a72"),0.7,0.32)
var cyan := Shapes.glow_mat(Color("38ceff"),2.1)

func _ready() -> void:
	chest = Shapes.pivot(self,Vector3.UP*0.72)
	# Coque de métal noir articulée, sans vêtement.
	Shapes.cylinder(self,0.157,0.44,Vector3.UP*0.93,black,12,0.26)
	Shapes.sphere(self,0.168,Vector3.UP*1.36,black,16)
	Shapes.cylinder(self,0.072,0.15,Vector3.UP*1.18,steel)
	Shapes.box(self,Vector3(0.27,0.052,0.09),Vector3(0,1.37,0.13),cyan)
	Shapes.box(self,Vector3(0.11,0.11,0.03),Vector3(0,1.03,0.237),gold).rotation.z=PI/4
	for k in 3:
		Shapes.cylinder(self,0.17+k*0.014,0.04,Vector3.UP*(0.78+k*0.066),steel)
	for s in [-1,1]:
		var hip := Shapes.pivot(self,Vector3(s*0.11,0.72,0))
		hip.name = "Left" if s < 0 else "Right"
		Shapes.cylinder(hip,0.087,0.32,Vector3.DOWN*0.16,black,10,0.104)
		Shapes.sphere(hip,0.091,Vector3.DOWN*0.32,steel)
		Shapes.cylinder(hip,0.067,0.29,Vector3.DOWN*0.51,black,10,0.086)
		Shapes.box(hip,Vector3(0.17,0.12,0.26),Vector3(0,-0.66,0.04),black)
		var shoulder := Shapes.pivot(self,Vector3(s*0.26,1.08,0))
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
	for piece in get_children():
		if piece is MeshInstance3D:
			piece.reparent(chest,true)

func equip_laser() -> Node3D:
	arm.rotation.x = -PI/2
	var gun := Shapes.pivot(glove,Vector3.ZERO)
	gun.rotation.x = PI/2
	Shapes.box(gun,Vector3(.09,.23,.1),Vector3(0,.02,0),black)
	Shapes.box(gun,Vector3(.13,.13,.4),Vector3(0,.14,.12),steel)
	Shapes.box(gun,Vector3(.14,.035,.28),Vector3(0,.15,.13),cyan)
	Shapes.box(gun,Vector3(.11,.11,.14),Vector3(0,.14,.36),black)
	var muzzle := Shapes.pivot(gun,Vector3(0,.14,.44))
	Shapes.box(muzzle,Vector3(.075,.075,.035),Vector3.ZERO,cyan)
	return muzzle
