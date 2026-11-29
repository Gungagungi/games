class_name LightningArc
extends Node3D
## Éclair de l'antenne du Robot géant mutant (v2 : `lightning_arc.gd`) :
## crépitement pendant `windup`, puis l'éclair frappe le point visé. Si le
## mech est dans `STRIKE_RADIUS`, l'éclair **s'accroche** : 5 % des PV max par
## seconde pendant `hold` secondes, bouclier d'abord (`Mech.take_dot_damage`).
## Ni bouclier ni dash ne le décrochent. Sinon il s'éteint aussitôt.

const PX := Units.PX
const STRIKE_RADIUS := 56.0 * PX
const MISS_TIME := 0.25
const SEGMENTS := 10
const BOLT := Color(0.55, 0.85, 1.0)
const BOLT_CORE := Color(0.95, 1.0, 1.0)

var source: Boss
var anchor := Vector3.ZERO
var target := Vector2.ZERO
var windup := 0.9
var hold := 3.0
var dps_ratio := 0.05

var _t := 0.0
var _struck := false
var _latched := false
var _end_at := 0.0
var _bolt: Array[MeshInstance3D] = []
var _spark: MeshInstance3D
var _mark: MeshInstance3D

func _ready() -> void:
	AudioManager.sfx("laser_charge", -4.0)
	_end_at = windup + MISS_TIME
	var mat := Shapes.glow_mat(BOLT, 3.0)
	for i in SEGMENTS:
		var seg := Shapes.unit_box(self, mat)
		seg.visible = false
		_bolt.append(seg)
	_spark = Shapes.sphere(self, 0.4, Vector3.ZERO, Shapes.glow_mat(BOLT_CORE, 3.0), 8)
	var ring_mat := Shapes.ghost_mat(Color(BOLT, 0.5), true)
	ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_mark = Shapes.ring(self, 0.85, ring_mat)

func _process(delta: float) -> void:
	if not GameState.running:
		return
	if source == null or not is_instance_valid(source) or not source.alive:
		queue_free()
		return
	var tip := source.anchor_point(anchor)
	_t += delta
	var mech := Mech.find(get_tree())
	if not _struck and _t >= windup:
		_struck = true
		EventBus.screen_shake_requested.emit(0.7)
		if mech != null and mech.alive and mech.flat().distance_to(target) <= STRIKE_RADIUS:
			_latched = true
			_end_at = windup + hold
			EventBus.float_text_requested.emit(mech.position + Vector3(0, Mech.HEIGHT + 0.6, 0),
				"ÉLECTROCUTÉ", BOLT)
	if _latched:
		if mech == null or not mech.alive:
			queue_free()
			return
		target = mech.flat()
		mech.take_dot_damage(mech.max_hp * dps_ratio * delta, true)
	_spark.global_position = tip
	_spark.scale = Vector3.ONE * (0.6 + 0.6 * clampf(_t / windup, 0.0, 1.0) + randf() * 0.3)
	_mark.global_position = Vector3(target.x, 0.08, target.y)
	_mark.scale = Vector3(STRIKE_RADIUS, 0.05, STRIKE_RADIUS)
	_mark.visible = not _struck
	if _struck:
		var to := Vector3(target.x, Mech.CENTER_HEIGHT if _latched else 0.2, target.y)
		var normal := (to - tip).cross(Vector3.UP).normalized()
		var prev := tip
		for i in SEGMENTS:
			var f := float(i + 1) / SEGMENTS
			var p := tip.lerp(to, f)
			if i < SEGMENTS - 1:
				p += normal * randf_range(-0.8, 0.8) + Vector3(0, randf_range(-0.5, 0.5), 0)
			Shapes.stretch(_bolt[i], prev, p, 0.16)
			prev = p
	if _t >= _end_at:
		queue_free()
