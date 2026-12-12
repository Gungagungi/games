class_name LaserBeam
extends Node3D
## Rayon de boss (v2 : `laser_beam.gd`) : une ligne de visée qui se charge
## (`windup`), puis le rayon frappe pendant `firing` secondes. Il touche le
## mech une fois au plus.
##
## Le jeu se joue dans le plan XZ, comme la v2 sur l'écran : `angle` est un
## cap au sol, `width` une demi-largeur, `length` une portée à plat. En
## hauteur, le rayon part de l'ancrage du boss (visière, symbole) et descend
## vers le centre du mech, visé à sa naissance ; c'est purement visuel.
##
## Options reprises de la v2 :
##   - `sweep` : vitesse de rotation (rad/s) pendant le tir ;
##   - `follow` : l'origine suit le boss (faux = figée à la naissance) ;
##   - `blast_radius` > 0 : le rayon s'arrête au premier mur (ou sur le mech
##     s'il le croise) et y explose ; seule l'explosion blesse.

const LENGTH := 1400.0 * Units.PX
const WALL_STEP := 0.5
const MECH_HALF := 16.0 * Units.PX

var source: Boss
var anchor := Vector3.ZERO   ## ancrage dans le repère du corps du boss
var angle := 0.0             ## cap au sol, comme `Vector2.angle()` sur XZ
var damage := 20.0
var windup := 1.0
var firing := 0.4
var width := 22.0 * Units.PX
var sweep := 0.0
var length := LENGTH
var follow := true
var blast_radius := 0.0
var color := Color(1.0, 0.3, 0.3)
var core_color := Color(1.0, 0.85, 0.6)

var _t := 0.0
var _hit := false
var _struck := false
var _max_length := -1.0
var _origin := Vector3.ZERO
var _slope := 0.0          ## descente par mètre à plat
var _aim_mat: StandardMaterial3D
var _beam_mat: StandardMaterial3D
var _core_mat: StandardMaterial3D
var _aim: MeshInstance3D
var _beam: MeshInstance3D
var _core: MeshInstance3D

func _ready() -> void:
	AudioManager.sfx("laser_charge", -6.0)
	_aim_mat = Shapes.ghost_mat(Color(color, 0.3), true)
	_aim_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_beam_mat = Shapes.ghost_mat(Color(color, 0.8), true)
	_beam_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_core_mat = Shapes.glow_mat(core_color, 2.5)
	_aim = Shapes.unit_box(self, _aim_mat)
	_beam = Shapes.unit_box(self, _beam_mat)
	_core = Shapes.unit_box(self, _core_mat)
	_beam.visible = false
	_core.visible = false
	_update_origin()
	var mech := Mech.find(get_tree())
	if mech != null:
		var flat_d := maxf(4.0, Vector2(_origin.x, _origin.z).distance_to(mech.flat()))
		_slope = (_origin.y - Mech.CENTER_HEIGHT) / flat_d
	if blast_radius > 0.0:
		length = _wall_distance()

func _update_origin() -> void:
	if source != null and is_instance_valid(source):
		_origin = source.anchor_point(anchor)

func flat_origin() -> Vector2:
	return Vector2(_origin.x, _origin.z)

func dir() -> Vector2:
	return Vector2.RIGHT.rotated(angle)

func _process(delta: float) -> void:
	if not GameState.running:
		return
	if source == null or not is_instance_valid(source) or not source.alive:
		queue_free()
		return
	if follow:
		_update_origin()
		if blast_radius > 0.0:
			length = _wall_distance()
	_t += delta
	if _t >= windup:
		if not _struck:
			_struck = true
			EventBus.screen_shake_requested.emit(0.8)
			if blast_radius > 0.0:
				_explode()
		else:
			angle += sweep * delta
		if not _hit and blast_radius <= 0.0:
			_try_hit()
	_redraw()
	if _t >= windup + firing:
		queue_free()

## Point du rayon à `d` mètres (à plat) de l'origine : il descend vers le
## centre du mech, sans passer sous le sol.
func point_at(d: float) -> Vector3:
	var f := flat_origin() + dir() * d
	return Vector3(f.x, maxf(0.15, _origin.y - _slope * d), f.y)

func _redraw() -> void:
	var a := _origin
	var b := point_at(length)
	if _t < windup:
		var p := _t / windup
		_aim_mat.albedo_color.a = 0.2 + 0.4 * p
		Shapes.stretch(_aim, a, b, 0.08 + 0.1 * p)
	else:
		_aim.visible = false
		var fade := clampf(1.0 - (_t - windup) / maxf(firing, 0.01), 0.0, 1.0)
		_beam_mat.albedo_color.a = 0.75 * fade
		Shapes.stretch(_beam, a, b, width * 1.6)
		Shapes.stretch(_core, a, b, width * 0.6)

func _try_hit() -> void:
	var mech := Mech.find(get_tree())
	if mech == null or not mech.alive:
		return
	var to := mech.flat() - flat_origin()
	var along := to.dot(dir())
	if along < 0.0 or along > length:
		return
	if absf(to.cross(dir())) <= width:
		_hit = true
		mech.take_damage(damage)

## Distance au premier mur sur la trajectoire. Un rayon né dans un mur (le
## boss les traverse) en sort d'abord avant de chercher le suivant.
func _wall_distance() -> float:
	if _max_length < 0.0:
		_max_length = length
	var v := Village.current
	if v == null:
		return _max_length
	var o := flat_origin()
	var out := not v.is_solid_at(o)
	var d := WALL_STEP
	while d < _max_length:
		if v.is_solid_at(o + dir() * d):
			if out:
				return maxf(0.0, d - WALL_STEP * 0.5)
		else:
			out = true
		d += WALL_STEP
	return _max_length

func _explode() -> void:
	var mech := Mech.find(get_tree())
	if mech != null and mech.alive:
		var to := mech.flat() - flat_origin()
		var along := to.dot(dir())
		if along >= 0.0 and along <= length + MECH_HALF and absf(to.cross(dir())) <= width + MECH_HALF:
			length = clampf(along, 0.0, length)
	var at := flat_origin() + dir() * length
	Blast.spawn(get_parent(), at, blast_radius, color)
	AudioManager.sfx("shockwave", -4.0)
	EventBus.screen_shake_requested.emit(1.0)
	_hit = true
	if mech != null and mech.alive and mech.flat().distance_to(at) <= blast_radius + MECH_HALF:
		mech.take_damage(damage)
