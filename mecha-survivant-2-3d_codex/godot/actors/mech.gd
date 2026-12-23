class_name Mech
extends Node3D
## Le mech du joueur. Stats et règles de `mecha-survivant-2/godot/scenes/
## player/player.gd` (dash à endurance, bouclier régénérant, embrasement,
## salve en éventail, onde de choc), converties en mètres.
##
## Deux parties qui tournent indépendamment :
## - les jambes s'orientent dans le sens de la marche ;
## - le torse (et ses deux canons) suit la caméra, donc la visée.
## Pas de physique : `step()` renvoie le déplacement voulu, `main.gd` le fait
## glisser le long des murs (`Village.move_circle`).
##
## Skins (`Skins`) : couleurs et pièces du modèle (`apply_skin`), et bonus de
## stats appliqués à chaque remise à zéro (`reset_stats`). Le skin 1 garde les
## stats de la v2 à l'identique ; les constantes ci-dessous sont ses valeurs,
## les variables `dash_*`, `aoe_*`… celles du skin équipé.

const PX := Units.PX
const BASE_SPEED := 156.0 * PX
const DASH_SPEED := 540.0 * PX
const DASH_DURATION := 8.0 / 60.0
const DASH_COOLDOWN := 45.0 / 60.0
const DASH_INVULN := 10.0 / 60.0
const DASH_COST := 25.0
const STAMINA_REGEN := 18.0
const SHIELD_REGEN := 15.0
const SHIELD_REGEN_DELAY := 2.0
const AOE_COOLDOWN := 5.0
const AOE_RADIUS := 140.0 * PX
const AOE_DAMAGE := 60.0
const HIT_INVULN := 0.5
const SALVO_SPREAD := deg_to_rad(9.0)
const RADIUS := 1.0
## Centre du corps, visé par les projectiles ennemis.
const CENTER_HEIGHT := 1.9
const HEIGHT := 3.4

var pilot: Node3D
var pistol: Node3D
var max_hp := 100.0
var hp := 100.0
var max_stamina := 100.0
var stamina := 100.0
var shield_max := 0.0
var shield := 0.0
var speed := BASE_SPEED
var bullet_damage := 12.0
var fire_interval := 24.0 / 60.0
var multi_shot := 1
var aoe_unlocked := false

# Stats que le skin module (valeurs de la v2 pour le skin 1).
var skin_index := 0
var dash_cooldown := DASH_COOLDOWN
var dash_invuln := DASH_INVULN
var dash_cost := DASH_COST
var stamina_regen := STAMINA_REGEN
var shield_regen := SHIELD_REGEN
var aoe_cooldown := AOE_COOLDOWN
var aoe_radius := AOE_RADIUS
var aoe_damage := AOE_DAMAGE
var hp_regen := 0.0
var burn_factor := 1.0

var invuln := 0.0
var burn_time := 0.0
var burn_dps := 0.0
var dash_cd := 0.0
var aoe_cd := 0.0
var fire_cd := 0.0
var since_damage := 0.0
var alive := true
var immortal := false

var move_dir := Vector3.ZERO  ## direction voulue, longueur 0..1
var aim_yaw := 0.0

var _dash_time := 0.0
var _dash_dir := Vector3.ZERO

var legs: Node3D
var torso: Node3D
var _leg_pivots: Array[Node3D] = []
var _muzzles: Array[Node3D] = []
var _cannons: Array[Node3D] = []
var _flashes: Array[MeshInstance3D] = []
var _hull_mat: StandardMaterial3D
var _shield_mat: StandardMaterial3D
var _shield_bubble: MeshInstance3D
var _thrusters: CPUParticles3D
var _burn_fx: CPUParticles3D
var _walk_phase := 0.0
var _muzzle_i := 0
var _hurt_flash := 0.0
var _shield_flash := 0.0
var _recoil: Array[float] = [0.0, 0.0]
var _flash_t: Array[float] = [0.0, 0.0]
var _spinners: Array[Node3D] = []
var _halo: Node3D
var _lamp: SpotLight3D

## Le mech du joueur, s'il y en a un dans l'arbre.
static func find(tree: SceneTree) -> Mech:
	return tree.get_first_node_in_group("player") as Mech

func flat() -> Vector2:
	return Vector2(position.x, position.z)

func _ready() -> void:
	add_to_group("player")
	skin_index = Progress.skin
	_build()

## Change l'apparence du mech. `silhouette` : un skin verrouillé, vu dans le
## garage en ombre noire.
func apply_skin(index: int, silhouette := false) -> void:
	if pilot != null:
		pilot.queue_free()
		pilot = null
		pistol = null
	for n in [legs, torso, _burn_fx, _shield_bubble]:
		if n != null:
			remove_child(n)
			n.queue_free()
	_leg_pivots.clear()
	_muzzles.clear()
	_cannons.clear()
	_flashes.clear()
	_spinners.clear()
	_halo = null
	_build(Skins.get_skin(index), silhouette)

func _build(sk: Dictionary = {}, silhouette := false) -> void:
	if sk.is_empty():
		sk = Skins.get_skin(skin_index)
	var parts: Array = sk.get("parts", [])
	var hull_c: Color = sk["hull"]
	var dark_c: Color = sk["dark"]
	var accent_c: Color = sk["accent"]
	var glow_c: Color = sk["glow"]
	if silhouette:
		hull_c = Color(0.05, 0.05, 0.06)
		dark_c = Color(0.02, 0.02, 0.03)
		accent_c = Color(0.07, 0.07, 0.08)
		glow_c = Color(0.12, 0.12, 0.14)
	_hull_mat = Shapes.mat(hull_c, 0.6, 0.45)
	# Émission toujours allumée, noire au repos (voir `Enemy._ready()`).
	_hull_mat.rim_enabled = not silhouette
	_hull_mat.rim = 0.48
	_hull_mat.rim_tint = 0.35
	_hull_mat.emission_enabled = true
	_hull_mat.emission = Color.BLACK
	var dark := Shapes.mat(dark_c, 0.5, 0.6)
	var accent := Shapes.mat(accent_c, 0.3, 0.5)
	var cockpit := Shapes.glow_mat(glow_c, 2.0 if not silhouette else 1.0)
	var vent := Shapes.glow_mat(Color(1.0, 0.45, 0.1) if not silhouette else glow_c, 1.6)

	const Armor = preload("res://actors/armor.gd")
	var armor := Armor.new(hull_c, accent_c)
	if not silhouette:
		Armor.brushed(_hull_mat)
		Armor.brushed(accent)
	legs = Shapes.pivot(self, Vector3.ZERO)
	Shapes.box(legs, Vector3(1.5, 0.45, 0.9), Vector3(0, 1.75, 0), dark)
	for side in [-1.0, 1.0]:
		var hip := Shapes.pivot(legs, Vector3(0.62 * side, 1.7, 0))
		Shapes.box(hip, Vector3(0.48, 0.95, 0.6), Vector3(0, -0.45, 0), _hull_mat)
		Shapes.box(hip, Vector3(0.42, 0.85, 0.5), Vector3(0, -1.15, 0.08), dark)
		Shapes.box(hip, Vector3(0.3, 0.3, 0.3), Vector3(0, -0.85, -0.3), accent)
		Shapes.box(hip, Vector3(0.62, 0.18, 1.0), Vector3(0, -1.6, -0.12), _hull_mat)
		Shapes.box(hip, Vector3(0.5, 0.12, 0.3), Vector3(0, -1.62, 0.42), dark)  # éperon arrière
		if "knee" in parts:
			Shapes.box(hip, Vector3(0.5, 0.4, 0.12), Vector3(0, -0.85, -0.48), _hull_mat)
		if "tank" in parts:
			Shapes.box(hip, Vector3(0.8, 0.35, 1.3), Vector3(0, -1.5, -0.1), dark)
			Shapes.box(hip, Vector3(0.6, 0.7, 0.66), Vector3(0, -1.0, 0.04), accent)
		Shapes.box(hip, Vector3(0.52, 0.37, 0.58), Vector3(0, -1.26, 0.06), _hull_mat)
		Shapes.box(hip, Vector3(0.55, 0.07, 0.61), Vector3(0, -1.36, 0.06), accent)
		Shapes.box(hip, Vector3(0.59, 0.17, 0.32), Vector3(0, -1.48, -0.43), dark)
		var joint := Shapes.cylinder(hip, 0.22, 0.57, Vector3(0,-0.83,0), dark, 8)
		joint.rotation.z = PI / 2
		Shapes.cylinder(joint, 0.14, 0.6, Vector3.ZERO, accent, 8)
		if not silhouette:
			armor.leg(hip, side)
		_leg_pivots.append(hip)

	if not silhouette:
		armor.waist(legs)
	torso = Shapes.pivot(self, Vector3(0, 2.0, 0))
	Shapes.box(torso, Vector3(1.9, 1.05, 1.5), Vector3(0, 0.45, 0), _hull_mat)
	Shapes.box(torso, Vector3(1.4, 0.35, 1.2), Vector3(0, 1.1, 0.05), dark)
	Shapes.box(torso, Vector3(0.94, 0.145, 0.06), Vector3(0, 0.62, -0.965), cockpit)
	Shapes.box(torso, Vector3(1.6, 0.12, 0.3), Vector3(0, 0.95, -0.7), accent)  # bandeau
	Shapes.box(torso, Vector3(1.2, 0.7, 0.5), Vector3(0, 0.55, 0.85), dark)
	# Fentes d'évacuation horizontales : deux carrés lumineux sur le dos se
	# lisaient comme des yeux tournés vers la caméra.
	for k in 3:
		Shapes.box(torso, Vector3(0.8, 0.06, 0.08), Vector3(0, 0.38 + k * 0.15, 1.11), vent)
	# Évents latéraux, optiques et réacteurs assortis au skin.
	for side in [-1, 1]:
		var pod := Shapes.pivot(torso, Vector3(side * 0.77, 0.51, 0.8))
		Shapes.box(pod, Vector3(0.34, 0.94, 0.45), Vector3.ZERO, accent)
		Shapes.box(pod, Vector3(0.24, 0.76, 0.09), Vector3(0, 0, 0.23), dark)
		for j in 3:
			Shapes.box(pod, Vector3(0.17, 0.13, 0.04), Vector3(0, 0.22-j*0.22, 0.29), cockpit)
		Shapes.cylinder(pod, 0.18, 0.23, Vector3(0, -0.54, 0), dark, 8, 0.14)
		Shapes.cylinder(pod, 0.15, 0.08, Vector3(0, -0.67, 0), cockpit, 8)
		var cheek := Shapes.box(torso, Vector3(0.29, 0.68, 0.26), Vector3(side*0.73, 0.54, -0.76), accent)
		cheek.rotation.z = -side * 0.21
		Shapes.box(cheek, Vector3(0.13, 0.29, 0.04), Vector3(0, 0, -0.14), cockpit)
		Shapes.box(torso, Vector3(0.34, 0.09, 0.16), Vector3(side*0.38, 1.12, -0.55), cockpit)
	Shapes.box(torso, Vector3(1.05, 0.08, 0.06), Vector3(0, 0.53, -0.9), dark)
	Shapes.cylinder(torso, 0.04, 0.9, Vector3(0.6, 1.6, 0.3), dark, 6)
	Shapes.sphere(torso, 0.07, Vector3(0.6, 2.07, 0.3), Shapes.glow_mat(Color(1, 0.2, 0.15), 3.0), 6)
	_build_parts(parts, dark, accent, cockpit)
	if not silhouette:
		armor.body(torso, parts)
	for side in [-1.0, 1.0]:
		var arm := Shapes.pivot(torso, Vector3(1.25 * side, 0.45, 0))
		Shapes.box(arm, Vector3(0.6, 0.7, 0.8), Vector3.ZERO, accent)
		if "plates" in parts:
			Shapes.box(arm, Vector3(0.8, 0.18, 1.0), Vector3(0.05 * side, 0.45, 0), _hull_mat)
			Shapes.box(arm, Vector3(0.12, 0.6, 0.9), Vector3(0.38 * side, 0.15, 0), _hull_mat)
		if "spikes" in parts:
			for k in 3:
				var spike := Shapes.cylinder(arm, 0.09, 0.45, Vector3(0.15 * side, 0.55, -0.25 + k * 0.25), accent, 5, 0.0)
				spike.rotation.z = -0.5 * side
		for end in [-1, 1]:
			var plate := Shapes.cylinder(arm, 0.3, 0.08, Vector3(0, 0, end*0.42), dark, 8)
			plate.rotation.x = PI/2
			Shapes.cylinder(plate, 0.21, 0.1, Vector3.ZERO, _hull_mat, 8)
			Shapes.cylinder(plate, 0.105, 0.12, Vector3.ZERO, cockpit, 6)
		if not silhouette:
			armor.shoulder(arm, side, "plates" in parts)
		var cannon := Shapes.pivot(arm, Vector3(0, -0.15, -0.3))
		Shapes.box(cannon, Vector3(0.45, 0.45, 1.3), Vector3(0, 0, -0.4), dark)
		if "gatling" in parts:
			# Canon rotatif : trois tubes autour de l'axe, qui tournent au tir.
			var spin := Shapes.pivot(cannon, Vector3(0, 0, -1.3))
			for k in 3:
				var a := TAU * k / 3.0
				var tube := Shapes.cylinder(spin, 0.07, 1.0, Vector3(cos(a) * 0.13, sin(a) * 0.13, 0), _hull_mat, 6)
				tube.rotation.x = PI / 2
			var collar := Shapes.cylinder(spin, 0.22, 0.12, Vector3(0, 0, -0.3), accent, 8)
			collar.rotation.x = PI / 2
			_spinners.append(spin)
		else:
			var barrel := Shapes.cylinder(cannon, 0.12, 0.9, Vector3(0, 0, -1.3), _hull_mat, 8)
			barrel.rotation.x = PI / 2
		var muzzle := Shapes.pivot(cannon, Vector3(0, 0, -1.8))
		var flash := Shapes.sphere(muzzle, 0.28, Vector3.ZERO, Shapes.glow_mat(Color(1.0, 0.75, 0.3), 3.5), 6)
		flash.visible = false
		flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_flashes.append(flash)
		_muzzles.append(muzzle)
		_cannons.append(cannon)

	Armor.bevel_boxes(legs)
	Armor.bevel_boxes(torso)

	# Phare : la nuit, il éclaire la rue devant le mech.
	_lamp = SpotLight3D.new()
	_lamp.position = Vector3(0, 0.7, -0.9)
	_lamp.light_color = Color(0.75, 0.9, 1.0)
	_lamp.light_energy = 2.2
	_lamp.spot_range = 26.0
	_lamp.spot_angle = 28.0
	_lamp.rotation.x = deg_to_rad(-12.0)
	torso.add_child(_lamp)

	_thrusters = Shapes.flames(torso, Vector3(0, 0.55, 1.15), 0.2, 16, glow_c.lerp(Color(0.4, 0.8, 1.0), 0.5))
	_thrusters.emitting = false
	_burn_fx = Shapes.flames(self, Vector3(0, 2.2, 0), 0.8, 22)
	_burn_fx.emitting = false

	_shield_mat = Shapes.ghost_mat(Color(0.35, 0.7, 1.0, 0.0), true)
	_shield_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_shield_bubble = Shapes.sphere(self, 2.2, Vector3(0, 1.8, 0), _shield_mat, 18)
	_shield_bubble.scale = Vector3(1.0, 1.05, 1.0)
	_shield_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_shield_bubble.visible = false

## Pièces propres aux skins, posées sur le torse (voir `Skins.LIST`).
func _build_parts(parts: Array, dark: Material, accent: Material, glow: Material) -> void:
	if "plates" in parts:
		Shapes.box(torso, Vector3(1.5, 0.6, 0.12), Vector3(0, 0.2, -0.8), _hull_mat)
		for k in 3:
			Shapes.box(torso, Vector3(0.08, 0.08, 0.04), Vector3(-0.5 + k * 0.5, 0.42, -0.87), dark)
	if "pods" in parts:
		for side in [-1.0, 1.0]:
			var pod := Shapes.box(torso, Vector3(0.6, 0.45, 0.8), Vector3(0.85 * side, 1.25, 0.25), dark)
			for k in 4:
				Shapes.box(pod, Vector3(0.12, 0.12, 0.05), Vector3(-0.13 + (k % 2) * 0.26, -0.08 + (k >> 1) * 0.18, -0.41), glow)
	if "crest" in parts:
		Shapes.box(torso, Vector3(0.12, 0.55, 1.1), Vector3(0, 1.5, 0.05), accent)
		Shapes.box(torso, Vector3(0.14, 0.08, 0.9), Vector3(0, 1.8, 0.05), glow)
	if "fins" in parts:
		for side in [-1.0, 1.0]:
			var fin := Shapes.box(torso, Vector3(0.08, 1.2, 0.6), Vector3(0.55 * side, 1.15, 0.95), accent)
			fin.rotation.z = 0.45 * side
			fin.rotation.x = 0.35
			Shapes.box(fin, Vector3(0.1, 1.1, 0.06), Vector3(0, 0, 0.3), glow)
	if "core" in parts:
		Shapes.sphere(torso, 0.22, Vector3(0, 0.15, -0.82), glow, 10)
	if "vents" in parts and not GameState.smoke_test:
		var smoke := Shapes.flames(torso, Vector3(0, 1.0, 0.9), 0.25, 8, Color(0.35, 0.3, 0.3))
		smoke.initial_velocity_max = 1.2
	if "halo" in parts:
		_halo = Shapes.pivot(torso, Vector3(0, 1.4, 1.0))
		var ring := Shapes.ring(_halo, 0.82, glow, 0.0)
		ring.scale = Vector3(0.75, 0.04, 0.75)
		ring.rotation.x = PI / 2

func reset_stats() -> void:
	apply_skin_stats()
	hp = max_hp
	stamina = max_stamina
	shield = shield_max
	invuln = 0.0
	burn_time = 0.0
	burn_dps = 0.0
	_dash_time = 0.0
	dash_cd = 0.0
	aoe_cd = 0.0
	fire_cd = 0.0
	alive = true
	visible = true
	EventBus.player_stats_changed.emit()

## Stats de départ selon le skin équipé : celles de la v2 multipliées par
## les bonus de `Skins.bonuses()`, puis le trait propre aux skins d'élite.
func apply_skin_stats() -> void:
	var b := Skins.bonuses(skin_index)
	var t := str(Skins.get_skin(skin_index).get("trait", ""))
	max_hp = roundf(100.0 * b["hp"])
	max_stamina = 100.0
	shield_max = 0.0
	speed = BASE_SPEED
	bullet_damage = 12.0 * b["damage"]
	fire_interval = 24.0 / 60.0
	multi_shot = 1
	aoe_unlocked = false
	dash_cooldown = DASH_COOLDOWN * b["cooldown"]
	dash_invuln = DASH_INVULN
	dash_cost = DASH_COST
	stamina_regen = STAMINA_REGEN * b["stamina"]
	shield_regen = SHIELD_REGEN
	aoe_cooldown = AOE_COOLDOWN * b["cooldown"]
	aoe_radius = AOE_RADIUS
	aoe_damage = AOE_DAMAGE * b["wave"]
	hp_regen = 0.0
	burn_factor = 1.0
	match t:
		"phase":
			dash_invuln *= 2.0
		"firerate":
			fire_interval *= 0.85
		"shield":
			shield_max = 40.0
		"wide_wave":
			aoe_radius *= 1.3
			aoe_unlocked = true
		"regen":
			hp_regen = 1.5
			burn_factor = 0.5
		"multishot":
			multi_shot = 2
		"light_dash":
			dash_cost *= 0.5
		"fast_wave":
			aoe_cooldown = 3.0 * b["cooldown"]
			aoe_unlocked = true
		"shield_regen":
			shield_max = 30.0
			shield_regen *= 2.0
		"omega":
			multi_shot = 2
			fire_interval *= 0.85

## Le skin équipé change : modèle et stats.
func equip_skin(index: int) -> void:
	skin_index = index
	apply_skin(index)
	reset_stats()

func is_dashing() -> bool:
	return _dash_time > 0.0

func can_dash() -> bool:
	return dash_cd <= 0.0 and stamina >= dash_cost

func center() -> Vector3:
	return position + Vector3(0, 1.0 if pilot else CENTER_HEIGHT, 0)

## Dash dans la direction de marche ; à l'arrêt, droit devant (la v2 au doigt
## gardait aussi le dernier cap : au clavier comme au doigt, en 3D, « devant »
## est toujours lisible).
func try_dash() -> bool:
	if not alive or not can_dash():
		return false
	_dash_dir = move_dir.normalized() if move_dir.length() > 0.1 else Vector3(-sin(aim_yaw), 0, -cos(aim_yaw))
	_dash_time = DASH_DURATION
	dash_cd = dash_cooldown
	invuln = maxf(invuln, dash_invuln)
	stamina -= dash_cost
	AudioManager.sfx("dash", -4.0)
	return true

## Onde de choc prête ? La consomme et renvoie vrai ; les dégâts sont
## appliqués par `main.gd`, qui connaît les ennemis.
func try_shockwave() -> bool:
	if not alive or not aoe_unlocked or aoe_cd > 0.0:
		return false
	aoe_cd = aoe_cooldown
	AudioManager.sfx("shockwave")
	EventBus.screen_shake_requested.emit(1.2)
	return true

## Avance les minuteries et renvoie le déplacement voulu pour cette frame.
func step(delta: float) -> Vector3:
	invuln = maxf(0.0, invuln - delta)
	dash_cd = maxf(0.0, dash_cd - delta)
	aoe_cd = maxf(0.0, aoe_cd - delta)
	fire_cd = maxf(0.0, fire_cd - delta)
	since_damage += delta
	if burn_time > 0.0:
		burn_time = maxf(0.0, burn_time - delta)
		_lose_hp(burn_dps * delta)
	if _dash_time <= 0.0:
		stamina = minf(max_stamina, stamina + stamina_regen * delta)
	if shield_max > 0.0 and since_damage >= SHIELD_REGEN_DELAY:
		shield = minf(shield_max, shield + shield_regen * delta)
	if hp_regen > 0.0 and alive:
		hp = minf(max_hp, hp + hp_regen * delta)
	var motion: Vector3
	if _dash_time > 0.0:
		_dash_time -= delta
		motion = _dash_dir * DASH_SPEED * delta
	else:
		motion = move_dir * speed * delta
	_animate(delta, motion.length() / maxf(delta, 0.0001))
	return motion

func _animate(delta: float, spd: float) -> void:
	torso.rotation.y = lerp_angle(torso.rotation.y, aim_yaw, minf(1.0, delta * 18.0))
	if move_dir.length() > 0.1:
		var target := atan2(-move_dir.x, -move_dir.z)
		# Marche arrière : les jambes restent tournées vers l'avant plutôt que
		# de faire volte-face à chaque pas en arrière.
		if absf(angle_difference(target, aim_yaw)) > PI * 0.6:
			target = target + PI
		legs.rotation.y = lerp_angle(legs.rotation.y, target, minf(1.0, delta * 10.0))
	var amount := clampf(spd / BASE_SPEED, 0.0, 1.0)
	_walk_phase += delta * (4.0 + 6.0 * amount) * (1.0 if amount > 0.05 else 0.0)
	var swing := sin(_walk_phase) * 0.55 * amount
	if pilot:
		pilot.rotation.y = torso.rotation.y
		pilot.get_node("Left").rotation.x = swing
		pilot.get_node("Right").rotation.x = -swing
	_leg_pivots[0].rotation.x = swing
	_leg_pivots[1].rotation.x = -swing
	var bob := absf(cos(_walk_phase)) * 0.12 * amount
	torso.position.y = 2.0 + bob
	legs.position.y = bob * 0.5
	for i in 2:
		_recoil[i] = move_toward(_recoil[i], 0.0, delta * 3.0)
		_cannons[i].position.z = -0.3 + _recoil[i]
		_flash_t[i] = maxf(0.0, _flash_t[i] - delta)
		_flashes[i].visible = _flash_t[i] > 0.0
	for sp in _spinners:
		sp.rotation.z += delta * (2.0 + 30.0 * _recoil[0] + 30.0 * _recoil[1])
	if _halo != null:
		_halo.rotation.z += delta * 1.5
	_thrusters.emitting = is_dashing()
	_burn_fx.emitting = burn_time > 0.0
	_hurt_flash = maxf(_hurt_flash - delta * 4.0, 0.0)
	_hull_mat.emission = Color(1, 0.2, 0.1) * _hurt_flash
	# Bulle de bouclier : à peine visible au repos, vive sous les coups.
	_shield_flash = maxf(_shield_flash - delta * 3.0, 0.0)
	var level := shield / maxf(1.0, shield_max)
	_shield_bubble.visible = shield > 0.5
	_shield_mat.albedo_color.a = 0.02 + 0.04 * level + 0.35 * _shield_flash
	_shield_bubble.rotation.y += delta * 0.6

## Une ou plusieurs salves si la cadence le permet. Chaque salve compte
## `multi_shot` projectiles en éventail (9° entre deux), et part du canon
## suivant. Renvoie la liste des [origine, direction] à créer.
func fire(target: Vector3, delta: float) -> Array:
	if not alive or fire_cd > 0.0 or is_dashing():
		return []
	# `fire_interval` est multiplicatif et sans plafond (v1, v2) : sous une
	# frame, on tire plusieurs salves dans la même frame.
	var salvos := 1
	if fire_interval < delta:
		salvos = mini(20, int(delta / maxf(fire_interval, 0.001)))
	fire_cd = maxf(fire_interval, 0.0) * salvos
	var shots: Array = []
	for s in salvos:
		var muzzle := _muzzles[_muzzle_i]
		_recoil[_muzzle_i] = 0.25
		_flash_t[_muzzle_i] = 0.05
		_muzzle_i = 1 - _muzzle_i
		var origin := pistol.global_position if pilot else muzzle.global_position
		var dir := (target - origin).normalized()
		for i in (1 if pilot else multi_shot):
			var offset := 0.0 if pilot else (i - (multi_shot - 1) * 0.5) * SALVO_SPREAD
			shots.append([origin, dir.rotated(Vector3.UP, offset)])
	AudioManager.sfx("shoot", -14.0)
	return shots

func _lose_hp(amount: float) -> void:
	if immortal:
		return
	hp -= amount
	if hp <= 0.0:
		die()

## Dégâts ordinaires : absorbés par le bouclier, puis les PV. Sans effet
## pendant l'invulnérabilité (dash ou instants qui suivent un coup).
func take_damage(amount: float) -> void:
	if not alive or invuln > 0.0:
		return
	invuln = HIT_INVULN
	since_damage = 0.0
	var left := amount
	if shield > 0.0:
		var absorbed := minf(shield, left)
		shield -= absorbed
		left -= absorbed
		_shield_flash = 1.0
	if left > 0.0:
		_hurt_flash = 1.0
	AudioManager.sfx("player_hurt", -3.0)
	EventBus.screen_shake_requested.emit(0.8)
	EventBus.player_hurt.emit()
	_lose_hp(left)

## Embrasement (squelette de feu) : dégâts continus tant que `burn_time`
## court, sans passer par le bouclier ; seule l'invulnérabilité l'empêche de
## prendre au moment de l'impact.
func ignite(dps: float, duration: float) -> void:
	if not alive or invuln > 0.0:
		return
	burn_dps = dps
	burn_time = maxf(burn_time, duration * burn_factor)

## Dégâts continus d'un effet accroché au mech (éclair du Robot géant
## mutant), appelés à chaque image : pas d'invulnérabilité de coup, pas de
## flash ni de secousse. Avec `through_shield`, le bouclier encaisse d'abord.
func take_dot_damage(amount: float, through_shield := false) -> void:
	if not alive:
		return
	since_damage = 0.0
	var left := amount
	if through_shield and shield > 0.0:
		var absorbed := minf(shield, left)
		shield -= absorbed
		left -= absorbed
	_lose_hp(left)

## Potion de soin : rend des PV et éteint l'embrasement.
func heal(amount: float) -> void:
	if not alive:
		return
	var gained := minf(max_hp, hp + amount) - hp
	hp += gained
	burn_time = 0.0
	EventBus.float_text_requested.emit(position + Vector3(0, HEIGHT + 0.5, 0),
		"+%d PV" % roundi(gained), Color(0.45, 1.0, 0.5))

## Relevé pour un nouveau combat contre le Cristal : pouvoirs conservés.
func revive() -> void:
	alive = true
	visible = true
	hp = max_hp
	shield = shield_max
	stamina = max_stamina
	burn_time = 0.0
	invuln = 1.0
	EventBus.player_stats_changed.emit()

func die() -> void:
	if not alive:
		return
	alive = false
	hp = 0.0
	burn_time = 0.0
	AudioManager.sfx("game_over")
	EventBus.player_died.emit()

func eject() -> void:
	visible = true
	legs.hide()
	torso.hide()
	max_hp = 20
	hp = max_hp
	shield_max = 0
	shield = 0
	hp_regen = 0
	burn_time = 0
	invuln = 1.5
	fire_cd = 0
	fire_interval = minf(fire_interval, 0.16)
	bullet_damage *= multi_shot
	multi_shot = 1
	pilot = Shapes.pivot(self, Vector3.ZERO)
	var suit := Shapes.mat(Color("193349"))
	var armor := Shapes.mat(Color("f08a32"))
	var cyan := Shapes.glow_mat(Color("45edff"), 2.2)
	for side in [-1, 1]:
		var hip := Shapes.pivot(pilot, Vector3(side * 0.14, 0.83, 0))
		hip.name = "Left" if side < 0 else "Right"
		Shapes.box(hip, Vector3(.21,.76,.23), Vector3(0,-.38,0), suit)
		Shapes.box(hip, Vector3(.23,.16,.34), Vector3(0,-.74,-.05), armor)
		Shapes.box(pilot, Vector3(.16,.18,.52), Vector3(.32*side,1.28,-.19), suit)
	Shapes.box(pilot, Vector3(.51,.65,.34), Vector3.UP*1.12, armor)
	Shapes.box(pilot, Vector3(.34,.46,.16), Vector3(0,1.14,.21), suit)
	Shapes.sphere(pilot,.25,Vector3.UP*1.68,suit,12)
	Shapes.box(pilot,Vector3(.4,.1,.12),Vector3(0,1.7,-.19),cyan)
	Shapes.box(pilot,Vector3(.14,.2,.39),Vector3(.32,1.36,-.59),suit)
	pistol = Shapes.pivot(pilot,Vector3(.32,1.36,-.8))
	Shapes.box(pistol,Vector3(.09,.1,.08),Vector3.ZERO,cyan)
	EventBus.player_stats_changed.emit()
