class_name Enemy
extends Node2D
## Monstre ou boss. Les champs reprennent l'objet ennemi de la v1 ; la logique
## (déplacement, tir, charge) vit dans `World`. Ici, uniquement le visuel :
## balancement, flash de coup, télégraphe de charge, aura d'élément, dissolution.

const SHADER := preload("res://shaders/sprite.gdshader")
const DISSOLVE_TIME := 0.5
const SOUL_GLOW := Color(0.45, 1.0, 0.65)

var radius := 15.0
var hp := 1.0
var max_hp := 1.0
var dmg := 1.0
var speed := 1.0
var element := "sang"
var is_boss := false
var is_final := false
var attack_cooldown := 0
var shoot_cooldown := 60
var hit_flash := 0
var charge_timer := 0.0
var charging := false
var charge_telegraph := 0
var gold_value := 0
var face_left := false
## Double de la Créature cauchemardesque (voir `Nightmare`) : mêmes attaques,
## sauf le laser, l'invocation et le dédoublement.
var is_clone := false
## Mini-créature invoquée par la Créature : monstre de mêlée ordinaire.
var is_mini := false
## Âme lancée par le Nécromancien Putréfié : monstre de mêlée fragile qui
## traque le héros (aussi `is_mini` : elle meurt avec lui).
var is_soul := false
## Conclave : place du boss sur l'anneau, autour de laquelle il rôde tant que
## le héros ne l'approche pas (`World._update_rush_awake`).
var home := Vector2.INF
var rush_awake := false

# État des attaques de la Créature cauchemardesque, piloté par `Nightmare`.
## Attaque en cours ("" : elle marche sur le héros) et frames restantes.
var nm_attack := ""
var nm_timer := 0
var nm_cooldown := 120
var nm_last := ""
var nm_hit := false
var nm_dir := Vector2.RIGHT
var nm_lash: Array[Vector2] = []
var nm_from := Vector2.ZERO
var nm_target := Vector2.ZERO
## Hauteur du saut (ou du plongeon de la Créature infernale) : décale le
## sprite, pas la position au sol.
var nm_height := 0.0
var nm_splits := 0
var nm_slide := Vector2.ZERO
var nm_slide_timer := 0
## Enragée à 25 % de PV : plus grande (`sprite_scale`, `radius`), plus forte.
var nm_enraged := false

# Attaques spéciales des autres boss, pilotées par `BossMoves`.
## Attaque en cours ("" : logique commune de `World`), frames restantes et
## frames écoulées depuis son début.
var sp_attack := ""
var sp_timer := 0
var sp_age := 0
var sp_cooldown := 150
var sp_last := ""
var sp_hit := false
var sp_hit2 := false
var sp_dir := Vector2.RIGHT
## Point d'ancrage de l'attaque (cible de la morsure, pied de l'arbre…).
var sp_origin := Vector2.ZERO
## Points visés : arbres qui jaillissent, éclaboussures, invocations.
var sp_points: Array[Vector2] = []
## Flaques de sang du Golem : position (x, y) et frames restantes (z).
var puddles: Array[Vector3] = []
## Brouillard du Chevalier de cendres : frames restantes. Il est invisible tant
## qu'il dure (à peine visible dans le Conclave, où on l'observe).
var ash_timer := 0
var flight_timer := 0
var flight_delay := 60
var landing := Vector2.ZERO
var fog_timer := 0
## Sbire de l'ombre : frames avant de pouvoir de nouveau esquiver un coup en
## s'envolant (`BossMoves.evades`).
var fly_cooldown := 0

var sprite_scale := 1.0
## Échelle de naissance : `sprite_scale` peut grandir ensuite (rage).
var base_scale := 1.0
var glow := Color.WHITE
var _sprite: Sprite2D
var _mat: ShaderMaterial
var _aura: CPUParticles2D
var _light: Fx.Glow
var _t := 0.0
var _dying := 0.0

func _ready() -> void:
	var elem: Dictionary = Data.ELEMENTS[element]
	glow = elem["glow"]
	var key: String = Data.final_boss(element)["sprite"] if is_final else (elem["boss_sprite"] if is_boss else elem["sprite"])
	if is_soul:
		key = "lost_soul"
		glow = SOUL_GLOW
	# Texel ×2 comme le héros et le sol ; la hitbox (`radius`) reste celle de la v1.
	sprite_scale = 4.0 if is_final else (3.0 if is_boss or is_clone else 2.0)
	base_scale = sprite_scale
	_t = randf() * TAU
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("outline_color", glow)
	if is_boss or is_clone or is_soul or element in ["feu", "ombre", "destruction"]:
		_light = Fx.light(glow, 0.7 * sprite_scale, 0.8)
		add_child(_light)
	var balrog := is_boss and element == "feu" and not is_final
	if balrog:
		# Ailes et crinière derrière le sprite, épée devant.
		_add_balrog_fx(false)
	_sprite = Sprite2D.new()
	_sprite.texture = load("res://assets/sprites/monsters/%s.png" % key)
	_sprite.material = _mat
	_sprite.scale = Vector2.ONE * sprite_scale
	add_child(_sprite)
	if is_clone:
		# Double un peu spectral, pour le distinguer de l'original.
		_sprite.modulate = Color(0.8, 0.75, 1.0, 0.78)
	elif is_soul:
		_sprite.modulate = Color(1, 1, 1, 0.85)
	if balrog:
		_add_balrog_fx(true)
	_aura = Fx.element_aura(element, sprite_scale)
	add_child(_aura)
	if Nightmare.handles(self):
		var body := NightmareFx.new()
		body.enemy = self
		body.material = Fx.unshaded()
		body.z_index = 5
		add_child(body)
		var beam := NightmareFx.new()
		beam.enemy = self
		beam.beam = true
		beam.material = Fx.additive()
		beam.z_index = 6
		add_child(beam)

func _add_balrog_fx(front: bool) -> void:
	var fx := BalrogFx.new()
	fx.enemy = self
	fx.front = front
	fx.material = Fx.unshaded()
	add_child(fx)

func top() -> float:
	return 14.0 * sprite_scale

## Œil de la Créature cauchemardesque, d'où part le laser (coordonnées de
## l'arène). Repéré sur le sprite 32×32 : texel (13,5 ; 11), soit 2,5 à gauche
## et 5 au-dessus du centre, en miroir quand le sprite est retourné.
func eye_position() -> Vector2:
	return position + eye_offset()

func eye_offset() -> Vector2:
	return Vector2(2.5 if face_left else -2.5, -5.0) * sprite_scale - Vector2(0, nm_height)

## Base des tentacules, sous le corps (coordonnées locales).
func tentacle_root() -> Vector2:
	return Vector2(0, 5.0 * sprite_scale - nm_height)

func die() -> void:
	_dying = 0.001
	nm_attack = ""
	nm_height = 0.0
	sp_attack = ""
	puddles.clear()
	# Le brouillard tombe avec lui : on le voit se dissoudre.
	fog_timer = 0
	modulate.a = 1.0
	_aura.emitting = false

func _process(delta: float) -> void:
	_t += delta
	if _dying > 0.0:
		_dying += delta
		_mat.set_shader_parameter("flash", 0.0)
		_mat.set_shader_parameter("dissolve", clampf(_dying / DISSOLVE_TIME, 0.0, 1.0))
		if _light:
			_light.energy = maxf(0.0, _light.energy - delta * 3.0)
		if _dying >= DISSOLVE_TIME:
			queue_free()
		queue_redraw()
		return
	var veil := 1.0
	if fog_timer > 0:
		veil = 0.3 if Game.boss_rush else 0.0
	modulate.a = move_toward(modulate.a, veil, delta * 3.0)
	if nm_attack == "finale":
		_animate_finale()
		queue_redraw()
		return
	# Enragée : teinte rouge sang, pour la distinguer de ses doubles.
	_sprite.self_modulate = Color(1, 0.62, 0.62) if nm_enraged else Color.WHITE
	var bob_speed := 7.0 + speed * 2.0
	_sprite.position = Vector2(0, -absf(sin(_t * bob_speed)) * 1.5 * sprite_scale)
	_sprite.rotation = sin(_t * bob_speed) * 0.04
	_sprite.flip_h = face_left
	if nm_height > 0.0:
		_sprite.position.y -= nm_height
	elif nm_attack == "jump_crouch":
		# Accroupie avant le saut : écrasée et tremblante.
		_sprite.scale = Vector2(1.1, 0.88) * sprite_scale
	elif nm_attack in ["split", "summon", "field_aim", "enrage"] or sp_attack in ["devour_hold", "raise", "souls"]:
		_sprite.position.x += randf_range(-1.5, 1.5) * sprite_scale
	_mat.set_shader_parameter("flash", 0.85 if hit_flash > 0 else 0.0)
	if charging and charge_telegraph > 0:
		_mat.set_shader_parameter("outline", 0.6 + 0.4 * sin(_t * 30.0))
		_sprite.position.x += randf_range(-1.0, 1.0) * sprite_scale
		_sprite.scale = Vector2.ONE * sprite_scale * (1.0 + 0.06 * sin(_t * 30.0))
		if _light:
			_light.energy = 1.6
	elif nm_attack in ["split", "summon", "laser_aim", "laser", "field_aim", "enrage"] or BossMoves.telegraphing(self):
		_mat.set_shader_parameter("outline", 0.6 + 0.4 * sin(_t * 24.0))
		# Le Golem de sang se gonfle avant de projeter ses éclaboussures.
		var swell := 1.0
		if sp_attack == "splash_aim":
			swell += 0.15 * (1.0 - float(sp_timer) / BossMoves.SPLASH_AIM)
		_sprite.scale = Vector2.ONE * sprite_scale * swell
		if sp_attack == "plunge_aim":
			# La Créature infernale se ramasse avant de s'envoler.
			var f := 1.0 - float(sp_timer) / BossMoves.PLUNGE_AIM
			_sprite.scale = Vector2(1.0 + 0.1 * f, 1.0 - 0.14 * f) * sprite_scale
			_sprite.position.y += 0.14 * f * 16.0 * sprite_scale
		if _light:
			_light.energy = 1.4
	else:
		_mat.set_shader_parameter("outline", 0.45 if is_boss or is_clone else 0.0)
		if nm_attack != "jump_crouch":
			_sprite.scale = Vector2.ONE * sprite_scale
		if _light:
			_light.energy = 0.8 + 0.1 * sin(_t * 6.0)
	queue_redraw()

## Mort de la Créature (voir `Nightmare.tick_finale`) : elle se dresse et
## s'étire vers le ciel en tremblant, tire son laser, puis se désintègre.
func _animate_finale() -> void:
	var age := float(Nightmare.finale_age(self))
	var look := clampf(age / Nightmare.FINALE_LOOK, 0.0, 1.0)
	var fade := clampf((age - Nightmare.FINALE_LOOK - Nightmare.FINALE_BEAM) / Nightmare.FINALE_FADE, 0.0, 1.0)
	_sprite.flip_h = face_left
	_sprite.rotation = 0.0
	_sprite.position = Vector2(randf_range(-1.0, 1.0) * look * sprite_scale, -3.0 * look * sprite_scale)
	_sprite.scale = Vector2(1.0 - 0.08 * look, 1.0 + 0.15 * look) * sprite_scale
	_sprite.self_modulate = Color.WHITE
	_mat.set_shader_parameter("flash", 0.6 if fade == 0.0 and age > Nightmare.FINALE_LOOK and int(age) % 8 < 3 else 0.0)
	_mat.set_shader_parameter("outline", (0.6 + 0.4 * sin(_t * 30.0)) * (1.0 - fade))
	_mat.set_shader_parameter("dissolve", fade)
	_aura.emitting = fade == 0.0
	if _light:
		_light.energy = 2.0 * (1.0 - fade)

func _draw() -> void:
	draw_set_transform(Vector2(0, 12.0 * sprite_scale), 0.0, Vector2(1.0, 0.35))
	# En saut, l'ombre reste au sol et rétrécit avec la hauteur.
	var lift := clampf(1.0 - nm_height / 220.0, 0.4, 1.0)
	var shade := 0.45
	if nm_attack == "finale":
		shade *= 1.0 - clampf(float(Nightmare.finale_age(self) - Nightmare.FINALE_LOOK - Nightmare.FINALE_BEAM) / Nightmare.FINALE_FADE, 0.0, 1.0)
	draw_circle(Vector2.ZERO, 11.0 * sprite_scale * lift, Color(0, 0, 0, shade))
	draw_set_transform(Vector2.ZERO)
	if _dying > 0.0 or is_boss:
		return
	var w := radius * 2.2
	if flight_timer > 0 and flight_timer <= 42:
		draw_circle(landing - position, 42, Color(1, 0.18, 0, 0.18))
		draw_arc(landing - position, 42, 0, TAU, 40, Color("ffad47"), 2)
		draw_arc(landing - position, flight_timer, 0, TAU, 40, Color("ff4822"), 2)
	var y := -top() - 8.0 - nm_height
	draw_rect(Rect2(-w / 2.0 - 1.0, y - 1.0, w + 2.0, 6.0), Color(0, 0, 0, 0.8))
	draw_rect(Rect2(-w / 2.0, y, w * clampf(hp / max_hp, 0.0, 1.0), 4.0), glow)

## Visuel des attaques de la Créature cauchemardesque. Deux instances par
## créature : tentacules et télégraphes en mélange normal (le violet sombre
## disparaîtrait en additif), laser et onde de choc en additif.
class NightmareFx extends Node2D:
	const BODY := Color(0.32, 0.05, 0.38)
	const RIM := Color(0.95, 0.3, 0.8)
	const BEAM := Color(1.0, 0.25, 0.75)
	var enemy: Enemy
	var beam := false
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var e := enemy
		if e._dying > 0.0:
			return
		var k := float(e.nm_timer)
		if beam:
			_draw_beam(e, k)
			return
		var root := e.tentacle_root()
		match e.nm_attack:
			"lash_aim":
				var a := 0.25 + 0.35 * absf(sin(_t * 18.0))
				for d: Vector2 in e.nm_lash:
					_dashed(root, root + d * Nightmare.LASH_LEN, Color(RIM, a), 3.0)
			"lash":
				var reach := Nightmare.lash_reach(e)
				for d: Vector2 in e.nm_lash:
					_tentacle(root, d, reach, 16.0, _t * 14.0)
			"sweep_aim":
				var f := 1.0 - k / Nightmare.SWEEP_AIM
				draw_circle(root, Nightmare.SWEEP_R * f, Color(RIM, 0.18))
				draw_arc(root, Nightmare.SWEEP_R, 0.0, TAU, 48, Color(RIM, 0.5 + 0.4 * sin(_t * 30.0)), 3.0)
			"sweep":
				var f := 1.0 - k / Nightmare.SWEEP_TIME
				for i in 8:
					var d := Vector2.from_angle(TAU * i / 8.0 + f * 2.5)
					_tentacle(root, d, Nightmare.SWEEP_R * sin(f * PI), 14.0, _t * 18.0 + i)
			"jump":
				# Point d'impact : là où l'onde partira.
				var target := e.nm_target - e.position
				var f := 1.0 - k / Nightmare.JUMP_AIR
				draw_arc(target, Nightmare.WAVE_R * 0.25, 0.0, TAU, 40, Color(RIM, 0.3 + 0.5 * f), 3.0)
				draw_circle(target, 26.0 + 30.0 * f, Color(RIM, 0.15 + 0.2 * f))

	func _draw_beam(e: Enemy, k: float) -> void:
		var eye := e.eye_offset()
		match e.nm_attack:
			"finale":
				_draw_finale(e, eye)
			"laser_aim":
				var locked := k <= Nightmare.LASER_LOCK
				var a := (0.9 if int(_t * 20.0) % 2 == 0 else 0.4) if locked else 0.35
				draw_line(eye, eye + e.nm_dir * Nightmare.LASER_LEN, Color(BEAM, a), 3.0 if locked else 1.5)
				draw_circle(eye, 6.0 + 10.0 * (1.0 - k / Nightmare.LASER_AIM), Color(BEAM, 0.8))
			"laser":
				var end := eye + e.nm_dir * Nightmare.LASER_LEN
				var pulse := 1.0 + 0.15 * sin(_t * 50.0)
				# Ouverture puis extinction du rayon sur quelques frames.
				var open := clampf(minf(Nightmare.LASER_FIRE - k, k) / 6.0, 0.0, 1.0)
				draw_line(eye, end, Color(BEAM, 0.35), 46.0 * pulse * open)
				draw_line(eye, end, Color(BEAM, 0.8), 26.0 * pulse * open)
				draw_line(eye, end, Color(1, 0.9, 1, 1), 9.0 * open)
				draw_circle(eye, 22.0 * pulse * open, Color(BEAM, 0.9))
				draw_circle(eye, 10.0 * open, Color.WHITE)
			"field_aim":
				# La sphère gonfle jusqu'à sa taille finale, de plus en plus vive.
				var f := 1.0 - k / Nightmare.FIELD_AIM
				var c := Vector2(0, -4.0 * e.sprite_scale)
				var pulse := 0.5 + 0.5 * sin(_t * (12.0 + 30.0 * f))
				draw_circle(c, Nightmare.FIELD_R * f, Color(BEAM, 0.08 + 0.12 * f))
				draw_arc(c, Nightmare.FIELD_R * f, 0.0, TAU, 64, Color(1, 0.85, 1, 0.3 + 0.5 * f), 3.0)
				# Limite de la zone touchée, dès le début : le temps de sortir.
				draw_arc(c, Nightmare.FIELD_R, 0.0, TAU, 64, Color(BEAM, 0.25 + 0.35 * pulse), 2.0)
			"field":
				var f := 1.0 - k / Nightmare.FIELD_TIME
				var c := Vector2(0, -4.0 * e.sprite_scale)
				var r := Nightmare.FIELD_R * (1.0 + 0.25 * f)
				draw_circle(c, r, Color(BEAM, 0.35 * (1.0 - f)))
				draw_arc(c, r, 0.0, TAU, 64, Color(BEAM, 0.8 * (1.0 - f)), 18.0 * (1.0 - f) + 2.0)
				draw_arc(c, r, 0.0, TAU, 64, Color(1, 0.9, 1, 1.0 - f), 4.0)
			"shockwave":
				var r := Nightmare.wave_radius(e)
				var a := k / Nightmare.WAVE_TIME
				var c := Vector2(0, 6.0 * e.sprite_scale)
				draw_arc(c, r, 0.0, TAU, 64, Color(BEAM, 0.35 * a + 0.2), Nightmare.WAVE_HALF * 2.2)
				draw_arc(c, r, 0.0, TAU, 64, Color(1, 0.85, 1, a), 4.0)

	## Mort de la Créature : l'œil se charge en regardant le ciel, puis crache un
	## laser géant à la verticale, qui s'éteint quand elle se désintègre.
	func _draw_finale(e: Enemy, eye: Vector2) -> void:
		var age := float(Nightmare.finale_age(e))
		var look := Nightmare.FINALE_LOOK
		var stop := Nightmare.FINALE_LOOK + Nightmare.FINALE_BEAM + 20
		# L'œil remonte un peu : elle lève les yeux.
		eye += Vector2(0, -3.0 * e.sprite_scale * clampf(age / look, 0.0, 1.0))
		if age < look:
			var f := age / look
			draw_circle(eye, 6.0 + 22.0 * f, Color(BEAM, 0.35 + 0.5 * f))
			draw_circle(eye, 3.0 + 8.0 * f, Color(1, 0.9, 1, f))
			return
		if age >= stop:
			return
		var open := clampf(minf(age - look, stop - age) / 10.0, 0.0, 1.0)
		var pulse := 1.0 + 0.12 * sin(_t * 45.0)
		var sky := Vector2(eye.x, -2000.0)
		draw_line(eye, sky, Color(BEAM, 0.25), 150.0 * pulse * open)
		draw_line(eye, sky, Color(BEAM, 0.6), 90.0 * pulse * open)
		draw_line(eye, sky, Color(1, 0.85, 1, 0.95), 36.0 * pulse * open)
		draw_line(eye, sky, Color.WHITE, 12.0 * open)
		draw_circle(eye, 60.0 * pulse * open, Color(BEAM, 0.7))
		draw_circle(eye, 28.0 * open, Color.WHITE)

	## Tentacule ondulé et effilé, de `from` sur `length` selon `dir`.
	func _tentacle(from: Vector2, dir: Vector2, length: float, width: float, phase: float) -> void:
		if length < 2.0:
			return
		const N := 14
		var normal := dir.orthogonal()
		var pts := PackedVector2Array()
		for i in N + 1:
			var f := float(i) / N
			pts.append(from + dir * length * f + normal * sin(f * 9.0 - phase) * 9.0 * f)
		for pass_rim in [true, false]:
			for i in N:
				var w := width * (1.0 - 0.8 * float(i) / N)
				var col := RIM if pass_rim else BODY
				var ww := w + 4.0 if pass_rim else w
				draw_line(pts[i], pts[i + 1], col, ww)
				draw_circle(pts[i + 1], ww / 2.0, col)
		draw_circle(pts[N], width * 0.35, RIM)

	func _dashed(a: Vector2, b: Vector2, col: Color, width: float) -> void:
		var n := int(a.distance_to(b) / 18.0)
		for i in range(0, n, 2):
			draw_line(a.lerp(b, float(i) / n), a.lerp(b, float(i + 1) / n), col, width)

## Créature infernale (boss Feu), dessinée en balrog : ailes de ténèbres
## bordées de feu et crinière de flammes derrière le sprite, épée ardente devant. Le sprite du pack est une
## image fixe : tout le reste est dessiné ici et suit son balancement, sa
## hauteur de vol (`nm_height`) et son plongeon (`BossMoves`). En texels du
## sprite 32×32, multipliés par `sprite_scale`.
class BalrogFx extends Node2D:
	const SWORD := preload("res://assets/sprites/fx/fire_sword.png")
	## Poignée de l'épée sur l'icône : la lame part vers le haut à gauche.
	const GRIP := Vector2(23, 23)
	const SWORD_SCALE := 2.6
	const MEMBRANE := Color(0.09, 0.02, 0.02, 0.94)
	const BONE := Color(0.32, 0.07, 0.03)
	const FIRE := Color(1.0, 0.38, 0.05)
	const FLARE := Color(1.0, 0.85, 0.3)
	## Aile droite repliée : épaule, coude, pointe, puis le bord festonné.
	const WING := [Vector2(3, -6), Vector2(13, -17), Vector2(25, -13), Vector2(21, -7),
		Vector2(23, -1), Vector2(18, -3), Vector2(17, 3), Vector2(13, -1), Vector2(10, 2), Vector2(6, -1)]
	## Doigts de l'aile, du coude vers le bord.
	const FINGERS := [2, 4, 6, 8]
	var enemy: Enemy
	var front := false
	var _t := 0.0

	func _process(delta: float) -> void:
		_t += delta
		queue_redraw()

	func _draw() -> void:
		var e := enemy
		var alpha := 1.0 - clampf(e._dying / Enemy.DISSOLVE_TIME, 0.0, 1.0)
		if alpha <= 0.0:
			return
		modulate.a = alpha
		if front:
			_draw_sword(e)
		else:
			_draw_wings(e)
			_draw_mane(e)

	## Battement : lent au repos, ample en vol.
	func _flap(e: Enemy) -> float:
		match e.sp_attack:
			"plunge_aim":
				return -0.35 * (1.0 - float(e.sp_timer) / BossMoves.PLUNGE_AIM)
			"plunge_rise", "plunge_hover":
				return sin(_t * 11.0) * 0.4
			"plunge_dive":
				return 0.45
		return sin(_t * 2.6) * 0.1

	func _spread(e: Enemy) -> float:
		return 1.25 if e.sp_attack.begins_with("plunge") and e.sp_attack != "plunge_strike" else 1.1

	func _draw_wings(e: Enemy) -> void:
		var k := e.sprite_scale
		var base := e._sprite.position
		var flap := _flap(e)
		var spread := _spread(e)
		for s: float in [-1.0, 1.0]:
			var shoulder := base + Vector2(s * WING[0].x, WING[0].y) * k
			var pts := PackedVector2Array()
			for v: Vector2 in WING:
				var rel := (Vector2(s * v.x, v.y) - Vector2(s * WING[0].x, WING[0].y)) * k * spread
				pts.append(shoulder + rel.rotated(s * flap))
			draw_colored_polygon(pts, MEMBRANE)
			for i: int in FINGERS:
				draw_line(pts[1], pts[i], BONE, 2.5)
			draw_line(pts[0], pts[1], BONE, 4.0)
			draw_line(pts[1], pts[2], BONE, 3.0)
			var rim := pts.duplicate()
			rim.append(pts[0])
			var pulse := 0.6 + 0.4 * sin(_t * 9.0 + s)
			draw_polyline(rim, Color(FIRE, 0.75 * pulse), 2.5)
			# Langues de feu le long du bord d'attaque.
			for j in 7:
				var f := (j + 0.5) / 7.0
				var at := pts[0].lerp(pts[1], f * 2.0) if f < 0.5 else pts[1].lerp(pts[2], f * 2.0 - 1.0)
				var h := (7.0 + 5.0 * sin(_t * 17.0 + j * 2.1 + s * 3.0)) * k * 0.45
				_tongue(at, h, 4.0 * k * 0.4, 0.8)

	## Crinière de flammes qui monte derrière la tête et les cornes.
	func _draw_mane(e: Enemy) -> void:
		var k := e.sprite_scale
		var head := e._sprite.position + Vector2(0, -11) * k
		for j in 9:
			var x := (j - 4.0) * 1.6 * k
			var h := (9.0 + 4.0 * sin(_t * 13.0 + j * 1.3) + 3.0 * sin(_t * 7.0 + j)) * k * (1.0 - absf(j - 4.0) * 0.1)
			_tongue(head + Vector2(x, absf(j - 4.0) * 1.2 * k), h, 2.2 * k, 0.9)

	func _tongue(at: Vector2, h: float, w: float, a: float) -> void:
		var sway := sin(_t * 6.0 + at.x * 0.05) * w * 0.6
		draw_colored_polygon(PackedVector2Array([at + Vector2(-w, 0), at + Vector2(w, 0), at + Vector2(sway, -h)]), Color(FIRE, 0.85 * a))
		draw_colored_polygon(PackedVector2Array([at + Vector2(-w * 0.5, 0), at + Vector2(w * 0.5, 0), at + Vector2(sway * 0.6, -h * 0.55)]), Color(FLARE, 0.9 * a))

	## Épée ardente : levée au repos, brandie au-dessus de la tête avant le
	## plongeon, pointe en bas pendant la chute, plantée dans le sol à l'impact.
	func _draw_sword(e: Enemy) -> void:
		var k := e.sprite_scale
		var side := -1.0 if e.face_left else 1.0
		var hand := e._sprite.position + Vector2(side * 10.0, 5.0) * k
		var dir := Vector2.from_angle(-PI / 2.0 + side * (0.55 + sin(_t * 2.2) * 0.08))
		match e.sp_attack:
			"plunge_aim", "plunge_rise", "plunge_hover":
				hand = e._sprite.position + Vector2(side * 6.0, -6.0) * k
				dir = Vector2.from_angle(-PI / 2.0 + side * (0.15 + sin(_t * 8.0) * 0.06))
			"plunge_dive":
				hand = e._sprite.position + Vector2(side * 3.0, 6.0) * k
				dir = Vector2.DOWN
			"plunge_strike":
				# Lame enfoncée dans le sol devant lui, garde à hauteur de main.
				hand = e._sprite.position + Vector2(side * 9.0, 2.0) * k
				dir = Vector2.DOWN.rotated(-side * 0.12)
		var glow := 0.55 + 0.25 * sin(_t * 14.0)
		var blade := SWORD.get_size().length() * 0.62 * SWORD_SCALE
		for i in 5:
			var pos := hand + dir * blade * (0.25 + 0.17 * i)
			draw_circle(pos, (11.0 - i) * 1.4, Color(FIRE, 0.18 * glow))
		draw_set_transform(hand, dir.angle() + 3.0 * PI / 4.0, Vector2.ONE * SWORD_SCALE)
		draw_texture(SWORD, -GRIP)
		draw_set_transform(Vector2.ZERO)
		for i in 3:
			var f := fposmod(_t * 2.5 + i / 3.0, 1.0)
			var pos := hand + dir * blade * lerpf(0.3, 1.0, _hash(i + floorf(_t * 2.5 + i / 3.0)))
			_tongue(pos + Vector2(0, -f * 10.0), 10.0 * (1.0 - f) + 4.0, 3.0, 1.0 - f)

	static func _hash(x: float) -> float:
		return fposmod(sin(x * 12.9898) * 43758.5453, 1.0)
