class_name DestroyerBoss
extends Boss
## Le Destructeur d'univers, boss du niveau spécial (v2 : `destroyer_boss.gd`).
## Un géant en armure noire sous une cape, visière jaune et symbole au torse :
## **ses lasers partent de ces deux points** (`VISOR`, `CORE`).
##
## Cinq phases, chacune ajoute une attaque et resserre les cadences de 10 % :
##   1. rayon de visière, et lame du poignet (il fonce pendant qu'elle sort) ;
##   2. + éventail de trois rayons du symbole, missiles des épaulières ;
##   3. + étoile de huit rayons, visière en double tir, robots lanceurs ;
##   4. + balayage de visière, effondrement d'étoiles (zones annoncées) ;
##   5. + cage de rayons tournante, spirale d'orbes.
##
## Des potions de soin apparaissent près du mech toutes les 12 s et à chaque
## phase franchie (trois au plus). À sa mort il lâche la gemme dorée : la
## ramasser termine le jeu.

const PHASE_HP: Array[float] = [2800.0, 3400.0, 4000.0, 4800.0, 5800.0]
const FINAL_PHASE_HP_RATIO := 0.01

const VISOR := Vector3(0, 7.3, -0.95)
const CORE := Vector3(0, 5.0, -1.05)
const WRIST := Vector3(2.4, 3.4, -0.9)
const SHOULDERS: Array[Vector3] = [Vector3(-2.3, 6.6, 0), Vector3(2.3, 6.6, 0)]
const YELLOW := Color(1.0, 0.86, 0.12)
const YELLOW_CORE := Color(1.0, 0.97, 0.6)

const VISOR_INTERVAL := 2.8
const FAN_INTERVAL := 4.6
const STAR_INTERVAL := 6.5
const SWEEP_INTERVAL := 7.5
const COLLAPSE_INTERVAL := 5.5
const CAGE_INTERVAL := 6.0
const SPIRAL_INTERVAL := 3.2
const BLADE_INTERVAL := 5.0
const MISSILE_INTERVAL := 6.5
const ROBOT_INTERVAL := 10.0
const ROBOT_CAP := 6
const POTION_INTERVAL := 12.0
const POTION_CAP := 3
const POTION_MIN_DIST := 140.0 * Units.PX
const POTION_MAX_DIST := 320.0 * Units.PX
const LUNGE_SPEED := 3.5
const PURSUIT_SPEED_RATIO := 0.96

var _visor_cd := 1.5
var _fan_cd := FAN_INTERVAL
var _star_cd := 2.5
var _sweep_cd := 3.0
var _collapse_cd := COLLAPSE_INTERVAL
var _cage_cd := 2.0
var _spiral_cd := SPIRAL_INTERVAL
var _spiral_angle := 0.0
var _blade_cd := 3.5
var _missile_cd := 2.0
var _robot_cd := 1.5
var _lunge := 0.0
var _potion_cd := POTION_INTERVAL
var _final_shortcut := false
var _visor_mat: StandardMaterial3D
var _core_mat: StandardMaterial3D
var _conduit_mat: StandardMaterial3D
var _cape: Node3D
var _cracks: Array[Node3D] = []
var _visor_glow := 0.0
var _core_glow := 0.0

func configure_boss(tier: int) -> void:
	super(tier)
	type_id = "destroyer"
	display_name = "Le Destructeur d'univers"
	radius = 52.0 * PX
	color = Color(0.12, 0.12, 0.16)
	bar_color = YELLOW
	phase_hp = PHASE_HP.duplicate()
	max_hp = phase_hp[0]
	hp = max_hp

## Raccourci « PHASE 5 » de l'écran-titre, appelé **avant** l'entrée dans
## l'arbre : dernière phase, multiplicateurs de quatre passages de phase,
## 1 % de la barre.
func skip_to_final_phase() -> void:
	_final_shortcut = true
	var skipped := phase_count() - 1 - phase
	phase = phase_count() - 1
	speed_mul += 0.15 * skipped
	damage_mul += 0.2 * skipped
	max_hp = phase_hp[phase]
	hp = max_hp * FINAL_PHASE_HP_RATIO

## Géant en armure noire à plaques, cape rouge sombre, conduits d'énergie
## jaunes du symbole vers les membres, épaulières lance-missiles, antennes.
## L'armure se fissure d'une phase à l'autre.
func _build_body() -> void:
	height = 8.6
	var suit := skin(Color(0.07, 0.07, 0.09), 0.6, 0.45)
	var suit_hi := skin(Color(0.17, 0.18, 0.23), 0.7, 0.35)
	var metal := skin(Color(0.5, 0.53, 0.6), 0.9, 0.3)
	var cape := skin(Color(0.2, 0.04, 0.07), 0.0, 1.0)
	_conduit_mat = Shapes.glow_mat(YELLOW.darkened(0.3), 1.4)
	_visor_mat = Shapes.glow_mat(YELLOW, 2.4)
	_core_mat = Shapes.glow_mat(YELLOW, 2.4)
	for side in [-1.0, 1.0]:
		var hip := Shapes.pivot(_body, Vector3(0.8 * side, 3.2, 0))
		Shapes.box(hip, Vector3(0.95, 1.5, 1.0), Vector3(0, -0.75, 0), suit)
		Shapes.box(hip, Vector3(1.1, 0.45, 1.15), Vector3(0, -1.65, -0.05), suit_hi)
		Shapes.box(hip, Vector3(0.85, 1.1, 0.9), Vector3(0, -2.4, 0), suit)
		Shapes.box(hip, Vector3(1.1, 0.45, 1.5), Vector3(0, -3.0, -0.2), suit_hi)
		Shapes.box(hip, Vector3(0.12, 1.2, 0.05), Vector3(0, -0.8, -0.52), _conduit_mat)
		_legs.append(hip)
	_cape = Shapes.pivot(_body, Vector3(0, 6.4, 0.9))
	var cloth := Shapes.box(_cape, Vector3(3.6, 5.8, 0.15), Vector3(0, -2.9, 0), cape)
	cloth.rotation.x = 0.12
	Shapes.box(_body, Vector3(3.6, 3.2, 2.0), Vector3(0, 4.9, 0), suit)
	for side in [-1.0, 1.0]:
		Shapes.box(_body, Vector3(1.3, 0.9, 0.2), Vector3(0.75 * side, 5.9, -1.05), suit_hi)
		Shapes.box(_body, Vector3(0.1, 2.4, 0.05), Vector3(1.4 * side, 4.7, -1.03), _conduit_mat)
		# Épaulières lance-missiles.
		Shapes.box(_body, Vector3(1.5, 0.9, 1.8), Vector3(2.3 * side, 6.6, 0), suit_hi)
		for k in 3:
			Shapes.cylinder(_body, 0.15, 0.3, Vector3(2.3 * side + (k - 1) * 0.38, 7.15, -0.2), metal, 6)
		# Bras et gantelet.
		Shapes.box(_body, Vector3(0.8, 2.4, 0.9), Vector3(2.4 * side, 4.8, 0), suit)
		Shapes.box(_body, Vector3(1.0, 1.1, 1.1), Vector3(2.4 * side, 3.3, -0.1), suit_hi)
		Shapes.box(_body, Vector3(0.08, 1.8, 0.05), Vector3(2.4 * side, 4.8, -0.48), _conduit_mat)
	Shapes.box(_body, Vector3(0.5, 0.25, 0.3), WRIST + Vector3(0, 0, 0.1), _conduit_mat)
	Shapes.box(_body, Vector3(3.8, 0.45, 2.1), Vector3(0, 3.3, 0), suit_hi)
	var buckle := Shapes.cylinder(_body, 0.3, 0.1, Vector3(0, 3.3, -1.08), _conduit_mat, 6)
	buckle.rotation.x = PI / 2
	# Casque, crête, antennes, visière.
	Shapes.box(_body, Vector3(1.0, 0.5, 1.0), Vector3(0, 6.7, -0.1), suit)
	Shapes.box(_body, Vector3(1.9, 1.5, 1.8), Vector3(0, 7.5, -0.05), suit)
	Shapes.box(_body, Vector3(0.35, 0.7, 1.4), Vector3(0, 8.4, 0), suit_hi)
	Shapes.box(_body, Vector3(1.6, 0.35, 0.1), Vector3(0, VISOR.y, -0.97), _visor_mat)
	for side in [-1.0, 1.0]:
		var ant := Shapes.cylinder(_body, 0.05, 1.1, Vector3(0.8 * side, 8.6, 0), metal, 5)
		ant.rotation.z = -0.45 * side
		Shapes.sphere(_body, 0.09, Vector3(1.05 * side, 9.1, 0), Shapes.glow_mat(Color(1, 0.25, 0.2), 3.0), 6)
	var core := Shapes.box(_body, Vector3(0.75, 0.75, 0.12), CORE + Vector3(0, 0, 0.05), _core_mat)
	core.rotation.z = PI / 4
	var ring := Shapes.cylinder(_body, 0.75, 0.08, CORE + Vector3(0, 0, 0.08), metal, 16)
	ring.rotation.x = PI / 2
	# Fissures lumineuses, une série de plus par phase.
	var crack_mat := Shapes.glow_mat(Color(1.0, 0.55, 0.15), 2.4)
	var spots := [
		[],
		[[Vector3(-1.2, 5.6, -1.03), 0.5], [Vector3(-0.7, 2.0, -0.52), -0.4]],
		[[Vector3(1.1, 5.5, -1.03), -0.7], [Vector3(-2.4, 5.0, -0.48), 0.3]],
		[[Vector3(-0.4, 7.9, -0.93), 0.6], [Vector3(0.9, 1.4, -0.47), 0.5], [Vector3(2.4, 4.4, -0.48), -0.3]],
		[[Vector3(0.6, 4.3, -1.03), 1.2], [Vector3(-0.9, 4.2, -1.03), -1.1], [Vector3(0.5, 8.0, -0.93), -0.4]],
	]
	for p in spots.size():
		var group := Shapes.pivot(_body, Vector3.ZERO)
		for c: Array in spots[p]:
			var seg := Shapes.box(group, Vector3(0.07, 0.6, 0.04), c[0], crack_mat)
			seg.rotation.z = c[1]
		group.visible = false
		_cracks.append(group)

func _ready() -> void:
	super()
	if _final_shortcut:
		_show_cracks()
		if GameState.smoke_test:
			print("[smoke] %s : raccourci phase %d/%d, %.0f PV" % [display_name, phase + 1, phase_count(), hp])

signal escape_started
var pursuing := false
var cinematic := false

func _on_spawn() -> void:
	if not cinematic:
		announce()

func announce() -> void:
	if _final_shortcut:
		EventBus.dialogue_requested.emit(display_name,
			"Tu me trouves déjà à genoux... Peu importe : je t'emporte avec moi dans l'ANNIHILATION.")
	else:
		EventBus.dialogue_requested.emit(display_name,
			"Trente vagues pour arriver jusqu'ici... Je vais éteindre ton univers, une étoile après l'autre.")

func _pace() -> float:
	return 1.0 - 0.1 * phase

func _behaviour(delta: float) -> void:
	if pursuing:
		var level := Village.current
		var here := flat()
		var direction := level.flow_dir(here, mech_flat())
		var step := minf(delta, 0.1 * Engine.time_scale)
		var motion := direction * Mech.BASE_SPEED * PURSUIT_SPEED_RATIO * step
		var moved := level.move_circle(here, motion, WALL_RADIUS)
		position = Vector3(moved.x, position.y, moved.y)
		_face(moved - here, delta)
		return
	if _lunge > 0.0:
		_lunge -= delta
		if distance_to_mech() > 90.0 * PX:
			var origin := flat()
			_chase(delta, speed_mul * LUNGE_SPEED)
			_charge_impact(origin)
	else:
		_keep_range(delta, 240.0)
	_visor_glow = maxf(0.0, _visor_glow - delta)
	_core_glow = maxf(0.0, _core_glow - delta)
	_potion_cd -= delta
	if _potion_cd <= 0.0:
		_potion_cd = POTION_INTERVAL
		_drop_potion()
	_visor_cd -= delta
	if _visor_cd <= 0.0:
		_visor_cd = VISOR_INTERVAL * _pace()
		_visor_shot()
	_blade_cd -= delta
	if _blade_cd <= 0.0:
		_blade_cd = BLADE_INTERVAL * _pace()
		_wrist_blade()
	if phase >= 1:
		_missile_cd -= delta
		if _missile_cd <= 0.0:
			_missile_cd = MISSILE_INTERVAL * _pace()
			_missile_volley()
		_fan_cd -= delta
		if _fan_cd <= 0.0:
			_fan_cd = FAN_INTERVAL * _pace()
			_core_fan()
	if phase >= 2:
		_star_cd -= delta
		if _star_cd <= 0.0:
			_star_cd = STAR_INTERVAL * _pace()
			_core_star(8, 0.0)
		_robot_cd -= delta
		if _robot_cd <= 0.0:
			_robot_cd = ROBOT_INTERVAL * _pace()
			_send_robots()
	if phase >= 3:
		_sweep_cd -= delta
		if _sweep_cd <= 0.0:
			_sweep_cd = SWEEP_INTERVAL * _pace()
			_visor_sweep()
		_collapse_cd -= delta
		if _collapse_cd <= 0.0:
			_collapse_cd = COLLAPSE_INTERVAL * _pace()
			_star_collapse()
	if phase >= 4:
		_cage_cd -= delta
		if _cage_cd <= 0.0:
			_cage_cd = CAGE_INTERVAL * _pace()
			_core_star(12, 0.45)
		_spiral_cd -= delta
		if _spiral_cd <= 0.0:
			_spiral_cd = SPIRAL_INTERVAL * _pace()
			_core_spiral()

func _on_phase_started(new_phase: int) -> void:
	if new_phase > 0:
		_drop_potion()
	_smoke_phase_log(new_phase)
	_show_cracks()
	EventBus.float_text_requested.emit(position + Vector3(0, height + 1.5, 0),
		["", "LE SYMBOLE S'ÉVEILLE", "SURCHARGE", "L'UNIVERS VACILLE", "ANNIHILATION"][new_phase], YELLOW)

func _show_cracks() -> void:
	for p in _cracks.size():
		_cracks[p].visible = p <= phase

func _aim_from(anchor: Vector3) -> float:
	return (mech_flat() - anchor_flat(anchor)).angle()

func _laser(anchor: Vector3, ang: float, dmg: float, windup: float,
		firing := 0.4, width_px := 18.0, sweep := 0.0) -> void:
	var beam := LaserBeam.new()
	beam.source = self
	beam.anchor = anchor
	beam.angle = ang
	beam.damage = dmg
	beam.windup = windup
	beam.firing = firing
	beam.width = width_px * PX
	beam.sweep = sweep
	beam.color = YELLOW
	beam.core_color = YELLOW_CORE
	get_parent().add_child(beam)
	if anchor == VISOR:
		_visor_glow = maxf(_visor_glow, windup + 0.4)
	else:
		_core_glow = maxf(_core_glow, windup + 0.4)

func _visor_shot() -> void:
	_laser(VISOR, _aim_from(VISOR), hit_damage() * 0.55, 0.85)
	if phase >= 2:
		get_tree().create_timer(0.55, false).timeout.connect(func() -> void:
			if alive and mech != null and mech.alive:
				_laser(VISOR, _aim_from(VISOR), hit_damage() * 0.45, 0.6))

func _core_fan() -> void:
	var base := _aim_from(CORE)
	for k in [-1, 0, 1]:
		_laser(CORE, base + 0.32 * k, hit_damage() * 0.45, 0.95)

func _core_star(count: int, spin: float) -> void:
	var offset := randf() * TAU
	for i in count:
		_laser(CORE, offset + TAU * i / count, hit_damage() * 0.4, 1.1,
			0.9 if spin != 0.0 else 0.4, 14.0, spin)

func _visor_sweep() -> void:
	var dir := -1.0 if randf() < 0.5 else 1.0
	_laser(VISOR, _aim_from(VISOR) - 0.9 * dir, hit_damage() * 0.55, 0.9, 1.3, 20.0, 1.4 * dir)

func _star_collapse() -> void:
	for i in 4:
		var at := mech_flat() + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(60.0, 260.0) * PX
		_telegraph_strike(at, 85.0, hit_damage() * 0.5, 0.8 + i * 0.15, YELLOW, 8.0)

func _core_spiral() -> void:
	for i in 10:
		_spiral_angle += 0.27
		_shoot_dir(Vector2.RIGHT.rotated(_spiral_angle + TAU * i / 10.0), 200.0,
			hit_damage() * 0.3, 8.0, YELLOW, "orb", CORE)

func _wrist_blade() -> void:
	var blade := WristBlade.new()
	blade.source = self
	blade.anchor = WRIST
	blade.damage = hit_damage() * 0.7
	blade.windup = 0.55
	blade.color = YELLOW
	get_parent().add_child(blade)
	_lunge = blade.windup

## Missiles lancés vers l'extérieur depuis les épaulières, pour qu'ils
## arrivent en courbe. Un de plus par côté toutes les deux phases.
func _missile_volley() -> void:
	@warning_ignore("integer_division")
	var per_side := 1 + phase / 2
	var fwd := (mech_flat() - flat()).normalized()
	for s in SHOULDERS.size():
		var side := -1.0 if s == 0 else 1.0
		for i in per_side:
			var m := HomingMissile.new()
			m.position = anchor_point(SHOULDERS[s]) + Vector3(0, 0.6, 0)
			m.direction = fwd.rotated(side * (PI / 2 + 0.35 * i) * -1.0)
			m.damage = hit_damage() * 0.35
			m.speed = (220.0 + 15.0 * phase) * PX
			get_parent().add_child(m)

func _send_robots() -> void:
	@warning_ignore("integer_division")
	var count := mini(2 + phase / 2, ROBOT_CAP - _count_of_type("robot"))
	if count <= 0:
		return
	EventBus.float_text_requested.emit(position + Vector3(0, height + 1.5, 0), "ROBOTS !", YELLOW)
	for i in count:
		var robot := DestroyerRobot.new()
		robot.configure({
			"type": "robot", "max_hp": 70.0 + 15.0 * phase, "speed": 75.0 * PX,
			"damage": hit_damage() * 0.2, "radius": 14.0 * PX,
			"color": DestroyerRobot.METAL,
		})
		robot.ball_damage = hit_damage() * 0.18
		robot.mech = mech
		var at := flat() + Vector2.RIGHT.rotated(TAU * i / count + randf() * 0.5) * 100.0 * PX
		if Village.current != null:
			at = Boss.free_spot(at)
		robot.position = Vector3(at.x, 0.0, at.y)
		get_parent().add_child(robot)

## Potion posée sur une case accessible, à distance du mech mais assez près
## pour qu'il la voie arriver.
func _drop_potion() -> void:
	if mech == null or get_tree().get_nodes_in_group("potions").size() >= POTION_CAP:
		return
	var at := mech_flat() + Vector2.RIGHT.rotated(randf() * TAU) * randf_range(POTION_MIN_DIST, POTION_MAX_DIST)
	if Village.current != null:
		at = Boss.free_spot(at)
	var potion := Pickup.potion()
	potion.position = Vector3(at.x, 0.0, at.y)
	get_parent().call_deferred("add_child", potion)

func _animate(delta: float) -> void:
	super(delta)
	if _cape != null:
		_cape.rotation.x = 0.1 + sin(_phase * 0.7) * 0.06 + (0.25 if _lunge > 0.0 else 0.0)
	var heat := float(phase) / 4.0
	var base := YELLOW.lerp(Color(1.0, 0.45, 0.1), heat * 0.6)
	var v := 2.2 + 2.2 * clampf(_visor_glow, 0.0, 1.0)
	_visor_mat.albedo_color = Color(base.r * v, base.g * v, base.b * v)
	var c := 2.0 + 2.4 * clampf(_core_glow, 0.0, 1.0) + 0.4 * sin(_phase * (3.0 + phase))
	_core_mat.albedo_color = Color(base.r * c, base.g * c, base.b * c)
	var w := 0.9 + 0.5 * maxf(0.0, sin(_phase * (4.0 + phase))) * (0.35 + 0.12 * phase)
	_conduit_mat.albedo_color = Color(base.r * w, base.g * w, base.b * w)

func _deals_no_contact_damage() -> bool:
	return pursuing and not sees_mech()

func die() -> void:
	if not alive or pursuing:
		return
	hp = 0
	immune = true
	pursuing = true
	_lunge = 0
	_clear_attacks(true)
	for n in get_parent().get_children():
		if n is DestroyerRobot:
			# Ses robots s'éteignent avec lui, sans rapporter de points.
			n.alive = false
			n.queue_free()
	escape_started.emit()

func finish() -> void:
	if alive and pursuing:
		hide()
		super.die()
