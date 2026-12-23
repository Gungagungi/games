class_name World
extends Node2D
## Arène, vagues et combat. La logique est celle de `hells-survivant/game.js`,
## exécutée à pas fixe de 1/60 s : les compteurs de la v1 (en frames) sont
## repris tels quels, seul le rendu suit la fréquence d'affichage.

const TICK := 1.0 / 60.0
const MAX_TICKS_PER_FRAME := 16
## Tuiles de 32 px dessinées en 64 : même texel que les créatures.
const TILE := 64
## 68 cases sur 204. Chaque + marque une case de lave éclairée.
const LAVA_MAP := [
	"..###.....##...##",
	"..#+#....#+#....+",
	"...##.....#..##..",
	"#.....#......#+#.",
	"#+...+........##.",
	"###.........#....",
	".#.........#+#..#",
	"....##......##..+",
	"#..#+#..##.....##",
	"+...#...#+#..#...",
	"..+......#..#+#..",
	".###....#....##..",
]
## Conclave des boss : boss figés pendant l'annonce, écart minimal entre deux
## sprites de boss.
const RUSH_INTRO := 120
## Un boss du Conclave se réveille quand le héros arrive à moins de
## `RUSH_WAKE` px du bord de son sprite, et se rendort au-delà de `RUSH_SLEEP` :
## l'écart évite qu'il clignote entre les deux à la limite.
const RUSH_WAKE := 110.0
const RUSH_SLEEP := 170.0
## L'infobulle ne passe à un autre boss réveillé que s'il est plus proche d'au
## moins cette marge : sans elle, entre deux boss à égale distance, elle
## sauterait de l'un à l'autre à chaque frame.
const RUSH_INSPECT_SWITCH := 40.0
const RUSH_GAP := 6.0
## Anneau d'apparition : centre un peu sous celui de l'arène et demi-axes,
## pour qu'aucun boss ne naisse sous la barre du HUD.
const RUSH_RING_CENTER := Data.ARENA / 2.0 + Vector2(0, 25)
const RUSH_RING := Vector2(330, 175)
## Bande du haut réservée au HUD (barre du Conclave) : un boss n'y monte pas,
## sinon son nom et sa barre de vie passeraient dessous.
const RUSH_HUD_TOP := 60.0

var player: Player
var enemies: Array[Enemy] = []
var projectiles: Array[Projectile] = []
## Flèches de l'Archer infernal (`do_attack`), à part des tirs ennemis.
var arrows: Array[Arrow] = []
## Flèches qui ont touché, relevé du mode smoke.
var arrow_hits := 0
## Fiole de soin au sol, une seule à la fois (voir `_drop_potion`).
var potion: Pickup = null
## Créature cauchemardesque vaincue en Chaos : retirée de `enemies`, elle joue
## sa mort (regard vers le haut, laser géant, désintégration, voir
## `Nightmare.tick_finale`), puis lâche l'Œil corrompu. La victoire attend
## qu'on le ramasse.
var finale: Enemy = null
var eye: Pickup = null
## Mode smoke : attaques esquivées grâce à l'épée corrompue.
var dodged := 0
var wave_intermission := 0
var enemies_to_spawn := 0
var spawn_timer := 0
## Direction imposée par le pilote automatique du mode smoke.
var smoke_dir := Vector2.ZERO
## Conclave des boss : frames d'annonce restantes, frames de combat écoulées,
## nombre de boss et somme de leurs PV à l'apparition (barre du HUD).
var rush_intro := 0
var rush_ticks := 0
var rush_total := 0
var rush_max_hp := 0.0
## Conclave : boss dont l'infobulle s'affiche (voir `_update_inspected`).
var _inspected: Enemy = null
## Créatures nées pendant le parcours de `enemies` (doubles et mini-créatures
## de la Créature cauchemardesque), ajoutées à la fin du tick.
var _spawn_queue: Array[Enemy] = []

var entities: Node2D
## Télégraphes et flaques au sol des attaques de boss, sous les créatures.
var ground_layer: Node2D
var fx_layer: Fx.Layer
var _last_kill_frame := -1
var _last_hit_frame := -1
var _camera: Camera2D
var _acc := 0.0
const Rift = preload("res://scenes/nightmare_rift.gd")
var _rift: Rift
var _shake := 0.0
var _floor_tex: Array[Texture2D] = []
var _lava_tex: Array[Texture2D] = []
var _tiles := PackedInt32Array()
var _lava_cells := {}
var _lava_frame := 0
var _lava_timer := 0.0
var _lava_lights: Array[Fx.Glow] = []
var _cols := 0
var _rows := 0

func _ready() -> void:
	for i in 7:
		_floor_tex.append(load("res://assets/sprites/dungeon/floor_%d.png" % i))
	for i in 4:
		_lava_tex.append(load("res://assets/sprites/dungeon/lava_%d.png" % i))
	_cols = ceili(Data.ARENA.x / TILE)
	_rows = ceili(Data.ARENA.y / TILE)
	_build_ground()

	var dark := CanvasModulate.new()
	dark.color = Color(0.78, 0.71, 0.85)
	add_child(dark)
	_camera = Camera2D.new()
	_camera.anchor_mode = Camera2D.ANCHOR_MODE_FIXED_TOP_LEFT
	_camera.zoom = Data.VIEW / Data.ARENA
	add_child(_camera)
	add_child(preload("res://scenes/seals.gd").new())
	var sparks := preload("res://scenes/sparks.gd").new()
	sparks.bounds = Data.ARENA
	add_child(sparks)
	ground_layer = Node2D.new()
	add_child(ground_layer)
	entities = Node2D.new()
	entities.y_sort_enabled = true
	add_child(entities)
	fx_layer = Fx.Layer.new()
	fx_layer.z_index = 10
	add_child(fx_layer)
	# Hors de `fx_layer`, que `clear_run` vide à chaque partie.
	var tags := BossTags.new()
	tags.world = self
	tags.z_index = 11
	add_child(tags)

	player = Player.new()
	player.position = Data.ARENA / 2.0
	entities.add_child(player)

func _build_ground() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 666
	_tiles.resize(_cols * _rows)
	for i in _tiles.size():
		_tiles[i] = rng.randi_range(0, 2) if rng.randf() < 0.8 else rng.randi_range(3, 6)
	assert(LAVA_MAP.size() == _rows)
	for y in _rows:
		var row: String = LAVA_MAP[y]
		assert(row.length() == _cols)
		for x in _cols:
			if row[x] == ".":
				continue
			_lava_cells[Vector2i(x, y)] = rng.randi_range(0, 3)
			if row[x] == "+":
				var light := Fx.light(Color(1.0, 0.45, 0.1), 2.6, 0.9)
				light.position = (Vector2(x, y) + Vector2.ONE * 0.5) * TILE
				add_child(light)
				_lava_lights.append(light)

func _draw() -> void:
	for y in _rows:
		for x in _cols:
			var cell := Vector2i(x, y)
			var rect := Rect2(x * TILE, y * TILE, TILE, TILE)
			if _lava_cells.has(cell):
				var phase: int = _lava_cells[cell]
				draw_texture_rect(_lava_tex[(phase + _lava_frame) % _lava_tex.size()], rect, false)
			else:
				draw_texture_rect(_floor_tex[_tiles[y * _cols + x]], rect, false)

func _process(delta: float) -> void:
	_lava_timer += delta
	if _lava_timer >= 0.35:
		_lava_timer = 0.0
		_lava_frame += 1
		queue_redraw()
	var now := Time.get_ticks_msec() * 0.004
	for l in _lava_lights:
		l.energy = 0.8 + 0.15 * sin(now + l.position.x)
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 30.0)
		_camera.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake
	else:
		_camera.offset = Vector2.ZERO

	if Game.state != "playing":
		_acc = 0.0
		player.moving = false
		return
	_acc += delta
	var n := 0
	# Arrêt dès la fin de partie : sinon les ticks restants de la frame
	# relanceraient la vague suivante après une victoire gagnée en plein tick
	# (ramassage de l'Œil corrompu).
	while _acc >= TICK and n < MAX_TICKS_PER_FRAME and Game.state == "playing":
		_tick()
		_acc -= TICK
		n += 1
	if n >= MAX_TICKS_PER_FRAME:
		_acc = 0.0

func shake(amount: float) -> void:
	_shake = maxf(_shake, amount)

func current_boss() -> Enemy:
	for e in enemies:
		if e.is_boss:
			return e
	return null

static func boss_name(e: Enemy) -> String:
	return Data.final_boss(e.element)["name"] if e.is_final else Data.BOSS_NAMES[e.element]

## Boss de la vague en cours ou annoncée, "" s'il n'y en a pas. En Chaos, avant
## l'apparition, c'est la tête de file qui est annoncée.
func wave_boss_name() -> String:
	if Game.boss_rush:
		return Data.BOSS_RUSH["name"]
	var boss := current_boss()
	if boss:
		return boss_name(boss)
	if Data.is_final_boss_wave(Game.element, Game.wave):
		return Data.final_boss(Game.element)["name"]
	if not Data.is_boss_wave(Game.wave):
		return ""
	if Game.is_chaos():
		return "" if Game.boss_queue.is_empty() else Data.BOSS_NAMES[Game.boss_queue[0]]
	return Data.BOSS_NAMES[Game.element]

func clear_run() -> void:
	if _rift != null:
		_rift.queue_free()
		_rift = null
	for e in enemies:
		e.queue_free()
	enemies.clear()
	for p in projectiles:
		p.queue_free()
	projectiles.clear()
	for a in arrows:
		a.queue_free()
	arrows.clear()
	if potion != null:
		potion.queue_free()
		potion = null
	if finale != null:
		finale.queue_free()
		finale = null
	if eye != null:
		eye.queue_free()
		eye = null
	fx_layer.idle.clear()
	for layer in [fx_layer, ground_layer]:
		for c: Node in layer.get_children():
			c.queue_free()
	_spawn_queue.clear()

func reset_player() -> void:
	player.max_hp = Save.armor()["hp"]
	player.hp = player.max_hp
	player.position = Data.ARENA / 2.0
	player.burn_timer = 0
	player.bleed_timer = 0
	player.knock_timer = 0
	player.stun_timer = 0
	player.held_by = null
	player.attack_timer = 0
	player.attack_cooldown = 0
	player.facing = Vector2(0, 1)
	player.revive()
	player.refresh_equipment()

func resume_run() -> void:
	var saved := Save.checkpoint
	Game.element = saved.element
	Game.difficulty = saved.difficulty
	Save.hero_class = saved.hero
	start_run(saved.wave, false, saved)

func start_run(start_wave := 1, rush := false, saved := {}) -> void:
	clear_run()
	reset_player()
	Game.wave = start_wave
	wave_intermission = 60
	enemies_to_spawn = 0
	spawn_timer = 0
	Game.run_gold = 0
	Game.boss_rush = rush
	rush_intro = 0
	_inspected = null
	Game.boss_queue.clear()
	if not saved.is_empty():
		Game.boss_queue.assign(saved.queue)
		Game.run_gold = saved.gold
	elif Game.is_chaos():
		for id: String in Data.MOB_ELEMENTS:
			Game.boss_queue.append(id)
		Game.boss_queue.shuffle()
		# Départ en cours de partie (mode smoke) : les boss des vagues déjà
		# passées sont réputés tués.
		for _i in mini((start_wave - 1) / 5, Game.boss_queue.size()):
			Game.boss_queue.pop_front()
	Save.save_wave()
	Game.set_state("playing")
	Audio.play_music("combat")

func _tick() -> void:
	if _rift != null:
		_rift.tick(self)
		if _rift.age >= Rift.DURATION:
			_rift.boss.z_index = 0
			_rift.queue_free()
			_rift = null
		return
	_update_player()
	if Game.state != "playing":
		return
	if finale != null:
		_tick_finale()
	if Game.boss_rush:
		_update_boss_rush()
	elif finale == null and eye == null:
		# Pendant la mort de la Créature et jusqu'au ramassage de l'Œil, pas
		# de vague suivante : la partie est gagnée.
		_update_waves()
		if _rift != null:
			return
	# Pendant l'annonce du Conclave, les boss restent figés en anneau.
	if rush_intro == 0:
		# Conclave : le boss dont l'infobulle s'affiche ne bouge plus, sinon il
		# s'éloignerait et l'infobulle disparaîtrait avec lui. Ses attaques
		# continuent, sur place (charge, ruée et saut compris).
		if Game.boss_rush:
			_update_inspected()
		var frozen: Enemy = inspected_boss()
		var hold := frozen.position if frozen != null else Vector2.ZERO
		_update_enemies()
		if Game.boss_rush and Game.state == "playing":
			_update_rush_awake()
			_wander_bosses()
			if frozen != null:
				frozen.position = hold
			_separate_bosses(frozen)
	_update_potion()
	_update_eye()
	if Game.state == "playing":
		_update_arrows()
	if Game.state == "playing":
		_update_projectiles()

# ---------------------------------------------------------------------------
# Joueur
# ---------------------------------------------------------------------------

func _update_player() -> void:
	var dir := Vector2(Input.get_axis("move_left", "move_right"), Input.get_axis("move_up", "move_down"))
	if dir == Vector2.ZERO:
		dir = Game.touch_dir
	if Game.smoke_test:
		dir = smoke_dir
	if player.knock_timer > 0:
		# Projeté : le joueur ne dirige plus le héros jusqu'à l'arrêt.
		player.knock_timer -= 1
		var k := 1.0 - float(player.knock_timer) / player.knock_time
		player.position = player.knock_from.lerp(player.knock_to, 1.0 - (1.0 - k) * (1.0 - k))
		dir = Vector2.ZERO
	if player.held_by != null:
		# Dans la gueule du Mangeur de soldats ou dans la tornade du Chevalier de
		# cendres : tenu jusqu'à être projeté.
		var h := player.held_by
		if is_instance_valid(h) and enemies.has(h) and h.sp_attack in ["devour_hold", "tornado_spin"]:
			dir = Vector2.ZERO
		else:
			player.held_by = null
	if player.stun_timer > 0:
		player.stun_timer -= 1
		dir = Vector2.ZERO
	player.moving = dir != Vector2.ZERO
	if player.moving:
		dir = dir.normalized()
		player.position += dir * player.speed * Save.speed_mult()
		if player.attack_timer <= 0:
			player.facing = dir
	player.position = player.position.clamp(Vector2.ONE * player.radius, Data.ARENA - Vector2.ONE * player.radius)

	if player.attack_timer > 0:
		player.attack_timer -= 1
	if player.attack_cooldown > 0:
		player.attack_cooldown -= 1
	if player.bleed_timer > 0:
		player.bleed_timer -= 1
		if player.bleed_timer % 30 == 0:
			hit_player(2.0)
	# Laisser défiler le compteur sur la lave pour conserver les dégâts périodiques.
	if harms_player() and finale == null and eye == null and player.burn_timer <= 100 \
			and _lava_cells.has(Vector2i(player.position / TILE)):
		if player.burn_timer == 0:
			hit_player(4.0)
		player.burn_timer = 120 if player.burn_timer == 0 else player.burn_timer + 20
	if player.burn_timer > 0:
		player.burn_timer -= 1
		if player.burn_timer % 20 == 0:
			hit_player(2.0)

func attack_toward(target: Vector2) -> void:
	var to := target - player.position
	if to != Vector2.ZERO:
		player.facing = to.normalized()
	do_attack()

func do_attack() -> void:
	if _rift != null:
		return
	if Game.state != "playing" or player.attack_cooldown > 0 or player.attack_timer > 0 or player.stun_timer > 0:
		return
	var sword := Save.sword()
	var sword_dmg: float = sword["dmg"]
	var sword_range: float = sword["range"]
	player.attack_timer = 14
	player.attack_cooldown = 22
	if Save.is_archer():
		_shoot_arrow(sword_dmg * Data.ARROW_DMG_MULT)
		return
	player.start_swing(sword_range)
	Audio.sfx("attack")
	var facing_angle := player.facing.angle()
	# Copie : un ennemi tué quitte la liste pendant le parcours.
	for e: Enemy in enemies.duplicate():
		var d := e.position - player.position
		if d.length() > sword_range + e.radius:
			continue
		if d.is_zero_approx() or absf(angle_difference(d.angle(), facing_angle)) < PI / 2.2:
			damage_enemy(e, sword_dmg)

## Archer infernal : une flèche dans la direction du héros, à la place du coup
## d'épée. Même cadence que l'épée.
func _shoot_arrow(dmg: float) -> void:
	var a := Arrow.new()
	a.position = player.position + player.facing * 18.0
	a.velocity = player.facing * Data.ARROW_SPEED
	a.dmg = dmg
	a.color = Data.CORRUPT_COLOR if Save.sword_corrupt else Player.SLASH_COLORS[Save.sword_tier]
	entities.add_child(a)
	arrows.append(a)
	Audio.sfx("throw")

## Une flèche touche le premier ennemi sur sa route, puis disparaît ; elle se
## perd au bout de `Data.ARROW_RANGE` ou au bord de l'arène.
func _update_arrows() -> void:
	for i in range(arrows.size() - 1, -1, -1):
		var a := arrows[i]
		a.position += a.velocity
		a.travelled += Data.ARROW_SPEED
		var gone := a.travelled > Data.ARROW_RANGE or a.position.x < 0 or a.position.y < 0 \
			or a.position.x > Data.ARENA.x or a.position.y > Data.ARENA.y
		if not gone:
			for e: Enemy in enemies.duplicate():
				if a.position.distance_to(e.position) < e.radius + Data.ARROW_RADIUS:
					arrow_hits += 1
					damage_enemy(e, a.dmg)
					gone = true
					break
		if gone:
			arrows.remove_at(i)
			a.queue_free()
		if Game.state != "playing":
			return

## Projette le héros jusqu'à `to` en `frames` frames, en ralentissant à
## l'arrivée (champ de force de la Créature cauchemardesque).
func knock_player(to: Vector2, frames: int) -> void:
	if Game.state != "playing" or not harms_player():
		return
	player.knock_from = player.position
	player.knock_to = to.clamp(Vector2.ONE * player.radius, Data.ARENA - Vector2.ONE * player.radius)
	player.knock_time = maxi(frames, 1)
	player.knock_timer = player.knock_time

## Repousse le héros de `dist` px selon `dir` (coups de bouclier, de bâton,
## de tête), sans le sortir de l'arène.
func push_player(dir: Vector2, dist: float, frames: int) -> void:
	knock_player(player.position + dir * dist, frames)

## Étourdit le héros : il ne bouge ni ne frappe pendant `frames` frames.
func stun_player(frames: int) -> void:
	if Game.state != "playing" or not harms_player():
		return
	if player.stun_timer == 0:
		Fx.float_text(fx_layer, player.position + Vector2(0, -player.radius - 30), "Étourdi !", Color("#ffe066"))
	player.stun_timer = maxi(player.stun_timer, frames)

## Faux dans le Conclave des boss : les boss y montrent leurs attaques sans
## jamais blesser le héros (ni dégâts, ni brûlure, ni vol de vie, ni
## projection, ni étourdissement, ni saisie). Seul le héros porte des coups.
static func harms_player() -> bool:
	return not Game.boss_rush

## Épée corrompue : le héros esquive une attaque sur deux d'un monstre
## ordinaire (mini-créatures, monstres invoqués et âmes compris), jamais celle
## d'un boss ni d'un double de la Créature. Vrai si l'attaque est esquivée.
func dodges(from_boss: bool) -> bool:
	if from_boss or not Save.sword_corrupt or not harms_player() or Game.state != "playing":
		return false
	if randf() >= Data.CORRUPT_DODGE:
		return false
	dodged += 1
	Fx.float_text(fx_layer, player.position + Vector2(0, -player.radius - 18), "Esquive", Data.CORRUPT_COLOR)
	return true

func hit_player(raw_dmg: float) -> void:
	if Game.state != "playing" or not harms_player():
		return
	var def: float = Save.armor()["def"]
	var dmg := raw_dmg * (1.0 - def)
	# Bouclier du Gladiateur des enfers, après l'armure.
	if Save.is_gladiator():
		dmg *= 1.0 - Data.GLADIATOR_GUARD
	player.hp -= dmg
	player.hurt()
	shake(2.5)
	Fx.float_text(fx_layer, player.position + Vector2(0, -player.radius - 18), "-%d" % roundi(dmg), Color("#ff4444"))
	Audio.sfx("hit_player")
	if player.hp <= 0.0:
		player.hp = 0.0
		player.die()
		Game.set_state("gameover")
		Audio.stop_music()
		Audio.sfx("game_over", 0.55, 0.0)

# ---------------------------------------------------------------------------
# Vagues et ennemis
# ---------------------------------------------------------------------------

func _update_waves() -> void:
	if wave_intermission > 0:
		wave_intermission -= 1
		if wave_intermission == 0:
			_start_wave()
		return
	if enemies_to_spawn > 0:
		spawn_timer -= 1
		if spawn_timer <= 0:
			var element: String = Data.MOB_ELEMENTS.pick_random() if Game.is_chaos() else Game.element
			_spawn_enemy(element, false, false)
			enemies_to_spawn -= 1
			spawn_timer = 35
	if enemies.is_empty() and enemies_to_spawn == 0 and wave_intermission == 0:
		Game.wave += 1
		Save.save_wave()
		wave_intermission = 90
		Fx.float_text(fx_layer, Data.ARENA / 2.0 - Vector2(0, 40), "Vague %d dans 1,5s" % Game.wave, Color("#ffd23c"), true)

func _start_wave() -> void:
	var is_final := Data.is_final_boss_wave(Game.element, Game.wave)
	var boss_element := Game.element if is_final else _next_boss_element()
	if boss_element != "":
		var boss := _spawn_enemy(boss_element, true, is_final)
		if is_final and Nightmare.handles(boss):
			player.moving = false
			_rift = Rift.new()
			_rift.boss = boss
			_rift.position = Data.ARENA * Vector2(0.75 if player.position.x < Data.ARENA.x / 2 else 0.25, 0.34)
			_rift.z_index = 1
			_rift.material = Fx.unshaded()
			add_child(_rift)
			boss.z_index = 2
			boss.hide()
			_rift.tick(self)
		if Game.smoke_test:
			print("[smoke] vague %d : %s" % [Game.wave, wave_boss_name()])
		enemies_to_spawn = 0
		Audio.play_music("boss")
		Audio.sfx("boss_warning")
		shake(5.0)
	else:
		enemies_to_spawn = Data.enemy_count(Game.wave)
		Audio.play_music("combat")
		Audio.sfx("wave_start")
	spawn_timer = 0
	_drop_potion()

## Élément du boss de cette vague, "" s'il n'y en a pas. En Chaos, le boss
## quitte la file à son apparition : la vague ne finit qu'à sa mort.
func _next_boss_element() -> String:
	if not Data.is_boss_wave(Game.wave):
		return ""
	if Game.is_chaos():
		return "" if Game.boss_queue.is_empty() else Game.boss_queue.pop_front()
	return Game.element

## Une fiole par vague, jamais deux au sol : celle qu'on a laissée traîner tient
## lieu de réserve pour la vague suivante.
func _drop_potion() -> void:
	if potion != null:
		return
	# Une case sèche, même lorsque le héros longe une flaque.
	var choices: Array[Vector2] = []
	var interior := Rect2(Vector2.ZERO, Data.ARENA).grow(-90)
	for y in range(1, _rows - 1):
		for x in range(1, _cols - 1):
			var pos := (Vector2(x, y) + Vector2.ONE * 0.5) * TILE
			if interior.has_point(pos) and not _lava_cells.has(Vector2i(x, y)) \
					and pos.distance_to(player.position) > 140.0:
				choices.append(pos)
	if choices.is_empty():
		return
	potion = Pickup.new()
	potion.position = choices.pick_random()
	entities.add_child(potion)

## Le soin ne se déclenche qu'à PV entamés : à pleine vie, la fiole reste au sol
## plutôt que d'être gâchée en passant dessus.
func _update_potion() -> void:
	if potion == null or Game.state != "playing":
		return
	if player.hp >= player.max_hp:
		return
	if player.position.distance_to(potion.position) > potion.radius + player.radius:
		return
	var healed := minf(player.max_hp * potion.heal_ratio, player.max_hp - player.hp)
	player.hp += healed
	Fx.float_text(fx_layer, player.position + Vector2(0, -player.radius - 18), "+%d PV" % roundi(healed), Color("#5ee06a"))
	Fx.sparks(fx_layer, potion.position, Color("#ff4455"))
	Audio.sfx("purchase", 1.15)
	potion.queue_free()
	potion = null

func _spawn_enemy(element: String, is_boss: bool, is_final: bool) -> Enemy:
	var e := make_enemy(element, is_boss, is_final)
	entities.add_child(e)
	enemies.append(e)
	if BossMoves.handles(e):
		BossMoves.attach_fx(self, e)
	return e

## Crée un monstre aux caractéristiques de la vague en cours, au bord de
## l'arène, sans l'ajouter à la partie (voir `_spawn_enemy`, `queue_spawn`).
func make_enemy(element: String, is_boss: bool, is_final: bool) -> Enemy:
	var diff := Game.diff()
	var elem: Dictionary = Data.ELEMENTS[element]
	var pos := Vector2.ZERO
	match randi() % 4:
		0: pos = Vector2(-30, randf() * Data.ARENA.y)
		1: pos = Vector2(Data.ARENA.x + 30, randf() * Data.ARENA.y)
		2: pos = Vector2(randf() * Data.ARENA.x, -30)
		_: pos = Vector2(randf() * Data.ARENA.x, Data.ARENA.y + 30)

	var wave_growth := 1.0 + Game.wave * 0.08
	# Écart assumé avec la v1 : les PV suivent le niveau de l'épée équipée
	# (`Data.HP_PER_SWORD_TIER`), sinon tout tombait en un ou deux coups une
	# fois la forge au maximum, sans alourdir le début de partie aux poings nus.
	var gear_mult := 1.0 + Save.sword_tier * Data.HP_PER_SWORD_TIER
	var base_hp: float = 18.0 * elem["hp_mult"] * diff["hp_mult"] * wave_growth * gear_mult
	var base_dmg: float = 4.0 * elem["dmg_mult"] * diff["dmg_mult"]
	var base_speed: float = 1.3 * elem["speed_mult"]
	var hp_mult := 24.0 if is_final else (12.0 if is_boss else 1.0)
	var dmg_mult := 2.5 if is_final else (2.0 if is_boss else 1.0)
	var gold_base := 300.0 if is_final else (40.0 if is_boss else 4.0)
	var gold_mult: float = diff["gold_mult"]

	var e := Enemy.new()
	e.position = pos
	e.radius = 42.0 if is_final else (34.0 if is_boss else 15.0)
	e.hp = base_hp * hp_mult
	e.max_hp = e.hp
	e.dmg = base_dmg * dmg_mult
	e.speed = base_speed * 0.7 if is_boss else base_speed
	e.element = element
	e.is_boss = is_boss
	e.is_final = is_final
	e.charge_timer = 180.0 + randf() * 60.0 if is_boss else 0.0
	# Écart assumé avec la v1 (+5 %/vague) : +12 % rend l'équipement de la forge
	# atteignable sans enchaîner les parties.
	e.gold_value = roundi(gold_base * gold_mult * (1.0 + Game.wave * 0.12))
	if is_final and Data.final_boss(element).has("gold"):
		e.gold_value = Data.final_boss(element)["gold"]
	# Première attaque spéciale peu après l'apparition, puis à intervalles
	# irréguliers (`BossMoves._end`).
	e.sp_cooldown = 150 + randi() % 90
	return e

## Tir d'un monstre : brique, trait d'ombre ou épée.
func shoot(from: Vector2, velocity: Vector2, dmg: float, radius: float, brick := false, sword := false, from_boss := true, leaf := false) -> void:
	var p := Projectile.new()
	p.position = from
	p.velocity = velocity
	p.dmg = dmg
	p.radius = radius
	p.leaf = leaf
	p.brick = brick
	p.sword = sword
	p.from_boss = from_boss
	entities.add_child(p)
	projectiles.append(p)

func damage_enemy(e: Enemy, amount: float) -> void:
	# Déjà retiré : un double emporté par la mort du boss pendant le même coup.
	if not enemies.has(e):
		return
	# Le Sbire de l'ombre esquive en s'envolant (Conclave compris, pour qu'on
	# l'y voie faire), et ne se touche pas en vol.
	if e.flight_timer > 0 or BossMoves.evades(self, e):
		return
	# Conclave : on y observe les boss, on ne les combat pas ; les
	# mini-créatures de la Créature cauchemardesque non plus.
	if Game.boss_rush and (_is_bulky(e) or Nightmare.is_chaos_mini(e)):
		Fx.float_text(fx_layer, e.position + Vector2(0, -e.top() - 12), "Invulnérable", Color("#b8b0c8"))
		return
	e.hp -= amount
	e.hit_flash = 8
	Fx.float_text(fx_layer, e.position + Vector2(0, -e.top() - 12), "-%d" % roundi(amount), Color.WHITE)
	Fx.sparks(fx_layer, e.position, e.glow)
	if e.hp <= 0.0:
		_kill_enemy(e)
	elif _last_hit_frame != Engine.get_process_frames():
		_last_hit_frame = Engine.get_process_frames()
		Audio.sfx("hit_enemy")

func _kill_enemy(e: Enemy) -> void:
	enemies.erase(e)
	Save.gold += e.gold_value
	Game.run_gold += e.gold_value
	# Un coup de zone peut tuer tout un groupe. Créditer chaque victime,
	# puis écrire le total une fois les dégâts de la frame résolus.
	if _last_kill_frame != Engine.get_process_frames():
		_last_kill_frame = Engine.get_process_frames()
		Save.write.call_deferred()
		Audio.sfx("enemy_death")
		Audio.sfx("gold")
	Fx.float_text(fx_layer, e.position, "+%d or" % e.gold_value, Color("#ffd23c"))
	Fx.gold_pop(fx_layer, e.position)
	Fx.puff(fx_layer, e.position, e.glow, e.sprite_scale)
	# La Créature, en Chaos, ne se dissout pas tout de suite : elle joue sa mort
	# et lâche l'Œil corrompu (pas dans le Conclave, où elle est invulnérable).
	var dramatic := e.is_final and Nightmare.handles(e) and not Game.boss_rush
	if dramatic:
		_start_finale(e)
	else:
		e.die()
	if e.is_boss:
		shake(7.0)
	if e.is_final:
		# Les doubles et mini-créatures meurent avec la Créature, sans prime.
		for o: Enemy in enemies.duplicate():
			if o.is_clone or o.is_mini:
				enemies.erase(o)
				Fx.puff(fx_layer, o.position, o.glow, o.sprite_scale)
				o.die()
	# Conclave : seule la chute du dernier boss compte, boss finals compris.
	var won := current_boss() == null if Game.boss_rush else e.is_final and not dramatic
	if won and Game.state == "playing":
		_win()

func _win() -> void:
	Game.set_state("victory")
	Audio.stop_music()
	Audio.sfx("victory", 1.0, 0.0)

## Mort de la Créature cauchemardesque : elle quitte `enemies` (plus de coups
## ni d'attaques) mais reste à l'écran le temps de `Nightmare.tick_finale`.
func _start_finale(e: Enemy) -> void:
	finale = e
	e.nm_attack = "finale"
	e.nm_timer = Nightmare.FINALE_TIME
	e.nm_height = 0.0
	e.nm_slide_timer = 0
	e.charging = false
	e.charge_telegraph = 0
	# Une brûlure en cours ne doit pas tuer le héros après sa victoire.
	player.burn_timer = 0
	player.bleed_timer = 0
	Audio.stop_music()
	if Game.smoke_test:
		print("[smoke] la Créature meurt : laser vers le ciel, puis l'Œil corrompu")

func _tick_finale() -> void:
	if not Nightmare.tick_finale(self, finale):
		return
	var pos := finale.position
	finale.queue_free()
	finale = null
	eye = Pickup.new()
	eye.kind = "eye"
	eye.position = pos.clamp(Vector2.ONE * 60.0, Data.ARENA - Vector2.ONE * 60.0)
	entities.add_child(eye)
	Fx.float_text(fx_layer, eye.position + Vector2(0, -70), "L'Œil corrompu tombe !", Data.CORRUPT_COLOR, true)

## L'Œil se ramasse en marchant dessus, une fois tombé au sol : il rejoint la
## sauvegarde et la partie est gagnée.
func _update_eye() -> void:
	if eye == null or Game.state != "playing" or not eye.landed():
		return
	if player.position.distance_to(eye.position) > eye.radius + player.radius:
		return
	Save.eyes += 1
	Save.write()
	Fx.float_text(fx_layer, player.position + Vector2(0, -player.radius - 18), "+1 Œil corrompu", Data.CORRUPT_COLOR, true)
	Fx.sparks(fx_layer, eye.position, Data.CORRUPT_COLOR)
	Audio.sfx("purchase", 0.7)
	eye.queue_free()
	eye = null
	if Game.smoke_test:
		print("[smoke] Œil corrompu ramassé : %d en réserve" % Save.eyes)
	_win()

func queue_spawn(e: Enemy) -> void:
	_spawn_queue.append(e)

func _update_enemies() -> void:
	_tick_enemies()
	for e in _spawn_queue:
		entities.add_child(e)
		enemies.append(e)
	_spawn_queue.clear()

func _tick_enemies() -> void:
	var shoot_mult: float = Game.diff()["shoot_mult"]
	for e in enemies:
		if BossMoves.handles(e):
			BossMoves.tick_hazards(self, e)
			if Game.state != "playing":
				return
		if Game.boss_rush and _rush_resting(e):
			_rest(e)
			continue
		if Nightmare.handles(e):
			if e.hit_flash > 0:
				e.hit_flash -= 1
			Nightmare.tick(self, e)
			if Game.state != "playing":
				return
			continue
		# Par monstre : en Chaos, les éléments se côtoient dans la même vague.
		var elem: Dictionary = Data.ELEMENTS[e.element]
		# Les âmes du Nécromancien sont d'élément Ombre, mais frappent au contact.
		var ranged: bool = elem.get("ranged", false) and not e.is_soul
		var bricks: bool = elem.get("bricks", false)
		var lifesteal: float = elem.get("lifesteal", 0.0)
		var burn: bool = elem.get("burn", false)
		if e.hit_flash > 0:
			e.hit_flash -= 1
		e.face_left = player.position.x < e.position.x

		# Attaque spéciale en cours : le boss ne marche, ne tire ni ne charge.
		if BossMoves.busy(e):
			BossMoves.tick(self, e)
			if Game.state != "playing":
				return
			continue

		if e.is_boss:
			e.charge_timer -= 1.0
			if e.charge_timer <= 0.0 and not e.charging:
				e.charging = true
				e.charge_telegraph = 45
				Audio.sfx("boss_charge")
			if e.charging:
				if e.charge_telegraph > 0:
					e.charge_telegraph -= 1
				else:
					var to_p := player.position - e.position
					var len_p := to_p.length() if to_p.length() > 0.0 else 1.0
					e.position += to_p / len_p * e.speed * 6.0
					e.charge_timer = 180.0 + randf() * 60.0
					e.charging = false
					shake(3.0)
				continue

		var to := player.position - e.position
		var dist := to.length() if to.length() > 0.0 else 1.0
		if BossMoves.handles(e) and BossMoves.try_start(self, e, dist):
			continue

		if e.ash_timer > 0:
			e.ash_timer -= 1
			e.visible = e.ash_timer == 0
		if not e.is_boss and e.element == "violence" and _fly(e, dist):
			if Game.state != "playing":
				return
			continue
		var leaf := not e.is_boss and e.element == "terre"
		if ranged or leaf:
			const PREFERRED := 230.0
			# Conclave : le tireur réveillé reste à sa place, sinon son recul le
			# sortirait aussitôt du rayon où on l'observe.
			if Game.boss_rush:
				pass
			elif dist > PREFERRED + 30.0:
				e.position += to / dist * e.speed
			elif dist < PREFERRED - 30.0:
				# Écart assumé avec la v1 : le recul s'arrête au bord de l'arène,
				# sans quoi un tireur acculé sortait de l'écran pour de bon.
				var margin := Vector2.ONE * e.radius
				e.position = (e.position - to / dist * e.speed).clamp(margin, Data.ARENA - margin)
			if e.shoot_cooldown > 0:
				e.shoot_cooldown -= 1
			elif dist < 420.0:
				var radius := (13.0 if bricks else 10.0) if e.is_boss else (9.0 if bricks else 6.0)
				shoot(e.position, to / dist * (3.2 if bricks else 4.5), e.dmg, radius, bricks, false, _is_bulky(e), leaf)
				e.shoot_cooldown = roundi((55 if e.is_boss else 90) * shoot_mult)
				if bricks:
					Audio.sfx("throw", 0.8)
			continue

		if dist > e.radius + player.radius:
			e.position += to / dist * e.speed
		elif e.attack_cooldown <= 0 and harms_player():
			e.attack_cooldown = 50
			# Esquivé : ni dégâts, ni vol de vie, ni brûlure.
			if not dodges(_is_bulky(e)):
				hit_player(e.dmg)
				if lifesteal > 0.0:
					e.hp = minf(e.max_hp, e.hp + e.dmg * lifesteal)
				if not e.is_boss and e.element == "cendres":
					e.ash_timer = 90
					e.attack_cooldown = 120
					e.hide()
					Fx.float_text(fx_layer, player.position, "Aveuglement", Color("ccd1da"))
				if not e.is_boss and e.element == "sang":
					# Prolonger sans repousser le prochain dégât.
					player.bleed_timer = 150 + (player.bleed_timer + 29) % 30 + 1
				if burn:
					player.burn_timer = 120
		if e.attack_cooldown > 0:
			e.attack_cooldown -= 1
		if Game.state != "playing":
			return

func _fly(e: Enemy, dist: float) -> bool:
	if e.flight_timer == 0:
		if e.flight_delay > 0:
			e.flight_delay -= 1
			return false
		if dist > 265 or not Rect2(Vector2.ZERO, Data.ARENA).has_point(e.position):
			return false
		e.flight_timer = 120
	e.flight_timer -= 1
	var left := e.flight_timer
	if left >= 42:
		e.landing = player.position
		e.position = e.position.move_toward(e.landing, 2.6)
	else:
		e.position = e.position.lerp(e.landing, 1.0 / (left + 1))
	e.nm_height = minf(85.0, maxf(0, e.position.y - 28)) * smoothstep(120, 98, left) * smoothstep(0, 18, left)
	if left == 0:
		e.flight_delay = 240
		e.attack_cooldown = 55
		if harms_player() and player.position.distance_to(e.landing) <= 42 and not dodges(false):
			hit_player(e.dmg)
	return true

func _update_projectiles() -> void:
	for i in range(projectiles.size() - 1, -1, -1):
		var p := projectiles[i]
		p.position += p.velocity
		if p.brick:
			p.spin += 0.18
		if p.position.x < -20 or p.position.x > Data.ARENA.x + 20 or p.position.y < -20 or p.position.y > Data.ARENA.y + 20:
			projectiles.remove_at(i)
			p.queue_free()
			continue
		if p.position.distance_to(player.position) < p.radius + player.radius:
			projectiles.remove_at(i)
			var spark := Color("98ee46") if p.leaf else Color(0.9, 0.9, 1.0) if p.sword else (Color(1, 0.3, 0.1) if p.brick else Color(0.7, 0.35, 1))
			Fx.sparks(fx_layer, p.position, spark)
			p.queue_free()
			if not dodges(p.from_boss):
				hit_player(p.dmg)
			if Game.state != "playing":
				return

# ---------------------------------------------------------------------------
# Conclave des boss
# ---------------------------------------------------------------------------

## Niveau spécial : tous les boss en même temps, disposés en anneau autour du
## héros, à observer plutôt qu'à combattre. Chacun rôde à sa place, se réveille
## quand le héros l'approche et montre alors ses attaques, sans le blesser ; le
## héros ne peut pas les blesser non plus. Pas de vagues ni de victoire : on en
## sort par P.
func start_boss_rush() -> void:
	start_run(Data.BOSS_RUSH["wave"], true)
	wave_intermission = 0
	rush_intro = RUSH_INTRO
	rush_ticks = 0
	rush_max_hp = 0.0
	var roster := Data.BOSS_RUSH_ROSTER
	var names: Array[String] = []
	for i in roster.size():
		var element: String = roster[i][0]
		var is_final: bool = roster[i][1]
		var e := _spawn_enemy(element, true, is_final)
		# Décalage d'un demi-pas : aucun boss pile en haut, sous la barre du HUD.
		var a := -PI / 2.0 + TAU * (i + 0.5) / roster.size()
		e.position = RUSH_RING_CENTER + Vector2(cos(a), sin(a)) * RUSH_RING
		e.home = e.position
		# Charges étalées : sinon les neuf boss chargeraient presque ensemble.
		e.charge_timer = 120.0 + randf() * 240.0
		Fx.puff(fx_layer, e.position, e.glow, e.sprite_scale)
		rush_max_hp += e.max_hp
		names.append(boss_name(e))
	rush_total = roster.size()
	Audio.play_music("boss")
	if Game.smoke_test:
		print("[smoke] conclave : %d boss — %s" % [rush_total, ", ".join(names)])

func _update_boss_rush() -> void:
	if rush_intro > 0:
		rush_intro -= 1
		if rush_intro == 0:
			Audio.sfx("boss_warning")
			shake(6.0)
		return
	rush_ticks += 1

## Réveille les boss que le héros approche, endort ceux qu'il a quittés. Un boss
## endormi n'attaque pas : il rôde près de sa place (`_rest`). En s'endormant,
## un boss abandonne sa charge, mais finit d'abord son attaque spéciale en
## cours, comme la Créature.
func _update_rush_awake() -> void:
	for e in enemies:
		if not _is_bulky(e):
			continue
		if e.home == Vector2.INF:
			e.home = e.position
		var gap := _rush_gap(e)
		if e.rush_awake and gap > RUSH_SLEEP:
			e.rush_awake = false
			if not Nightmare.handles(e):
				e.charging = false
				e.charge_telegraph = 0
		elif not e.rush_awake and gap < RUSH_WAKE:
			e.rush_awake = true
			# Une démonstration rapide : première attaque peu après le réveil.
			e.charge_timer = minf(e.charge_timer, 60.0 + randf() * 60.0)
			e.shoot_cooldown = mini(e.shoot_cooldown, 20)
			e.nm_cooldown = mini(e.nm_cooldown, 30)
			e.sp_cooldown = mini(e.sp_cooldown, 40 + randi() % 40)

func _rush_resting(e: Enemy) -> bool:
	if not _is_bulky(e) or e.rush_awake:
		return false
	return e.nm_attack == "" if Nightmare.handles(e) else not e.charging and not BossMoves.busy(e)

## Boss endormi du Conclave : il revient vers sa place et y décrit une petite
## boucle, propre à chacun, sans rien tenter contre le héros.
func _rest(e: Enemy) -> void:
	if e.hit_flash > 0:
		e.hit_flash -= 1
	if e.attack_cooldown > 0:
		e.attack_cooldown -= 1
	var phase := float(e.get_instance_id() % 628) * 0.01
	var t := rush_ticks * 0.012 + phase
	var target := e.home + Vector2(cos(t), sin(t * 1.3)) * 22.0
	var to := target - e.position
	var step := minf(e.speed * 0.6, to.length())
	if step > 0.01:
		e.position += to.normalized() * step
		e.face_left = to.x < 0.0

## Pas de côté autour du héros, dont le sens s'inverse lentement et diffère
## d'un boss à l'autre : les boss réveillés rôdent au lieu de converger en tas.
func _wander_bosses() -> void:
	for e in enemies:
		# La Créature cauchemardesque se déplace par ses propres attaques
		# (saut, ruée, laser) : un pas de côté les fausserait.
		if not e.is_boss or not e.rush_awake or e.charging or BossMoves.busy(e) or Nightmare.handles(e):
			continue
		var to := player.position - e.position
		if to == Vector2.ZERO:
			continue
		var phase := float(e.get_instance_id() % 628) * 0.01
		var side := sin(rush_ticks * 0.008 + phase)
		e.position += to.normalized().orthogonal() * side * e.speed * 0.8

## Boss dont l'infobulle s'affiche, figé le temps qu'on la lise.
func inspected_boss() -> Enemy:
	if not Game.boss_rush or Game.state != "playing":
		return null
	return _inspected

## Choisit le boss de l'infobulle, une fois par tick : le plus proche des boss
## réveillés, mais celui qu'on regarde déjà le reste tant qu'il est éveillé et
## qu'aucun autre n'est plus proche de `RUSH_INSPECT_SWITCH`.
func _update_inspected() -> void:
	if _inspected != null and not (enemies.has(_inspected) and _inspected.rush_awake):
		_inspected = null
	var best: Enemy = null
	var best_d := INF
	for e in enemies:
		if e.is_boss and e.rush_awake:
			var d := _rush_gap(e)
			if d < best_d:
				best_d = d
				best = e
	if _inspected == null or (best != _inspected and best_d + RUSH_INSPECT_SWITCH < _rush_gap(_inspected)):
		_inspected = best

## Distance du héros au bord du sprite d'un boss.
func _rush_gap(e: Enemy) -> float:
	return e.position.distance_to(player.position) - e.top()

## Écarte deux boss dont les sprites se chevauchent. La distance minimale suit
## la taille du sprite (`top()`), pas la hitbox de la v1, bien plus petite :
## c'est ce qui garde chaque boss lisible. Quelques passes suffisent à résorber
## les chevauchements en chaîne autour du héros.
func _separate_bosses(frozen: Enemy = null) -> void:
	var bosses: Array[Enemy] = []
	for e in enemies:
		if _is_bulky(e):
			bosses.append(e)
	for _pass in 4:
		for i in bosses.size():
			for j in range(i + 1, bosses.size()):
				var a := bosses[i]
				var b := bosses[j]
				var min_d := a.top() + b.top() + RUSH_GAP
				var d := b.position - a.position
				var len := d.length()
				if len >= min_d:
					continue
				var n := d / len if len > 0.01 else Vector2.RIGHT.rotated(randf() * TAU)
				var push := (min_d - len) / 2.0
				# Le boss figé ne cède pas : l'autre recule de tout l'écart.
				if a == frozen:
					b.position += n * push * 2.0
				elif b == frozen:
					a.position -= n * push * 2.0
				else:
					a.position -= n * push
					b.position += n * push
		for e in bosses:
			if e == frozen:
				continue
			var lo := Vector2(e.top(), e.top() + RUSH_HUD_TOP)
			e.position = e.position.clamp(lo, Data.ARENA - Vector2.ONE * e.top())

## Pire chevauchement entre deux sprites de boss, en pixels ; négatif, c'est
## l'écart entre les deux boss les plus proches (−RUSH_GAP quand ils se
## touchent à la limite). Mesuré par le mode smoke pour vérifier la séparation.
func boss_overlap() -> float:
	var worst := -INF
	for i in enemies.size():
		var a := enemies[i]
		if not _is_bulky(a):
			continue
		for j in range(i + 1, enemies.size()):
			var b := enemies[j]
			if _is_bulky(b):
				worst = maxf(worst, a.top() + b.top() - a.position.distance_to(b.position))
	return worst

## Séparés entre eux dans le Conclave : les boss, et les doubles de la
## Créature cauchemardesque, qui ont une taille de boss sans en être.
static func _is_bulky(e: Enemy) -> bool:
	return e.is_boss or e.is_clone
