class_name DestroyerRobot
extends Enemy
## Petit robot envoyé par le Destructeur d'univers (v2 : `destroyer_robot.gd`) :
## garde ses distances et lance des boules de métal. Pas d'entrée dans
## `EnemyStats.DEFS` (il apparaîtrait sinon dans les vagues ordinaires) : ses
## stats lui sont passées par le boss.
##
## Son modèle (`build_robot()`) sert aussi au Robot géant mutant, agrandi.

const RANGE := 230.0 * Units.PX
const THROW_INTERVAL := 2.2
const METAL := Color(0.62, 0.66, 0.72)
const STEEL := Color(0.36, 0.39, 0.45)
const STEEL_HI := Color(0.55, 0.59, 0.66)
const EYE := Color(1.0, 0.86, 0.12)

var ball_damage := 9.0
var _throw_cd := 1.2
var _arm: Node3D
var _wind := 0.0

func _build_body() -> void:
	var s := model_scale()
	height = 2.0 * s
	_body.scale = Vector3.ONE * s
	_arm = build_robot(self, _body)
	if type_id == "tower":
		var wall := skin(Color("263754"))
		var windows := Shapes.glow_mat(Color("ff9238"),2)
		Shapes.box(_body,Vector3(1.15,1.25,.78),Vector3(0,1.85,.13),wall)
		for row in 5:
			for col in 4:
				Shapes.box(_body,Vector3(.16,.09,.8),Vector3(col*.26-.39,1.55+row*.19,.13),windows)
		height = 2.5*s

## Caisse boulonnée sur deux jambes courtes, œil-visière jaune, antenne, bras
## lanceur à droite (renvoyé, pour l'animer). Mesures pour 2 m de haut.
static func build_robot(owner: Enemy, root: Node3D) -> Node3D:
	var steel := owner.skin(STEEL, 0.8, 0.4)
	var hi := owner.skin(STEEL_HI, 0.8, 0.35)
	var dark := Shapes.mat(Color(0.08, 0.08, 0.1))
	for side in [-1.0, 1.0]:
		var hip := Shapes.pivot(root, Vector3(0.28 * side, 0.6, 0))
		Shapes.box(hip, Vector3(0.24, 0.6, 0.3), Vector3(0, -0.3, 0), dark)
		Shapes.box(hip, Vector3(0.34, 0.14, 0.46), Vector3(0, -0.56, -0.06), hi)
		owner._legs.append(hip)
	Shapes.box(root, Vector3(1.0, 0.85, 0.8), Vector3(0, 1.05, 0), steel)
	Shapes.box(root, Vector3(1.05, 0.12, 0.85), Vector3(0, 1.5, 0), hi)
	Shapes.box(root, Vector3(0.72, 0.18, 0.06), Vector3(0, 1.2, -0.42), Shapes.glow_mat(EYE, 2.6))
	for k in 3:
		Shapes.box(root, Vector3(0.6, 0.04, 0.04), Vector3(0, 0.8 + k * 0.08, -0.41), dark)
	Shapes.cylinder(root, 0.03, 0.5, Vector3(0.2, 1.8, 0), dark, 5)
	Shapes.sphere(root, 0.07, Vector3(0.2, 2.06, 0), Shapes.glow_mat(Color(1, 0.2, 0.15), 3.0), 6)
	Shapes.box(root, Vector3(0.18, 0.55, 0.2), Vector3(-0.6, 1.0, 0), hi)
	var arm := Shapes.pivot(root, Vector3(0.62, 1.25, 0))
	Shapes.box(arm, Vector3(0.2, 0.2, 0.6), Vector3(0, 0, -0.25), hi)
	Shapes.sphere(arm, 0.14, Vector3(0, 0, -0.6), Shapes.mat(METAL, 0.9, 0.3), 8)
	return arm

func _behaviour(delta: float) -> void:
	var dist := distance_to_mech()
	if dist > RANGE or not sees_mech():
		_chase(delta)
	elif dist < RANGE * 0.6:
		_chase(delta, -0.6)
	else:
		_hold(delta)
	_wind = maxf(0.0, _wind - delta * 4.0)
	_throw_cd -= delta
	if _throw_cd <= 0.0 and dist <= RANGE * 1.2 and sees_mech():
		_throw_cd = THROW_INTERVAL * randf_range(0.85, 1.15)
		_wind = 1.0
		shoot(220.0, ball_damage, 7.0, METAL, "ball")

func _animate(delta: float) -> void:
	super(delta)
	if _arm != null:
		_arm.rotation.x = _wind * 1.5
