class_name DestroyerThrall
extends Boss
## L'Esclave du Destructeur d'univers (vague 25, v2 : `destroyer_thrall.gd`).
## Il reprend les lasers de son maître **en plus lents**, pour qu'on apprenne
## à les esquiver :
##   - rayon de visière explosif : figé sur la position du mech au départ, il
##     s'arrête sur le cercle annoncé et y explose ;
##   - fléau tenu de la main gauche (`HAND`), qui tournoie puis frappe ;
##   - trop près de lui, il rougeoie et explose sur place ;
##   - phase 2 : éventail de trois rayons lents depuis la marque du torse, et
##     rayon de visière doublé.

const PHASE_HP: Array[float] = [2600.0, 3300.0]
const VISOR := Vector3(0, 6.1, -0.95)
const CORE := Vector3(0, 4.3, -1.0)
const HAND := Vector3(-2.2, 2.6, -0.6)
const AMBER := Color(1.0, 0.62, 0.15)
const AMBER_CORE := Color(1.0, 0.9, 0.6)
const BLAST_RED := Color(1.0, 0.35, 0.2)

const VISOR_INTERVAL := 3.6
const VISOR_WINDUP := 1.35
const VISOR_MAX_RANGE := 560.0 * Units.PX
const RAY_BLAST_RADIUS := 72.0
const FAN_INTERVAL := 5.8
const FAN_WINDUP := 1.55
const FLAIL_INTERVAL := 4.2
const FLAIL_REACH := 310.0 * Units.PX
const NEAR_DIST := 125.0 * Units.PX
const NEAR_BLAST_RADIUS := 135.0
const NEAR_BLAST_DELAY := 0.75
const NEAR_BLAST_COOLDOWN := 4.5

var _visor_cd := 1.8
var _fan_cd := 2.5
var _flail_cd := 2.5
var _near_cd := 1.0
var _flail: ChainFlail
var _visor_mat: StandardMaterial3D
var _mark_mat: StandardMaterial3D
var _hanging: Node3D
var _heat := 0.0
var _glow := 0.0

func configure_boss(tier: int) -> void:
	super(tier)
	type_id = "thrall"
	display_name = "L'Esclave du Destructeur d'univers"
	radius = 46.0 * PX
	speed *= 0.8
	color = Color(0.45, 0.3, 0.22)
	bar_color = AMBER
	phase_hp = PHASE_HP.duplicate()
	max_hp = phase_hp[0]
	hp = max_hp

## Armure de fer rouillé, voûtée, collier de servitude et chaîne brisée,
## marque du maître (losange) sur le torse, visière ambre.
func _build_body() -> void:
	height = 7.0
	var iron := skin(Color(0.27, 0.25, 0.25), 0.7, 0.55)
	var iron_hi := skin(Color(0.4, 0.36, 0.33), 0.7, 0.5)
	var rust := skin(Color(0.48, 0.25, 0.12), 0.2, 0.9)
	var metal := skin(Color(0.55, 0.56, 0.6), 0.9, 0.3)
	for side in [-1.0, 1.0]:
		var hip := Shapes.pivot(_body, Vector3(0.75 * side, 2.8, 0))
		Shapes.box(hip, Vector3(0.95, 1.5, 1.0), Vector3(0, -0.75, 0), iron)
		Shapes.box(hip, Vector3(1.05, 0.45, 1.1), Vector3(0, -1.6, 0), iron_hi)
		Shapes.box(hip, Vector3(0.9, 1.0, 0.95), Vector3(0, -2.2, 0), iron)
		Shapes.box(hip, Vector3(1.1, 0.4, 1.4), Vector3(0, -2.65, -0.15), iron_hi)
		_legs.append(hip)
	var trunk := Shapes.pivot(_body, Vector3(0, 2.8, 0))
	trunk.rotation.x = -0.18
	Shapes.box(trunk, Vector3(3.2, 2.8, 1.9), Vector3(0, 1.5, 0), iron)
	Shapes.box(trunk, Vector3(3.4, 0.4, 2.0), Vector3(0, 0.2, 0), iron_hi)
	for side in [-1.0, 1.0]:
		Shapes.box(trunk, Vector3(1.2, 0.7, 1.6), Vector3(1.7 * side, 3.0, 0), iron_hi)
		Shapes.box(trunk, Vector3(0.4, 0.4, 0.1), Vector3(0.9 * side, 2.2, -0.98), rust)
	Shapes.box(trunk, Vector3(0.8, 0.5, 0.1), Vector3(0.6, 0.9, -0.98), rust)
	# Collier et chaîne brisée.
	Shapes.box(trunk, Vector3(1.5, 0.35, 1.5), Vector3(0, 3.0, -0.1), metal)
	for i in 3:
		Shapes.box(trunk, Vector3(0.18, 0.28, 0.12), Vector3(0.3, 2.65 - i * 0.32, -0.9), metal)
	# Tête basse, enfoncée entre les épaules.
	Shapes.box(trunk, Vector3(1.6, 1.2, 1.5), Vector3(0, 3.4, -0.2), iron)
	_visor_mat = Shapes.glow_mat(AMBER, 2.2)
	Shapes.box(trunk, Vector3(1.3, 0.25, 0.1), Vector3(0, 3.45, -0.97), _visor_mat)
	var horn := Shapes.cylinder(trunk, 0.08, 0.8, Vector3(0.6, 4.2, -0.2), metal, 5, 0.0)
	horn.rotation.z = -0.5
	_mark_mat = Shapes.glow_mat(AMBER.darkened(0.45), 1.6)
	var mark := Shapes.box(trunk, Vector3(0.7, 0.7, 0.1), Vector3(0, 1.6, -0.97), _mark_mat)
	mark.rotation.z = PI / 4
	# Bras : le gauche tient la chaîne du fléau, le droit porte une menotte.
	for side in [-1.0, 1.0]:
		Shapes.box(trunk, Vector3(0.75, 2.2, 0.8), Vector3(2.1 * side, 1.5, 0), iron)
		Shapes.box(trunk, Vector3(0.9, 0.8, 0.9), Vector3(2.1 * side, 0.1, -0.1), iron_hi)
	Shapes.box(trunk, Vector3(1.0, 0.2, 1.0), Vector3(2.1, 0.5, -0.1), metal)
	# Boule pendue à ses pieds tant que le fléau n'est pas lancé.
	_hanging = Shapes.pivot(_body, Vector3(-2.4, 0.9, -0.8))
	Shapes.sphere(_hanging, 15.0 * PX, Vector3.ZERO, Shapes.mat(ChainFlail.STEEL, 0.8, 0.35), 10)
	Shapes.box(_hanging, Vector3(0.12, 1.5, 0.12), Vector3(0.1, 0.9, 0.1), Shapes.mat(ChainFlail.STEEL_DARK, 0.7, 0.5))

func _on_spawn() -> void:
	EventBus.dialogue_requested.emit(display_name,
		"Mon maître m'a ordonné de t'arrêter... Je n'ai jamais désobéi.")

func _behaviour(delta: float) -> void:
	_keep_range(delta, 210.0)
	var pace := 1.0 if phase == 0 else 0.85
	var dist := distance_to_mech()
	_heat = maxf(0.0, _heat - delta)
	_glow = maxf(0.0, _glow - delta)
	_near_cd -= delta
	if _near_cd <= 0.0 and dist <= NEAR_DIST + Mech.RADIUS:
		_near_cd = NEAR_BLAST_COOLDOWN
		_proximity_blast()
	_visor_cd -= delta
	if _visor_cd <= 0.0:
		_visor_cd = VISOR_INTERVAL * pace
		_explosive_ray()
	_flail_cd -= delta
	if _flail_cd <= 0.0 and dist <= FLAIL_REACH + 40.0 * PX and not _flail_out():
		_flail_cd = FLAIL_INTERVAL * pace
		_swing_flail()
	if phase >= 1:
		_fan_cd -= delta
		if _fan_cd <= 0.0:
			_fan_cd = FAN_INTERVAL
			_core_fan()

func _on_phase_started(new_phase: int) -> void:
	_smoke_phase_log(new_phase)
	_mark_mat.albedo_color = Color(AMBER.r * 2.6, AMBER.g * 2.6, AMBER.b * 2.6)
	EventBus.float_text_requested.emit(position + Vector3(0, height + 1.5, 0),
		"LA MARQUE DU MAÎTRE BRÛLE", AMBER)

func _flail_out() -> bool:
	return _flail != null and is_instance_valid(_flail)

func _laser(anchor: Vector3, ang: float, dmg: float, windup: float,
		length := LaserBeam.LENGTH, follow := true) -> void:
	var beam := LaserBeam.new()
	beam.source = self
	beam.anchor = anchor
	beam.angle = ang
	beam.damage = dmg
	beam.windup = windup
	beam.firing = 0.35
	beam.width = 14.0 * PX
	beam.length = length
	beam.follow = follow
	beam.color = AMBER
	beam.core_color = AMBER_CORE
	get_parent().add_child(beam)
	_glow = windup

func _explosive_ray() -> void:
	_ray_at(mech_flat())
	if phase >= 1:
		get_tree().create_timer(0.7, false).timeout.connect(func() -> void:
			if alive and mech != null and mech.alive:
				_ray_at(mech_flat()))

func _ray_at(at: Vector2) -> void:
	var from := anchor_flat(VISOR)
	var to := at - from
	if to.length() > VISOR_MAX_RANGE:
		to = to.normalized() * VISOR_MAX_RANGE
	_laser(VISOR, to.angle(), hit_damage() * 0.35, VISOR_WINDUP, to.length(), false)
	_telegraph_strike(from + to, RAY_BLAST_RADIUS, hit_damage() * 0.5, VISOR_WINDUP, AMBER, 9.0, true)

func _core_fan() -> void:
	var base := (mech_flat() - anchor_flat(CORE)).angle()
	for k in [-1, 0, 1]:
		_laser(CORE, base + 0.42 * k, hit_damage() * 0.4, FAN_WINDUP)

func _swing_flail() -> void:
	_flail = ChainFlail.new()
	_flail.source = self
	_flail.anchor = HAND
	_flail.target = mech_flat()
	_flail.damage = hit_damage() * 0.6
	_flail.reach = FLAIL_REACH
	get_parent().add_child(_flail)

func _proximity_blast() -> void:
	_heat = NEAR_BLAST_DELAY
	EventBus.float_text_requested.emit(position + Vector3(0, height + 0.8, 0), "!", BLAST_RED)
	_telegraph_strike(flat(), NEAR_BLAST_RADIUS, hit_damage() * 0.55, NEAR_BLAST_DELAY, BLAST_RED, 14.0, true)

func _animate(delta: float) -> void:
	super(delta)
	if _hanging != null:
		_hanging.visible = not _flail_out()
	var v := 2.2 + 2.0 * clampf(_glow, 0.0, 1.0)
	_visor_mat.albedo_color = Color(AMBER.r * v, AMBER.g * v, AMBER.b * v)
	# Surchauffe avant l'explosion de proximité : tout le corps rougeoie.
	if _heat > 0.0:
		var f := (1.0 - _heat / NEAR_BLAST_DELAY) * (0.6 + 0.4 * sin(_phase * 30.0))
		for m in _mats:
			m.emission = BLAST_RED * f
	elif _flash <= 0.0:
		for m in _mats:
			m.emission = Color.BLACK

func die() -> void:
	if not alive:
		return
	_clear_attacks()
	Blast.spawn(get_parent(), flat(), 110.0 * PX, AMBER)
	super()
	EventBus.dialogue_requested.emit(display_name, "Pardon... maître...")
