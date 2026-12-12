class_name GalaxyBoss
extends Boss
## Boss Galaxie (vague 20, v2 : `galaxy_boss.gd`), trois phases : barrage
## d'étoiles en spirale et météores annoncés ; dès la phase 2, téléportation
## qui laisse une traînée explosive ; en phase 3, ombres invoquées et
## supernova à 360°.

const PHASE_HP: Array[float] = [1800.0, 2300.0, 3000.0]
const BARRAGE_INTERVAL := 4.0
const METEOR_INTERVAL := 3.2
const SUMMON_INTERVAL := 5.0
const TELEPORT_INTERVAL := 4.5
const SUPERNOVA_INTERVAL := 6.0
const STAR := Color(0.65, 0.5, 1.0)
const CORE := Vector3(0, 4.6, 0)

var _barrage_cd := 2.0
var _meteor_cd := METEOR_INTERVAL
var _summon_cd := SUMMON_INTERVAL
var _teleport_cd := TELEPORT_INTERVAL
var _supernova_cd := SUPERNOVA_INTERVAL
var _spiral_angle := 0.0
var _rings: Array[Node3D] = []
var _orbit: Node3D
var _float: Node3D

func configure_boss(tier: int) -> void:
	super(tier)
	type_id = "galaxy_boss"
	display_name = "Boss Galaxie"
	radius = 58.0 * PX
	color = Color(0.45, 0.35, 0.85)
	bar_color = Color(0.65, 0.5, 1.0)
	phase_hp = PHASE_HP.duplicate()
	max_hp = phase_hp[0]
	hp = max_hp

## Une entité cosmique qui flotte : manteau d'ombre, cœur d'étoile, anneaux
## qui tournent et petites lunes en orbite.
func _build_body() -> void:
	height = 8.0
	_float = Shapes.pivot(_body, Vector3.ZERO)
	var cloak := skin(Color(0.1, 0.08, 0.2), 0.2, 0.6)
	var trim := skin(color, 0.5, 0.3)
	Shapes.cylinder(_float, 2.9, 4.4, Vector3(0, 2.6, 0), cloak, 12, 1.2)
	Shapes.cylinder(_float, 1.3, 1.6, Vector3(0, 5.4, 0), cloak, 10, 0.8)
	Shapes.sphere(_float, 1.1, Vector3(0, 6.7, 0), cloak, 12)
	Shapes.box(_float, Vector3(1.0, 0.18, 0.1), Vector3(0, 6.8, -1.05), Shapes.glow_mat(Color(0.9, 0.8, 1.0), 3.0))
	Shapes.sphere(_float, 0.9, CORE + Vector3(0, 0, -1.0), Shapes.glow_mat(STAR, 3.0), 12)
	Shapes.box(_float, Vector3(0.3, 4.0, 0.1), Vector3(0, 3.0, -1.6), trim)
	for i in 3:
		var r := Shapes.pivot(_float, CORE)
		var t := TorusMesh.new()
		t.inner_radius = 3.2 + i * 0.7
		t.outer_radius = 3.4 + i * 0.7
		t.rings = 40
		t.ring_segments = 4
		var mi := MeshInstance3D.new()
		mi.mesh = t
		mi.material_override = Shapes.glow_mat(STAR.lerp(Color(0.4, 0.8, 1.0), i * 0.4), 2.0)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.add_child(mi)
		r.rotation = Vector3(0.5 + i * 0.6, 0, 0.3 * i)
		_rings.append(r)
	_orbit = Shapes.pivot(_float, CORE)
	for i in 5:
		var a := TAU * i / 5.0
		Shapes.sphere(_orbit, 0.35, Vector3(cos(a) * 4.6, sin(a * 2.0) * 0.8, sin(a) * 4.6),
			Shapes.glow_mat(Color(1.0, 0.95, 0.7), 2.5), 8)

func _behaviour(delta: float) -> void:
	_keep_range(delta, 260.0)
	_barrage_cd -= delta
	if _barrage_cd <= 0.0:
		_barrage_cd = BARRAGE_INTERVAL
		_star_barrage()
	_meteor_cd -= delta
	if _meteor_cd <= 0.0:
		_meteor_cd = METEOR_INTERVAL
		_meteors()
	if phase >= 1:
		_teleport_cd -= delta
		if _teleport_cd <= 0.0:
			_teleport_cd = TELEPORT_INTERVAL
			_teleport()
	if phase >= 2:
		_summon_cd -= delta
		if _summon_cd <= 0.0:
			_summon_cd = SUMMON_INTERVAL
			_summon("shade", 3, 10)
		_supernova_cd -= delta
		if _supernova_cd <= 0.0:
			_supernova_cd = SUPERNOVA_INTERVAL
			_supernova()

func _star_barrage() -> void:
	for i in 8:
		_spiral_angle += 0.35
		_shoot_dir(Vector2.RIGHT.rotated(_spiral_angle + TAU * i / 8.0), 190.0,
			hit_damage() * 0.35, 8.0, STAR, "orb", CORE)

func _meteors() -> void:
	for i in 3:
		_telegraph_strike(_random_near_mech(18.0), 100.0, hit_damage() * 0.6, 0.9 + i * 0.15,
			Color(0.7, 0.4, 1.0), 8.0, true)

## Se téléporte près du mech ; là où il se tenait, la traînée explose.
func _teleport() -> void:
	var old := flat()
	var to := mech_flat() + Vector2.RIGHT.rotated(randf() * TAU) * 220.0 * PX
	Shapes.burst(get_parent(), position + Vector3(0, 4, 0), STAR, 30, 10.0, 0.25, true)
	position = Vector3(to.x, position.y, to.y)
	_clamp_inside()
	EventBus.screen_shake_requested.emit(0.5)
	_telegraph_strike(old, 90.0, hit_damage() * 0.5, 0.5, Color(0.6, 0.3, 0.9), 8.0, true)

func _supernova() -> void:
	for i in 16:
		_shoot_dir(Vector2.RIGHT.rotated(TAU * i / 16.0), 220.0, hit_damage() * 0.45,
			10.0, Color(0.8, 0.6, 1.0), "orb", CORE)
	EventBus.screen_shake_requested.emit(0.8)

func _on_phase_started(new_phase: int) -> void:
	_smoke_phase_log(new_phase)

func _animate(delta: float) -> void:
	_phase += delta
	if _float != null:
		_float.position.y = 0.6 + sin(_phase * 1.6) * 0.35
	for i in _rings.size():
		_rings[i].rotate_object_local(Vector3.UP, delta * (0.6 + i * 0.4) * (1.0 + phase * 0.5))
	if _orbit != null:
		_orbit.rotation.y += delta * (1.2 + phase * 0.6)
