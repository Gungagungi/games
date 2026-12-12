class_name GiantKnight
extends Boss
## Chevalier Géant (vague 5, v2 : `giant_knight.gd`) : garde le corps-à-corps,
## alterne coup d'estoc annoncé au sol et charge frontale.

const SLAM_INTERVAL := 3.4
const SLAM_RADIUS := 130.0
const CHARGE_INTERVAL := 5.0
const CHARGE_DISTANCE := 220.0 * Units.PX

var _slam_cd := 1.6
var _charge_cd := CHARGE_INTERVAL
var _sword: Node3D
var _swing := 0.0

func configure_boss(tier: int) -> void:
	super(tier)
	type_id = "giant_knight"
	display_name = "Chevalier Géant"
	radius = 50.0 * PX
	color = Color(0.55, 0.58, 0.65)
	bar_color = Color(0.75, 0.78, 0.9)

## Armure de plates, heaume à fente et panache, bouclier et épée.
func _build_body() -> void:
	height = 7.6
	var steel := skin(color, 0.85, 0.3)
	var dark := skin(color.darkened(0.55), 0.7, 0.5)
	var cloth := skin(Color(0.45, 0.1, 0.12), 0.0, 1.0)
	var gold := skin(Color(0.85, 0.7, 0.3), 0.9, 0.3)
	for side in [-1.0, 1.0]:
		var hip := Shapes.pivot(_body, Vector3(0.75 * side, 3.3, 0))
		Shapes.box(hip, Vector3(0.9, 1.8, 0.95), Vector3(0, -0.9, 0), steel)
		Shapes.box(hip, Vector3(0.95, 0.5, 1.05), Vector3(0, -1.85, -0.05), dark)
		Shapes.box(hip, Vector3(0.8, 1.3, 0.85), Vector3(0, -2.6, 0), steel)
		Shapes.box(hip, Vector3(0.95, 0.35, 1.4), Vector3(0, -3.15, -0.2), dark)
		_legs.append(hip)
	Shapes.box(_body, Vector3(2.4, 0.9, 1.4), Vector3(0, 3.4, 0), cloth)
	Shapes.box(_body, Vector3(2.6, 2.4, 1.6), Vector3(0, 4.9, 0), steel)
	Shapes.box(_body, Vector3(0.4, 1.8, 0.1), Vector3(0, 4.9, -0.82), gold)
	Shapes.box(_body, Vector3(1.6, 0.4, 0.1), Vector3(0, 5.3, -0.82), gold)
	for side in [-1.0, 1.0]:
		Shapes.sphere(_body, 0.85, Vector3(1.65 * side, 5.9, 0), steel, 10)
	Shapes.box(_body, Vector3(1.2, 1.4, 1.3), Vector3(0, 6.75, -0.05), steel)
	Shapes.box(_body, Vector3(1.0, 0.12, 0.1), Vector3(0, 6.85, -0.72), Shapes.glow_mat(Color(1.0, 0.6, 0.3), 2.0))
	Shapes.box(_body, Vector3(0.2, 0.9, 1.6), Vector3(0, 7.7, 0.1), cloth)  # panache
	# Bouclier à gauche.
	var shield := Shapes.box(_body, Vector3(0.25, 2.8, 2.0), Vector3(-2.0, 4.2, -0.7), dark)
	shield.rotation.y = 0.4
	Shapes.box(shield, Vector3(0.1, 1.6, 0.4), Vector3(-0.15, 0, 0), gold)
	# Épée à droite, en pivot pour l'estoc.
	_sword = Shapes.pivot(_body, Vector3(2.0, 4.4, -0.4))
	Shapes.box(_sword, Vector3(0.45, 0.45, 0.6), Vector3.ZERO, dark)
	Shapes.box(_sword, Vector3(1.2, 0.2, 0.2), Vector3(0, 0, -0.4), gold)
	Shapes.box(_sword, Vector3(0.25, 0.08, 4.6), Vector3(0, 0, -2.8), Shapes.mat(Color(0.85, 0.88, 0.95), 0.95, 0.15))

func _behaviour(delta: float) -> void:
	_keep_range(delta, 140.0)
	_swing = maxf(0.0, _swing - delta * 2.5)
	_slam_cd -= delta
	if _slam_cd <= 0.0:
		_slam_cd = SLAM_INTERVAL
		_swing = 1.0
		_telegraph_strike(mech_flat(), SLAM_RADIUS, hit_damage(), 0.6, Color(0.8, 0.8, 0.9), 12.0)
	_charge_cd -= delta
	if _charge_cd <= 0.0:
		_charge_cd = CHARGE_INTERVAL
		_charge()

func _charge() -> void:
	var origin := flat()
	var dir := (mech_flat() - flat()).normalized()
	var to := flat() + dir * CHARGE_DISTANCE
	position = Vector3(to.x, position.y, to.y)
	_clamp_inside()
	_charge_impact(origin)
	Shapes.burst(get_parent(), position + Vector3(0, 0.5, 0), Color(0.6, 0.55, 0.45), 20, 8.0, 0.3)
	EventBus.screen_shake_requested.emit(0.8)
	if distance_to_mech() <= radius + 30.0 * PX + Mech.RADIUS:
		mech.take_damage(hit_damage() * 1.2)

func _animate(delta: float) -> void:
	super(delta)
	if _sword != null:
		_sword.rotation.x = -_swing * 1.4
