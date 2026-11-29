class_name Blast
extends Node3D
## Explosion purement visuelle : une boule de lumière qui enfle et s'éteint,
## et une gerbe d'éclats (v2 : `blast.gd`). Les dégâts sont l'affaire de
## l'appelant.

const DURATION := 0.4

var radius := 4.0
var color := Color(1.0, 0.6, 0.2)
var _t := 0.0
var _mat: StandardMaterial3D
var _ball: MeshInstance3D

static func spawn(host: Node, at: Vector2, r: float, col: Color) -> void:
	if host == null or not is_instance_valid(host):
		return
	var b := Blast.new()
	b.radius = r
	b.color = col
	b.position = Vector3(at.x, 0.0, at.y)
	host.add_child(b)

func _ready() -> void:
	_mat = Shapes.ghost_mat(Color(color.lightened(0.3), 0.8), true)
	_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_ball = Shapes.sphere(self, 1.0, Vector3.ZERO, _mat, 16)
	_ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ball.scale = Vector3.ONE * 0.1
	Shapes.burst(get_parent(), position + Vector3(0, 0.8, 0), color, 26, 10.0, 0.25, true)

func _process(delta: float) -> void:
	_t += delta
	var p := clampf(_t / DURATION, 0.0, 1.0)
	var r := maxf(0.05, radius * ease(p, 0.35))
	_ball.scale = Vector3(r, r * 0.7, r)
	_mat.albedo_color.a = 0.8 * (1.0 - p)
	if _t >= DURATION:
		queue_free()
