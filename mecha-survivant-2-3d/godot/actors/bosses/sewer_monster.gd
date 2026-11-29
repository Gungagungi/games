class_name SewerMonster
extends Boss
## Monstre des Égouts (vague 10, v2 : `sewer_monster.gd`) : crachats
## empoisonnés en éventail, flaques toxiques sous le mech, revenants tirés de
## la vase. En phase 2, un anneau de geysers encercle le mech : il faut
## repérer la brèche avant l'impact.

const SHOT_INTERVAL := 1.8
const PUDDLE_INTERVAL := 3.4
const SUMMON_INTERVAL := 4.5
const RING_INTERVAL := 5.0
const RING_COUNT := 6
const RING_RADIUS := 150.0 * Units.PX
const SLIME := Color(0.45, 0.65, 0.25)
const MOUTH := Vector3(0, 2.6, -2.4)

var _shot_cd := SHOT_INTERVAL
var _puddle_cd := 2.0
var _summon_cd := SUMMON_INTERVAL
var _ring_cd := 3.0
var _tentacles: Array[Node3D] = []
var _blob: Node3D

func configure_boss(tier: int) -> void:
	super(tier)
	type_id = "sewer_monster"
	display_name = "Monstre des Égouts"
	radius = 48.0 * PX
	color = Color(0.42, 0.58, 0.30)
	bar_color = Color(0.5, 0.8, 0.3)
	phase_hp = [900.0 + 300.0 * tier, 700.0 + 300.0 * tier]
	max_hp = phase_hp[0]
	hp = max_hp

## Une masse de vase, gueule béante, yeux en grappe et tentacules.
func _build_body() -> void:
	height = 5.2
	var slime := skin(color, 0.1, 0.35)
	var dark := skin(color.darkened(0.5), 0.0, 0.6)
	var eye := Shapes.glow_mat(Color(1.0, 0.95, 0.3), 2.6)
	_blob = Shapes.pivot(_body, Vector3.ZERO)
	var body := Shapes.sphere(_blob, 2.8, Vector3(0, 2.4, 0), slime, 16)
	body.scale = Vector3(1.0, 0.85, 1.0)
	Shapes.sphere(_blob, 1.5, Vector3(0, 4.2, 0.3), slime, 12)
	Shapes.box(_blob, Vector3(2.6, 1.0, 0.6), Vector3(0, 2.4, -2.3), Shapes.mat(Color(0.12, 0.05, 0.05)))
	for i in 6:
		Shapes.box(_blob, Vector3(0.22, 0.5, 0.2), Vector3(-1.0 + i * 0.4, 2.85, -2.45), Shapes.mat(Color(0.9, 0.88, 0.7)))
	for p in [Vector3(-0.9, 4.3, -1.3), Vector3(0.0, 4.8, -1.1), Vector3(0.9, 4.3, -1.3),
			Vector3(-1.6, 3.6, -1.8), Vector3(1.6, 3.6, -1.8)]:
		Shapes.sphere(_blob, 0.32, p, eye, 8)
	for i in 6:
		var a := TAU * i / 6.0 + 0.3
		var t := Shapes.pivot(_body, Vector3(cos(a) * 2.4, 0.8, sin(a) * 2.4))
		var arm := Shapes.cylinder(t, 0.4, 3.2, Vector3(0, 1.4, 0), dark, 6, 0.12)
		arm.rotation.z = 0.25
		t.rotation.y = -a
		_tentacles.append(t)
	if not GameState.smoke_test:
		var drip := Shapes.flames(_blob, Vector3(0, 1.0, 0), 2.2, 18, SLIME)
		drip.gravity = Vector3(0, -3.0, 0)

func _behaviour(delta: float) -> void:
	_keep_range(delta, 230.0)
	_shot_cd -= delta
	if _shot_cd <= 0.0:
		_shot_cd = SHOT_INTERVAL
		var spread := 5 if phase >= 1 else 3
		var dir := (mech_flat() - flat()).normalized()
		for i in spread:
			_shoot_dir(dir.rotated(deg_to_rad((i - (spread - 1) / 2.0) * 12.0)), 230.0,
				hit_damage() * 0.4, 9.0, SLIME, "orb", MOUTH)
	_puddle_cd -= delta
	if _puddle_cd <= 0.0:
		_puddle_cd = PUDDLE_INTERVAL
		var puddle := GroundHazard.new()
		puddle.position = Vector3(mech.position.x, 0.0, mech.position.z)
		puddle.damage_per_second = hit_damage() * 0.45
		puddle.color = Color(0.35, 0.5, 0.2)
		get_parent().add_child(puddle)
	_summon_cd -= delta
	if _summon_cd <= 0.0:
		_summon_cd = SUMMON_INTERVAL
		_summon("risen", 3, 8)
	if phase >= 1:
		_ring_cd -= delta
		if _ring_cd <= 0.0:
			_ring_cd = RING_INTERVAL
			_sewage_ring()

func _sewage_ring() -> void:
	var center := mech_flat()
	for i in RING_COUNT:
		var at := center + Vector2.RIGHT.rotated(TAU * i / RING_COUNT) * RING_RADIUS
		_telegraph_strike(at, 55.0, hit_damage() * 0.5, 0.9, Color(0.4, 0.6, 0.25), 6.0)

func _on_phase_started(new_phase: int) -> void:
	_smoke_phase_log(new_phase)

func _animate(delta: float) -> void:
	_phase += delta * 2.0
	if _blob != null:
		_blob.scale = Vector3(1.0 + sin(_phase) * 0.04, 1.0 - sin(_phase) * 0.05, 1.0 + sin(_phase) * 0.04)
	for i in _tentacles.size():
		_tentacles[i].rotation.x = sin(_phase * 1.3 + i) * 0.35
