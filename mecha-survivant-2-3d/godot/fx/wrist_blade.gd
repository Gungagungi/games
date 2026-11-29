class_name WristBlade
extends Node3D
## Lame du poignet du Destructeur (v2 : `wrist_blade.gd`) : elle sort pendant
## `windup` (le boss fonce sur le mech, et un éventail annonce la zone au
## sol), puis fauche un arc de `arc` radians en `swing` secondes. Touche une
## fois au plus.

const PX := Units.PX
const FADE := 0.18
const STEEL := Color(0.78, 0.82, 0.9)
const FAN_STEPS := 20

var source: Boss
var anchor := Vector3.ZERO
var damage := 30.0
var length := 190.0 * PX
var windup := 0.55
var swing := 0.22
var arc := 2.4
var color := Color(1.0, 0.86, 0.12)

var _t := 0.0
var _aim := 0.0
var _dir := 1.0
var _blade_angle := 0.0
var _hit := false
var _origin := Vector3.ZERO
var _blade: MeshInstance3D
var _edge: MeshInstance3D
var _fan: MeshInstance3D
var _fan_mat: StandardMaterial3D
var _fan_mesh := ImmediateMesh.new()

func _ready() -> void:
	_dir = -1.0 if randf() < 0.5 else 1.0
	_follow()
	_aim = _aim_at_mech(_aim)
	_blade_angle = _aim - arc * 0.5 * _dir
	_blade = Shapes.unit_box(self, Shapes.mat(STEEL, 0.9, 0.2))
	_edge = Shapes.unit_box(self, Shapes.glow_mat(color, 2.5))
	_fan_mat = Shapes.ghost_mat(Color(color, 0.18), true)
	_fan_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_fan = MeshInstance3D.new()
	_fan.mesh = _fan_mesh
	_fan.material_override = _fan_mat
	_fan.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_fan)
	AudioManager.sfx("dash", -4.0)

func _follow() -> void:
	if source != null and is_instance_valid(source):
		_origin = source.anchor_point(anchor)

func _flat_origin() -> Vector2:
	return Vector2(_origin.x, _origin.z)

func _aim_at_mech(fallback: float) -> float:
	var mech := Mech.find(get_tree())
	if mech == null:
		return fallback
	return (mech.flat() - _flat_origin()).angle()

func _process(delta: float) -> void:
	if not GameState.running:
		return
	if source == null or not is_instance_valid(source) or not source.alive:
		queue_free()
		return
	_follow()
	_t += delta
	if _t < windup:
		_aim = _aim_at_mech(_aim)
		_blade_angle = _aim - arc * 0.5 * _dir
	elif _t < windup + swing:
		var k := (_t - windup) / swing
		var before := _blade_angle
		_blade_angle = _aim - arc * 0.5 * _dir + arc * k * _dir
		_check_hit(before, _blade_angle)
	elif _t >= windup + swing + FADE:
		queue_free()
		return
	_redraw()

func _check_hit(from: float, to: float) -> void:
	if _hit:
		return
	var mech := Mech.find(get_tree())
	if mech == null or not mech.alive:
		return
	var rel := mech.flat() - _flat_origin()
	if rel.length() > length + 16.0 * PX:
		return
	var a := wrapf(rel.angle() - from, -PI, PI) * _dir
	var span := absf(to - from) + 0.12
	if a >= -0.12 and a <= span:
		mech.take_damage(damage)
		_hit = true
		EventBus.screen_shake_requested.emit(0.9)

func _redraw() -> void:
	var out := clampf(_t / windup, 0.0, 1.0)
	var d := Vector2.RIGHT.rotated(_blade_angle)
	var tip := _origin + Vector3(d.x, 0.0, d.y) * length * out
	tip.y = 1.4
	Shapes.stretch(_blade, _origin, tip, 0.22)
	Shapes.stretch(_edge, _origin.lerp(tip, 0.1), tip, 0.08)
	# Éventail au sol : la zone que la lame va faucher.
	_fan_mesh.clear_surfaces()
	if _t < windup + swing:
		_fan_mat.albedo_color.a = 0.12 + 0.2 * out
		var o := Vector3(_origin.x, 0.07, _origin.z) - global_position
		var start := _aim - arc * 0.5
		_fan_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
		for i in FAN_STEPS:
			var a0 := start + arc * i / FAN_STEPS
			var a1 := start + arc * (i + 1) / FAN_STEPS
			_fan_mesh.surface_add_vertex(o)
			_fan_mesh.surface_add_vertex(o + Vector3(cos(a0), 0.0, sin(a0)) * length)
			_fan_mesh.surface_add_vertex(o + Vector3(cos(a1), 0.0, sin(a1)) * length)
		_fan_mesh.surface_end()
