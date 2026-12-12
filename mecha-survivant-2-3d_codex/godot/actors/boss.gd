class_name Boss
extends Enemy
## Base des boss, reprise de `mecha-survivant-2/godot/scenes/bosses/
## boss_base.gd`. Machine à phases : quand la barre tombe à zéro et qu'il
## reste une phase, elle **repart à plein** et les multiplicateurs montent.
##
## Comme dans la v2, **les boss traversent les murs** (des géants dans des
## ruines) : `_chase()` va tout droit, sans champ de distances.
##
## Les attaques se jouent dans le plan XZ, comme la v2 sur l'écran ; les
## chiffres (portées, rayons, vitesses) sont ceux de la v2 en pixels,
## convertis par `PX`. Les points d'où partent les attaques (visière,
## symbole, main) sont des **ancrages** dans le repère du corps (`_body`) :
## `anchor_point()` les place dans le monde en suivant la rotation du boss.
##
## Les télégraphes, rayons et missiles survivent au boss qui les a lancés :
## leurs closures ne capturent que des valeurs, jamais `self` ni le mech.

const PX := Units.PX

var display_name := "Boss"
var phase := 0
var phase_hp: Array[float] = [500.0]
var speed_mul := 1.0
var damage_mul := 1.0
## Couleur de la barre de vie et du marqueur radar.
var bar_color := Color(0.85, 0.3, 0.3)
var charging := false
var _dying := 0.0

func configure_boss(tier: int) -> void:
	is_boss = true
	type_id = "boss"
	radius = 42.0 * PX
	speed = (54.0 + 3.6 * tier) * PX
	damage = 20.0 + 4.0 * tier
	phase_hp = [500.0 + 350.0 * tier]
	max_hp = phase_hp[0]
	hp = max_hp

## Les boss sont modelés à leur taille réelle, sans mise à l'échelle.
func model_scale() -> float:
	return 1.0

func phase_count() -> int:
	return phase_hp.size()

func hp_ratio() -> float:
	return clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)

func hit_damage() -> float:
	return damage * damage_mul

## Un ancrage du corps (repère de `_body`) dans le monde.
func anchor_point(local: Vector3) -> Vector3:
	return _body.to_global(local)

func anchor_flat(local: Vector3) -> Vector2:
	var p := anchor_point(local)
	return Vector2(p.x, p.z)

func _process(delta: float) -> void:
	if _dying > 0.0:
		_dying -= delta
		_body.rotation.x = lerpf(_body.rotation.x, -0.5, delta * 2.0)
		_body.position.y -= delta * height * 0.25
		if _dying <= 0.0:
			queue_free()
		return
	super(delta)

func take_damage(amount: float, at: Vector3) -> void:
	if is_damage_immune():
		return
	AudioManager.sfx("boss_hurt", -16.0, 0.12)
	super(amount, at)

func _on_hp_depleted() -> void:
	if phase + 1 < phase_count():
		advance_phase()
	else:
		die()

func advance_phase() -> void:
	phase += 1
	max_hp = phase_hp[phase]
	hp = max_hp
	speed_mul += 0.15
	damage_mul += 0.2
	immune = false
	EventBus.screen_shake_requested.emit(1.4)
	EventBus.float_text_requested.emit(position + Vector3(0, height + 1.0, 0),
		"PHASE %d" % (phase + 1), Color(1.0, 0.4, 0.35))
	AudioManager.sfx("boss_spawn")
	_on_phase_started(phase)

func _on_phase_started(_new_phase: int) -> void:
	pass

## Mort : la vague se conclut (`boss_defeated`), le corps s'affaisse et
## s'enfonce, puis disparaît.
func die() -> void:
	if not alive:
		return
	_fall()
	EventBus.boss_defeated.emit()

## Mort sans conclure la vague : le leurre et le Robot géant mutant, qui
## attendent une réplique, passent par là.
func _fall() -> void:
	alive = false
	AudioManager.sfx("boss_death")
	EventBus.enemy_died.emit(position + Vector3(0, height * 0.5, 0), color, height)
	EventBus.enemy_killed.emit(type_id, true)
	EventBus.screen_shake_requested.emit(1.6)
	Shapes.burst(get_parent(), position + Vector3(0, height * 0.5, 0), color.lightened(0.3), 50, 14.0, 0.4)
	_dying = 1.2

## Ligne droite, à travers les ruines, bornée à la carte.
func _chase(delta: float, factor: float = 1.0) -> void:
	var here := flat()
	var dir := (mech_flat() - here).normalized()
	var moved := here + dir * speed * factor * delta
	position = Vector3(moved.x, position.y, moved.y)
	_clamp_inside()
	_face(mech_flat() - here, delta)

func _clamp_inside() -> void:
	var v := Village.current
	if v == null:
		return
	var size := v.world_size()
	var m := radius + 2.0
	position.x = clampf(position.x, m, size.x - m)
	position.z = clampf(position.z, m, size.y - m)

## Le boss garde ses distances plutôt que de coller au mech (portée en px).
func _keep_range(delta: float, wanted_px: float) -> void:
	var wanted := wanted_px * PX
	var dist := distance_to_mech()
	if dist > wanted * 1.1:
		_chase(delta, speed_mul)
	elif dist < wanted * 0.7:
		_chase(delta, -speed_mul * 0.8)
	else:
		_face(mech_flat() - flat(), delta)

## Projectile dans une direction du plan XZ. Vitesse et rayon en px.
func _shoot_dir(dir: Vector2, spd_px: float, dmg: float, r_px: float, col: Color,
		kind := "orb", from_local := Vector3.ZERO) -> EnemyProjectile:
	var from := anchor_point(from_local) if from_local != Vector3.ZERO \
		else position + Vector3(0, minf(height * 0.5, 2.5), 0)
	var target_y := Mech.CENTER_HEIGHT
	var to_mech := mech_flat().distance_to(Vector2(from.x, from.z))
	var drop := (target_y - from.y) / maxf(to_mech, 4.0)
	var d3 := Vector3(dir.x, drop, dir.y).normalized()
	var p := EnemyProjectile.new()
	p.setup(from + Vector3(dir.x, 0.0, dir.y) * 0.6, d3, spd_px * PX, dmg, r_px * PX, col, kind)
	p.wall_grace = 0.6
	p.life = 6.0
	get_parent().add_child(p)
	return p

func _shoot_at_mech(spd_px: float, dmg: float, r_px: float, col: Color, kind := "orb") -> void:
	_shoot_dir((mech_flat() - flat()).normalized(), spd_px, dmg, r_px, col, kind)

## Zone d'impact annoncée puis appliquée (rayon en px). Voir l'en-tête : la
## closure ne capture que l'hôte (le monde, qui survit au boss) et des
## valeurs. `blast` ajoute une explosion à l'impact.
func _telegraph_strike(at: Vector2, r_px: float, dmg: float, wait: float,
		col: Color = Color(1.0, 0.4, 0.3), shake_px: float = 12.0, blast: bool = false) -> void:
	var r := r_px * PX
	var tel := Telegraph.new()
	tel.position = Vector3(at.x, 0.0, at.y)
	tel.radius = r
	tel.delay = wait
	tel.color = col
	var host := get_parent()
	var tree := get_tree()
	var shake := shake_px * 0.08
	tel.on_fire = func(origin: Vector2) -> void:
		if blast:
			Blast.spawn(host, origin, r, col)
			AudioManager.sfx("shockwave", -6.0)
		else:
			Shapes.burst(host, Vector3(origin.x, 0.3, origin.y), col, 14, 6.0, 0.2)
		var m := Mech.find(tree)
		if m != null and m.alive and m.flat().distance_to(origin) <= r:
			m.take_damage(dmg)
		EventBus.screen_shake_requested.emit(shake)
	host.add_child(tel)

## Invoque `count` ennemis ordinaires autour de lui, sans dépasser `cap`
## vivants de ce type.
func _summon(type: String, count: int, cap: int = 8) -> void:
	if _count_of_type(type) >= cap:
		return
	var v := Village.current
	for i in count:
		var minion: Enemy = WaveManager.SCRIPTS[type].new()
		minion.configure(EnemyStats.scaled(type, GameState.tier()))
		minion.mech = mech
		var ang := randf() * TAU
		var at := flat() + Vector2.RIGHT.rotated(ang) * 90.0 * PX
		# Le boss peut se tenir dans un mur : l'invocation, elle, n'y passe pas.
		if v != null:
			at = Boss.free_spot(at)
		minion.position = Vector3(at.x, 0.0, at.y)
		minion.rotation.y = randf() * TAU
		get_parent().add_child(minion)

## Centre de la case libre et accessible la plus proche. `nearest_free()`
## rend la position telle quelle quand sa case est libre : un ennemi posé au
## bord d'une case y chevauche le mur voisin et n'en sort plus
## (`move_circle` refuse tout déplacement qui touche encore un mur).
static func free_spot(at: Vector2) -> Vector2:
	var v := Village.current
	if v == null:
		return at
	return v.cell_center(v.cell_of(v.nearest_free(at)))

func _count_of_type(type: String) -> int:
	var n := 0
	for e in get_tree().get_nodes_in_group("enemies"):
		var enemy := e as Enemy
		if enemy != null and enemy.alive and enemy.type_id == type:
			n += 1
	return n

## Point au hasard autour du mech, dans un disque de `r` mètres : remplace la
## « zone visible à l'écran » de la v2 (pluies de météores, de membres).
func _random_near_mech(r: float) -> Vector2:
	return mech_flat() + Vector2.RIGHT.rotated(randf() * TAU) * sqrt(randf()) * r

## Retire du monde les attaques encore en cours : à la mort d'un boss, ses
## rayons et zones ne doivent pas tuer le mech après la victoire.
func _clear_attacks(also_projectiles := false) -> void:
	for n in get_parent().get_children():
		if n is LaserBeam or n is Telegraph or n is ChainFlail or n is WristBlade \
				or n is HomingMissile or n is LightningArc:
			n.queue_free()
		elif also_projectiles and n is EnemyProjectile:
			n.queue_free()

func _smoke_phase_log(new_phase: int) -> void:
	if GameState.smoke_test:
		print("[smoke] %s : phase %d/%d" % [display_name, new_phase + 1, phase_count()])

func _charge_impact(origin: Vector2) -> void:
	if Village.current != null and not origin.is_equal_approx(flat()):
		charging = true
		Village.current.charge_impact(self,origin,flat())
		charging = false
