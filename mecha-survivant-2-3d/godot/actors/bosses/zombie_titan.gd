class_name ZombieTitan
extends Boss
## Zombie Titan (vague 15, v2 : `zombie_titan.gd`) : colosse putréfié en trois
## phases. Coups au sol et invocations de zombies dès le début ; en phase 2,
## crachats empoisonnés, ponction de vie au contact et pluie de membres
## arrachés ; en phase 3, éructation à 360°.

const PHASE_HP: Array[float] = [900.0, 1300.0, 1700.0]
const SLAM_INTERVAL := 3.6
const SLAM_RADIUS := 170.0
const SUMMON_INTERVAL := 4.2
const POISON_INTERVAL := 2.4
const LIMB_RAIN_INTERVAL := 5.5
const LIMB_COUNT := 5
const BURST_INTERVAL := 4.0
const BILE := Color(0.55, 0.85, 0.3)
const MOUTH := Vector3(0, 6.0, -1.6)

var _slam_cd := SLAM_INTERVAL
var _summon_cd := 2.0
var _poison_cd := POISON_INTERVAL
var _drain_cd := 0.0
var _limb_cd := 3.0
var _burst_cd := BURST_INTERVAL
var _trunk: Node3D
var _big_arm: Node3D
var _slam := 0.0

func configure_boss(tier: int) -> void:
	super(tier)
	type_id = "zombie_titan"
	display_name = "Zombie Titan"
	radius = 60.0 * PX
	color = Color(0.38, 0.5, 0.32)
	bar_color = Color(0.55, 0.75, 0.35)
	phase_hp = PHASE_HP.duplicate()
	max_hp = phase_hp[0]
	hp = max_hp

## Le zombie de base, en colosse : voûté, ventre gonflé, côtes à nu, un bras
## démesuré qui frappe le sol.
func _build_body() -> void:
	height = 8.4
	var flesh := skin(color, 0.0, 0.85)
	var rot := skin(color.darkened(0.45), 0.0, 1.0)
	var bone := skin(Color(0.85, 0.82, 0.7), 0.0, 0.7)
	var eye := Shapes.glow_mat(Color(1.0, 0.85, 0.2), 3.0)
	for side in [-1.0, 1.0]:
		var hip := Shapes.pivot(_body, Vector3(0.95 * side, 3.4, 0))
		Shapes.box(hip, Vector3(1.1, 3.4, 1.2), Vector3(0, -1.7, 0), rot)
		_legs.append(hip)
	_trunk = Shapes.pivot(_body, Vector3(0, 3.4, 0))
	_trunk.rotation.x = -0.32
	var belly := Shapes.sphere(_trunk, 1.9, Vector3(0, 1.2, -0.3), flesh, 14)
	belly.scale = Vector3(1.1, 1.0, 1.0)
	Shapes.box(_trunk, Vector3(3.2, 2.6, 1.9), Vector3(0, 2.8, 0.1), rot)
	for i in 4:
		Shapes.box(_trunk, Vector3(1.8 - i * 0.15, 0.16, 0.1), Vector3(0, 2.2 + i * 0.45, -0.9), bone)
	Shapes.box(_trunk, Vector3(1.5, 1.5, 1.5), Vector3(0, 4.6, -0.4), flesh)
	Shapes.box(_trunk, Vector3(1.0, 0.4, 0.4), Vector3(0, 4.0, -1.1), Shapes.mat(Color(0.12, 0.05, 0.04)))
	Shapes.box(_trunk, Vector3(0.28, 0.22, 0.1), Vector3(-0.35, 4.8, -1.17), eye)
	Shapes.box(_trunk, Vector3(0.28, 0.22, 0.1), Vector3(0.35, 4.8, -1.17), eye)
	var small := Shapes.box(_trunk, Vector3(0.6, 0.6, 3.0), Vector3(-2.0, 3.0, -1.2), flesh)
	small.rotation.x = 0.3
	_big_arm = Shapes.pivot(_trunk, Vector3(2.2, 3.6, 0))
	Shapes.box(_big_arm, Vector3(1.2, 1.2, 4.2), Vector3(0, -0.3, -1.9), flesh)
	Shapes.sphere(_big_arm, 1.0, Vector3(0, -0.4, -4.2), rot, 10)
	if not GameState.smoke_test:
		var flies := Shapes.flames(_trunk, Vector3(0, 3.0, 0), 2.0, 10, Color(0.3, 0.35, 0.2))
		flies.gravity = Vector3.ZERO

func _behaviour(delta: float) -> void:
	_keep_range(delta, 200.0)
	_slam = maxf(0.0, _slam - delta * 1.8)
	_slam_cd -= delta
	if _slam_cd <= 0.0:
		_slam_cd = SLAM_INTERVAL
		_slam = 1.0
		_telegraph_strike(mech_flat(), SLAM_RADIUS, hit_damage() * 0.85, 0.85, Color(0.5, 0.7, 0.3), 15.0)
	_summon_cd -= delta
	if _summon_cd <= 0.0:
		_summon_cd = SUMMON_INTERVAL
		_summon("zombie", 3, 10)
	if phase >= 1:
		_poison_cd -= delta
		if _poison_cd <= 0.0:
			_poison_cd = POISON_INTERVAL
			_shoot_dir((mech_flat() - flat()).normalized(), 240.0, hit_damage() * 0.4, 9.0, BILE, "orb", MOUTH)
		_lifedrain(delta)
		_limb_cd -= delta
		if _limb_cd <= 0.0:
			_limb_cd = LIMB_RAIN_INTERVAL
			_limb_rain()
	if phase >= 2:
		_burst_cd -= delta
		if _burst_cd <= 0.0:
			_burst_cd = BURST_INTERVAL
			_vomit_burst()

func _limb_rain() -> void:
	for i in LIMB_COUNT:
		_telegraph_strike(_random_near_mech(20.0), 70.0, hit_damage() * 0.5, 0.7 + randf() * 0.3,
			Color(0.5, 0.65, 0.35), 8.0)

func _vomit_burst() -> void:
	for i in 10:
		_shoot_dir(Vector2.RIGHT.rotated(TAU * i / 10.0), 200.0, hit_damage() * 0.35, 9.0, BILE, "orb", MOUTH)

## Ponction de vie au contact : le mech perd ce que le titan regagne.
func _lifedrain(delta: float) -> void:
	_drain_cd = maxf(0.0, _drain_cd - delta)
	if _drain_cd > 0.0:
		return
	if distance_to_mech() > radius + 40.0 * PX + Mech.RADIUS:
		return
	_drain_cd = 1.0
	var amount := hit_damage() * 0.3
	mech.take_damage(amount)
	hp = minf(max_hp, hp + amount)

func _on_phase_started(new_phase: int) -> void:
	_smoke_phase_log(new_phase)

func _animate(delta: float) -> void:
	super(delta)
	if _trunk != null:
		_trunk.rotation.z = sin(_phase * 0.5) * 0.06
	if _big_arm != null:
		_big_arm.rotation.x = 0.4 - _slam * 1.3
