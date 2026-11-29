class_name CrystalBoss
extends Boss
## Le Cristal, entraînement d'après-jeu (v2 : `crystal_boss.gd`), débloqué
## pour toujours par la gemme dorée. Deux phases, une seule arme : des
## rafales de rayons visés, tirés vite ; en phase 2 il rougeoie, chaque tir
## devient un éventail de trois rayons et la charge raccourcit. Pas de
## dégâts de contact.

const PHASE_HP: Array[float] = [1500.0, 1900.0]
const GOLD := Color(1.0, 0.82, 0.25)
const GOLD_CORE := Color(1.0, 0.96, 0.7)
const RED := Color(1.0, 0.22, 0.2)
const RED_CORE := Color(1.0, 0.75, 0.65)
const CENTER := Vector3(0, 3.6, 0)

const BURST_INTERVAL: Array[float] = [1.7, 1.1]
const BURST_SHOTS: Array[int] = [3, 4]
const SHOT_GAP: Array[float] = [0.32, 0.24]
const WINDUP: Array[float] = [0.55, 0.38]
const FAN: Array[int] = [1, 3]
const FAN_SPREAD := 0.3

var _burst_cd := 1.5
var _shots_left := 0
var _shot_cd := 0.0
var _gem: Node3D
var _shards: Node3D
var _gem_mat: StandardMaterial3D
var _pulse := 0.0

func configure_boss(tier: int) -> void:
	super(tier)
	type_id = "crystal"
	display_name = "Le Cristal"
	radius = 40.0 * PX
	color = GOLD
	bar_color = GOLD
	phase_hp = PHASE_HP.duplicate()
	max_hp = phase_hp[0]
	hp = max_hp

## Un octaèdre doré qui flotte, entouré d'éclats en orbite.
func _build_body() -> void:
	height = 6.0
	_gem_mat = Shapes.glow_mat(GOLD, 1.8)
	_mats.append(_gem_mat)
	_gem = Shapes.pivot(_body, CENTER)
	Shapes.cylinder(_gem, 1.6, 2.2, Vector3(0, 1.1, 0), _gem_mat, 6, 0.0)
	var bottom := Shapes.cylinder(_gem, 1.6, 2.6, Vector3(0, -1.3, 0), _gem_mat, 6, 0.0)
	bottom.rotation.x = PI
	_shards = Shapes.pivot(_body, CENTER)
	for i in 6:
		var a := TAU * i / 6.0
		var shard := Shapes.cylinder(_shards, 0.3, 0.9, Vector3(cos(a) * 3.2, 0, sin(a) * 3.2), _gem_mat, 4, 0.0)
		shard.rotation.z = 0.3

func _deals_no_contact_damage() -> bool:
	return true

func _behaviour(delta: float) -> void:
	_keep_range(delta * 0.6, 280.0)
	_pulse = maxf(0.0, _pulse - delta * 4.0)
	if _shots_left > 0:
		_shot_cd -= delta
		if _shot_cd <= 0.0:
			_shot_cd = SHOT_GAP[phase]
			_shots_left -= 1
			_fire()
		return
	_burst_cd -= delta
	if _burst_cd <= 0.0:
		_burst_cd = BURST_INTERVAL[phase]
		_shots_left = BURST_SHOTS[phase]
		_shot_cd = 0.0

func _fire() -> void:
	var base := (mech_flat() - flat()).angle()
	var n: int = FAN[phase]
	for i in n:
		var k := float(i) - float(n - 1) / 2.0
		var beam := LaserBeam.new()
		beam.source = self
		beam.anchor = CENTER
		beam.angle = base + FAN_SPREAD * k
		beam.damage = hit_damage() * 0.3
		beam.windup = WINDUP[phase]
		beam.firing = 0.25
		beam.width = 12.0 * PX
		beam.color = RED if phase > 0 else GOLD
		beam.core_color = RED_CORE if phase > 0 else GOLD_CORE
		get_parent().add_child(beam)
	_pulse = 1.0

func _on_phase_started(new_phase: int) -> void:
	_shots_left = 0
	_burst_cd = 1.2
	color = RED
	_smoke_phase_log(new_phase)
	EventBus.float_text_requested.emit(position + Vector3(0, height + 1.0, 0), "LE CRISTAL ROUGEOIE", RED)

func _animate(delta: float) -> void:
	_phase += delta
	var main := RED if phase > 0 else GOLD
	var e := 1.8 + 1.5 * _pulse
	_gem_mat.albedo_color = Color(main.r * e, main.g * e, main.b * e)
	if _gem != null:
		_gem.position.y = CENTER.y + sin(_phase * 2.5) * 0.35
		_gem.rotation.y += delta * (2.0 if phase > 0 else 0.8)
	if _shards != null:
		_shards.rotation.y -= delta * (2.2 if phase > 0 else 1.2)

func die() -> void:
	if not alive:
		return
	_clear_attacks()
	super()
	EventBus.crystal_destroyed.emit()
