class_name MutantRobot
extends Boss
## Le Robot géant mutant (vague 30, la dernière ; v2 : `mutant_robot.gd`) :
## un des petits robots du Destructeur qui a muté — même silhouette
## (`DestroyerRobot.build_robot`, agrandie `SCALE` fois), boursouflée
## d'excroissances vertes, plus nombreuses à chaque phase.
##
##   1. trois boules de métal en éventail, laser de visière figé qui explose
##      à son point d'impact (le mech, le premier mur ou le bout de sa
##      portée), éclair d'antenne qui s'accroche (`LightningArc`) ;
##   2. les boules partent en double salve, cadences resserrées ;
##   3. un second éclair suit le premier.
##
## Sa mort passe par une réplique : `boss_defeated` (qui conclut la vague 30,
## donc la partie) attend `dialogue_finished`. La connexion précède
## l'émission : en smoke, la réplique se referme dans l'appel même.

const PHASE_HP: Array[float] = [2400.0, 3000.0, 3600.0]
const SCALE := 3.4
const ANTENNA := Vector3(0.2, 2.06, 0)
const VISOR := Vector3(0, 1.2, -0.45)
const ARM := Vector3(0.62, 1.25, -0.6)
const MUTANT := Color(0.45, 0.95, 0.35)

const BALL_INTERVAL := 3.2
const BALL_SPREAD := 0.26
const BALL_SPEED := 210.0
const BALL_RADIUS := 15.0
const LIGHTNING_INTERVAL := 7.0
const LIGHTNING_WINDUP := 0.95
const VISOR_INTERVAL := 4.4
const VISOR_WINDUP := 1.1
const VISOR_RANGE := 620.0 * Units.PX
const VISOR_BLAST_RADIUS := 78.0 * Units.PX
## Excroissances par phase : position (repère du petit robot) et rayon.
const GROWTHS := [
	[[Vector3(-0.35, 1.25, -0.42), 0.18], [Vector3(0.4, 0.95, -0.3), 0.15], [Vector3(-0.5, 0.8, 0.2), 0.13]],
	[[Vector3(0.1, 1.45, -0.3), 0.15], [Vector3(0.5, 1.4, 0.3), 0.13], [Vector3(-0.2, 0.75, -0.42), 0.12]],
	[[Vector3(-0.5, 1.5, 0.2), 0.18], [Vector3(0.3, 0.8, -0.42), 0.15], [Vector3(-0.55, 1.1, -0.2), 0.14]],
]

var _ball_cd := 1.5
var _lightning_cd := 3.0
var _visor_cd := 2.2
var _arm: Node3D
var _growths: Array[Node3D] = []
var _wind := 0.0

func configure_boss(tier: int) -> void:
	super(tier)
	type_id = "mutant_robot"
	display_name = "Robot géant mutant"
	radius = 54.0 * PX
	speed *= 0.7
	color = Color(0.45, 0.7, 0.4)
	bar_color = MUTANT
	phase_hp = PHASE_HP.duplicate()
	max_hp = phase_hp[0]
	hp = max_hp

func _build_body() -> void:
	height = 2.0 * SCALE
	var robot := Shapes.pivot(_body, Vector3.ZERO)
	robot.scale = Vector3.ONE * SCALE
	_arm = DestroyerRobot.build_robot(self, robot)
	var growth := skin(MUTANT.darkened(0.3), 0.0, 0.4)
	var vein := Shapes.glow_mat(MUTANT, 1.8)
	for p in GROWTHS.size():
		var group := Shapes.pivot(robot, Vector3.ZERO)
		for g: Array in GROWTHS[p]:
			Shapes.sphere(group, g[1], g[0], growth, 10)
			Shapes.sphere(group, g[1] * 0.45, g[0] + Vector3(0, g[1] * 0.4, -g[1] * 0.4), vein, 6)
		group.visible = p == 0
		_growths.append(group)
	for v in [[Vector3(-0.1, 1.15, -0.41), Vector3(-0.38, 0.8, -0.41)],
			[Vector3(0.15, 1.15, -0.41), Vector3(0.4, 1.4, -0.41)]]:
		Shapes.stretch(Shapes.unit_box(robot, vein), robot.to_global(v[0]), robot.to_global(v[1]), 0.14)

func anchor_point(local: Vector3) -> Vector3:
	return _body.to_global(local * SCALE)

func _on_spawn() -> void:
	EventBus.dialogue_requested.emit(display_name,
		"BZZT... Je n'étais qu'un petit robot. Puis j'ai GRANDI.")

func _pace() -> float:
	return 1.0 - 0.12 * phase

func _behaviour(delta: float) -> void:
	_keep_range(delta, 230.0)
	_wind = maxf(0.0, _wind - delta * 3.0)
	_ball_cd -= delta
	if _ball_cd <= 0.0:
		_ball_cd = BALL_INTERVAL * _pace()
		_throw_balls()
		if phase >= 1:
			get_tree().create_timer(0.45, false).timeout.connect(func() -> void:
				if alive and mech != null and mech.alive:
					_throw_balls())
	_visor_cd -= delta
	if _visor_cd <= 0.0:
		_visor_cd = VISOR_INTERVAL * _pace()
		_visor_laser()
	_lightning_cd -= delta
	if _lightning_cd <= 0.0:
		_lightning_cd = LIGHTNING_INTERVAL * _pace()
		_lightning()
		if phase >= 2:
			get_tree().create_timer(LIGHTNING_WINDUP + 0.6, false).timeout.connect(func() -> void:
				if alive and mech != null and mech.alive:
					_lightning())

func _on_phase_started(new_phase: int) -> void:
	_smoke_phase_log(new_phase)
	for p in _growths.size():
		_growths[p].visible = p <= new_phase
	EventBus.float_text_requested.emit(position + Vector3(0, height + 1.5, 0),
		["", "MUTATION", "SURTENSION"][new_phase], MUTANT)

func _throw_balls() -> void:
	_wind = 1.0
	var base := (mech_flat() - anchor_flat(ARM)).angle()
	for k in [-1, 0, 1]:
		var ball := _shoot_dir(Vector2.RIGHT.rotated(base + BALL_SPREAD * k), BALL_SPEED,
			hit_damage() * 0.4, BALL_RADIUS, DestroyerRobot.METAL, "ball", ARM)
		ball.impact_sfx = "bone_sweep"

func _visor_laser() -> void:
	var beam := LaserBeam.new()
	beam.source = self
	beam.anchor = VISOR
	beam.angle = (mech_flat() - anchor_flat(VISOR)).angle()
	beam.damage = hit_damage() * 0.5
	beam.windup = VISOR_WINDUP
	beam.firing = 0.3
	beam.width = 12.0 * PX
	beam.length = VISOR_RANGE
	beam.follow = false
	beam.blast_radius = VISOR_BLAST_RADIUS
	beam.color = DestroyerRobot.EYE
	beam.core_color = Color(1.0, 0.97, 0.7)
	get_parent().add_child(beam)

func _lightning() -> void:
	var arc := LightningArc.new()
	arc.source = self
	arc.anchor = ANTENNA
	arc.target = mech_flat()
	arc.windup = LIGHTNING_WINDUP
	get_parent().add_child(arc)

func _animate(delta: float) -> void:
	super(delta)
	if _arm != null:
		_arm.rotation.x = _wind * 1.5
	for g in _growths:
		g.scale = Vector3.ONE * (1.0 + 0.06 * sin(_phase * 2.0))

## Mort en deux temps : explosions et réplique, puis `boss_defeated` à la
## fermeture de la réplique.
func die() -> void:
	if not alive:
		return
	_clear_attacks(true)
	var host := get_parent()
	var center := flat()
	var tree := get_tree()
	for i in 5:
		var at := center + Vector2(randf_range(-3.0, 3.0), randf_range(-3.0, 3.0))
		tree.create_timer(0.08 * i, false).timeout.connect(func() -> void:
			Blast.spawn(host, at, 3.8, Color(1.0, 0.6, 0.2)))
	Blast.spawn(host, center, 170.0 * PX, MUTANT.lerp(Color(1.0, 0.7, 0.3), 0.6))
	_fall()
	EventBus.dialogue_finished.connect(func() -> void: EventBus.boss_defeated.emit(), CONNECT_ONE_SHOT)
	EventBus.dialogue_requested.emit(display_name,
		"BZZ... KRRT... Tu as gagné... pour l'instant. Mais tu auras affaire à mon patron.")
