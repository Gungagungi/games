class_name Telegraph
extends Node3D
## Zone d'impact annoncée au sol (v2 : `telegraph.gd`) : un anneau, et un
## disque qui se remplit jusqu'à l'anneau, puis `on_fire` est appelé avec la
## position (plan XZ). Survit au boss qui l'a lancé : la closure ne doit
## capturer que des valeurs, jamais le boss ni le mech (voir `Boss`).

var radius := 7.5
var delay := 0.8
var color := Color(1.0, 0.4, 0.3)
var on_fire: Callable = Callable()

var _t := 0.0
var _fired := false
var _fill: MeshInstance3D
var _fill_mat: StandardMaterial3D
var _ring_mat: StandardMaterial3D

func _ready() -> void:
	_ring_mat = Shapes.ghost_mat(Color(color, 0.75), true)
	_ring_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	var ring := Shapes.ring(self, 0.93, _ring_mat)
	ring.scale = Vector3(radius, 0.05, radius)
	_fill_mat = Shapes.ghost_mat(Color(color, 0.25), true)
	_fill_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_fill = Shapes.disc(self, 1.0, _fill_mat, 0.06)
	_fill.scale = Vector3(0.01, 1, 0.01)

func flat() -> Vector2:
	return Vector2(position.x, position.z)

func _process(delta: float) -> void:
	if not GameState.running:
		return
	_t += delta
	var p := clampf(_t / delay, 0.0, 1.0)
	var r := maxf(0.01, radius * p)
	_fill.scale = Vector3(r, 1, r)
	_fill_mat.albedo_color.a = 0.18 + 0.22 * p
	if not _fired and _t >= delay:
		_fired = true
		_ring_mat.albedo_color.a = 1.0
		if on_fire.is_valid():
			on_fire.call(flat())
	if _t >= delay + 0.25:
		queue_free()
