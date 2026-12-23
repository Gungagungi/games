extends Node3D
## Point d'entrée : monde, mech, caméra, vagues, interface, et l'enchaînement
## titre → vague → choix d'un pouvoir → vague suivante → fin (v2 : `main.gd`).
##
## Tout est construit en code ; `main.tscn` ne contient que ce nœud.
##
## Modes de lancement :
##   -- --smoke [--wave=N] [--waves=K]   partie accélérée sans écran, mech
##        immortel en pilote automatique, pouvoirs choisis seuls ; part de la
##        vague N (1 par défaut, avec les pouvoirs qu'on aurait eus) et
##        s'arrête après K vagues conclues (4 par défaut) ou à la victoire.
##        Sort en code 1 si le temps de jeu alloué est dépassé.
##        Avec --mortal, le mech n'est plus immortel : la partie se termine
##        aussi (en succès) quand il tombe — c'est ce qui exerce les dégâts,
##        l'embrasement et la mort, que le smoke ordinaire ne voit jamais.
##        Avec --auto-fire, le pilote marche et oriente la caméra mais ne tire
##        plus lui-même : c'est le tir automatique du joueur qui tire.
##        --destroyer [--destroyer-final] : le niveau spécial (le raccourci
##        PHASE 5 avec --destroyer-final), jusqu'à la gemme dorée.
##        --crystal : l'entraînement contre le Cristal, jusqu'à sa destruction.
##        --skin=N : joue avec le skin N (1 à 20) au lieu du skin de base.
##   index.html?demo           même pilote automatique, à l'écran (captures).
##   index.html?vague=N        commence à la vague N (web, pour les captures).
##   index.html?galerie        les six ennemis alignés devant le mech, figés :
##                             pour juger les silhouettes sur une capture.
##   index.html?galerie&boss   même chose avec les neuf boss.
##   index.html?garage         ouvre le garage dès l'écran-titre.
##   index.html?skin=N         équipe le skin N (aperçu, sans le débloquer).

enum State { TITLE, PLAYING, UPGRADE, PAUSED, OVER }

const Palette := preload("res://ui/palette.gd")
const MOUSE_SENS := 0.0025
const TOUCH_SENS := 0.006
const TOUCH_BUTTON_R := 46.0
## Tir automatique : un ennemi à moins de `ASSIST_CONE` du réticule, ou
## n'importe où à moins de `ASSIST_CLOSE` mètres, est visé tout seul — à
## condition d'être visible.
const ASSIST_CONE := deg_to_rad(12.0)
const ASSIST_RANGE := 45.0
const ASSIST_CLOSE := 12.0
const SMOKE_TIME_SCALE := 6.0
## Temps de jeu (pas d'horloge murale) accordé au smoke par vague à conclure,
## plus un supplément par vague de boss, et le budget du niveau spécial.
const SMOKE_SECONDS_PER_WAVE := 150.0
const SMOKE_SECONDS_PER_BOSS := 300.0
const SMOKE_SECONDS_SPECIAL := 900.0

var state := State.TITLE
var mech: Mech
var camera: CameraRig
var village: Village
var waves: WaveManager
var hud: Hud
var upgrade_screen: UpgradeScreen
var dialogue: DialogueBox
var garage: Garage

const RobotMode = preload("res://systems/robot_mode.gd")
var challenge: RobotMode
var kills := 0
var hurt_vignette := 0.0
## Points de skin gagnés pendant cette partie (le total est dans `Progress`).
var run_points := 0
## "waves", "destroyer", "destroyer_final" ou "crystal".
var _mode := "waves"
## Partie lancée par un raccourci de capture (`?vague=N`) : elle ne compte
## pas pour les skins.
var _debug_start := false
var _garage_on_start := false
var _gallery_bosses := false

# Tactile : gauche = stick de marche, droite = caméra, tir automatique.
var touch_stick_active := false
var touch_stick_origin := Vector2.ZERO
var touch_stick_vec := Vector2.ZERO
var _stick_index := -1
var _look_index := -1
var _look_last := Vector2.ZERO

var _firing := false
## Tir automatique (bascule T / clic droit / bouton TIR) : le mech tire seul
## sur l'ennemi visé ou proche. Allumé d'office au premier toucher, éteint au
## départ à la souris, où l'on tire en maintenant le clic gauche.
var auto_fire := false
var _auto_fire_touch_set := false
var _capture_grace := 0.0
var _start_wave := 1
var _gallery := false
const DestroyerIntro := preload("res://fx/destroyer_intro.gd")
const DestroyerLab := preload("res://world/destroyer_lab.gd")
var _intro: DestroyerIntro
var lab: DestroyerLab
var finale: Node3D
var _panel_cursor := false
var _switch_finger := -1
var _choosing := ""
const Cockpit = preload("res://ui/cockpit.gd")
var _overlay: Control
var _center: CenterContainer
var _shade := ShaderMaterial.new()
var _title: Label
var _subtitle: Label
var _body: Label
var _menu: VBoxContainer
var _banner: Label
var _banner_t := 0.0
var _time := 0.0

var _smoke_waves := 4
var _smoke_mortal := false
var _smoke_cleared := 0
var _smoke_budget := 0.0

func _ready() -> void:
	randomize()
	_read_launch_options()
	_setup_input()
	_build_environment()
	village = Village.new()
	add_child(village)
	village.generate()
	mech = Mech.new()
	add_child(mech)
	mech.position = village.start_position()
	camera = CameraRig.new()
	camera.target = mech
	add_child(camera)
	camera.make_current()
	waves = WaveManager.new()
	waves.world = self
	waves.mech = mech
	waves.camera = camera
	add_child(waves)
	_build_ui()
	EventBus.wave_cleared.connect(_on_wave_cleared)
	EventBus.enemy_killed.connect(_on_enemy_killed)
	EventBus.golden_gem_collected.connect(_on_golden_gem)
	EventBus.crystal_destroyed.connect(_on_crystal_destroyed)
	Progress.skin_unlocked.connect(_on_skin_unlocked)
	garage.preview.connect(func(i: int, dark: bool) -> void: mech.apply_skin(i, dark))
	garage.closed.connect(_show_title)
	EventBus.player_died.connect(_on_player_died)
	EventBus.enemy_died.connect(_on_enemy_died)
	EventBus.player_hurt.connect(func() -> void: hurt_vignette = 1.0)
	EventBus.screen_shake_requested.connect(func(a: float) -> void: camera.shake = maxf(camera.shake, a))
	EventBus.float_text_requested.connect(_on_float_text)
	upgrade_screen.upgrade_chosen.connect(_on_upgrade_chosen)
	camera.follow(0.0)
	if _gallery:
		_show_gallery()
	elif GameState.autopilot:
		_start_game(_mode)
	else:
		AudioManager.play_music("menu")
		_show_title()
		if _garage_on_start:
			_open_garage()

func _read_launch_options() -> void:
	var args := OS.get_cmdline_user_args()
	if "--smoke" in args:
		GameState.smoke_test = true
		GameState.autopilot = true
		Engine.time_scale = SMOKE_TIME_SCALE
		for a in args:
			if a.begins_with("--wave="):
				_start_wave = clampi(int(a.trim_prefix("--wave=")), 1, GameState.FINAL_WAVE)
			elif a.begins_with("--waves="):
				_smoke_waves = maxi(1, int(a.trim_prefix("--waves=")))
			elif a.begins_with("--skin="):
				Progress.skin = clampi(int(a.trim_prefix("--skin=")) - 1, 0, Skins.count() - 1)
		_smoke_mortal = "--mortal" in args
		auto_fire = "--auto-fire" in args
		if "--crystal" in args:
			_mode = "crystal"
		elif "--destroyer" in args:
			_mode = "destroyer_final" if "--destroyer-final" in args else "destroyer"
		if _mode == "waves":
			_smoke_budget = SMOKE_SECONDS_PER_WAVE * _smoke_waves
			for w in range(_start_wave, mini(_start_wave + _smoke_waves, GameState.FINAL_WAVE + 1)):
				if GameState.is_boss_wave(w):
					_smoke_budget += SMOKE_SECONDS_PER_BOSS
			print("[smoke] départ vague %d, %d vague(s) à conclure" % [_start_wave, _smoke_waves])
		else:
			_smoke_budget = SMOKE_SECONDS_SPECIAL
			print("[smoke] mode %s" % _mode)
		if Progress.skin > 0:
			print("[smoke] skin %d : %s" % [Progress.skin + 1, Skins.get_skin(Progress.skin)["name"]])
	if OS.has_feature("web"):
		var search = JavaScriptBridge.eval("window.location.search", true)
		if typeof(search) == TYPE_STRING:
			GameState.autopilot = GameState.autopilot or "demo" in search
			_gallery = "galerie" in search
			_gallery_bosses = _gallery and "boss" in search
			_garage_on_start = "garage" in search
			var m := RegEx.create_from_string("vague=(\\d+)").search(search)
			if m != null:
				_start_wave = clampi(int(m.get_string(1)), 1, GameState.FINAL_WAVE)
				_debug_start = true
			var sk := RegEx.create_from_string("skin=(\\d+)").search(search)
			if sk != null:
				Progress.skin = clampi(int(sk.get_string(1)) - 1, 0, Skins.count() - 1)

# --- Entrées -------------------------------------------------------------

func _setup_input() -> void:
	# Touches physiques : ZQSD sur AZERTY et WASD sur QWERTY sont les mêmes.
	var map := {
		"move_forward": [KEY_W, KEY_UP],
		"move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"dash": [KEY_SHIFT, KEY_SPACE],
		"shockwave": [KEY_F, KEY_E],
		"toggle_fire": [KEY_T],
	}
	for action in map:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for key in map[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = key
			InputMap.action_add_event(action, ev)

func _panel_input(event: InputEvent) -> bool:
	if not camera.cockpit or state != State.PLAYING or not GameState.running:
		return false
	var center := Cockpit.switch_at(get_viewport().get_visible_rect().size)
	if event is InputEventKey and event.physical_keycode == KEY_C and event.pressed and not event.echo:
		_panel_cursor = not _panel_cursor
		_firing = false
		_switch_finger = -1
		if _panel_cursor:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			_capture_mouse()
		return true
	if event is InputEventScreenDrag and event.index == _switch_finger:
		if event.position.distance_to(center)>24:
			_switch_finger = -1
		return true
	if event is InputEventScreenTouch:
		if event.pressed and event.position.distance_to(center)<=24:
			_switch_finger = event.index
			return true
		if not event.pressed and event.index == _switch_finger:
			_switch_finger = -1
			if event.position.distance_to(center)<=24:
				_eject()
			return true
	if event is InputEventMouseMotion and _switch_finger==10000 and event.position.distance_to(center)>24:
		_switch_finger = -1
	if _panel_cursor and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_switch_finger = 10000 if event.position.distance_to(center)<=24 else -1
		else:
			if _switch_finger==10000 and event.position.distance_to(center)<=24:
				_eject()
			_switch_finger = -1
		return true
	return _panel_cursor and event is InputEventMouse

func _unhandled_input(event: InputEvent) -> void:
	if finale != null or _panel_input(event):
		return
	if _intro != null and state == State.PLAYING:
		if event is InputEventKey and event.pressed and not event.echo:
			if event.physical_keycode == KEY_P:
				_back_to_title()
			elif event.keycode == KEY_ESCAPE:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
				_pause()
		return
	if GameState.autopilot:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_touch_input(event)
		return
	# Godot émule une souris à partir des doigts (c'est ce qui fait marcher
	# les boutons de l'écran de pouvoirs) : en jeu, ces clics émulés ne
	# doivent ni tirer ni tourner la caméra.
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if event is InputEventKey and event.pressed:
		GameState.touch_mode = false
		if event.keycode == KEY_Y and not event.echo and state == State.PLAYING and GameState.running:
			_eject()
			return
		if state == State.TITLE and not garage.visible and event.keycode in [KEY_ENTER, KEY_KP_ENTER]:
			_choose_view("waves")
			return
		# P : retour au menu principal depuis la partie, la pause ou l'écran
		# de pouvoirs (touche physique, comme ZQSD). Une réplique ouverte
		# avale la touche pour se fermer : il faut alors appuyer deux fois.
		if event.physical_keycode == KEY_P and not event.echo and in_play():
			get_viewport().set_input_as_handled()
			_back_to_title()
			return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			# Titre et fin de partie : seuls leurs boutons agissent.
			match state:
				State.TITLE, State.OVER:
					return
				State.PAUSED:
					_resume_or_start()
					return
			if state == State.PLAYING and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
				_capture_mouse()
				return
		_firing = event.pressed and state == State.PLAYING
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed \
			and state == State.PLAYING:
		toggle_auto_fire()
	elif event is InputEventMouseMotion and state == State.PLAYING \
			and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		camera.add_look(event.relative.x * MOUSE_SENS, event.relative.y * MOUSE_SENS)
	elif state == State.PLAYING and event.is_action_pressed("dash"):
		mech.try_dash()
	elif state == State.PLAYING and event.is_action_pressed("shockwave"):
		_shockwave()
	elif state == State.PLAYING and event.is_action_pressed("toggle_fire"):
		toggle_auto_fire()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE and state == State.PLAYING:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_pause()

func toggle_auto_fire() -> void:
	if lab != null:
		return
	auto_fire = not auto_fire
	AudioManager.sfx("ui_click", -6.0)
	_show_banner("TIR AUTO : %s" % ("OUI" if auto_fire else "NON"), 1.2)

func _touch_input(event: InputEvent) -> void:
	GameState.touch_mode = true
	if not _auto_fire_touch_set:
		# Au doigt, le tir automatique est le seul moyen de tirer en
		# marchant et en visant à la fois : allumé d'office, une fois.
		_auto_fire_touch_set = true
		auto_fire = true
	var vp := get_viewport().get_visible_rect().size
	if event is InputEventScreenTouch:
		if event.pressed:
			if state == State.UPGRADE or state == State.TITLE or state == State.OVER:
				return  # cartes et boutons se touchent par l'émulation souris
			if state != State.PLAYING:
				_resume_or_start()
				return
			if event.position.distance_to(dash_button_center()) < TOUCH_BUTTON_R * 1.3:
				mech.try_dash()
			elif lab == null and event.position.distance_to(fire_button_center()) < TOUCH_BUTTON_R * 1.1:
				toggle_auto_fire()
			elif lab == null and mech.aoe_unlocked and event.position.distance_to(wave_button_center()) < TOUCH_BUTTON_R * 1.3:
				_shockwave()
			elif event.position.x < vp.x * 0.4 and _stick_index < 0:
				_stick_index = event.index
				touch_stick_origin = event.position
				touch_stick_vec = Vector2.ZERO
				touch_stick_active = true
			elif _look_index < 0:
				_look_index = event.index
				_look_last = event.position
		else:
			if event.index == _stick_index:
				_release_stick()
			elif event.index == _look_index:
				_look_index = -1
	elif event is InputEventScreenDrag:
		if event.index == _stick_index:
			touch_stick_vec = ((event.position - touch_stick_origin) / 70.0).limit_length(1.0)
		elif event.index == _look_index:
			# Pas event.relative : sur le web, Godot 4.7 le calcule par rapport
			# au dernier doigt qui a bougé, pas à ce doigt-ci (prototype).
			var rel: Vector2 = event.position - _look_last
			_look_last = event.position
			camera.add_look(rel.x * TOUCH_SENS, rel.y * TOUCH_SENS)

func _release_stick() -> void:
	_stick_index = -1
	touch_stick_active = false
	touch_stick_vec = Vector2.ZERO

func dash_button_center() -> Vector2:
	var vp := get_viewport().get_visible_rect().size
	return Vector2(vp.x - 90, vp.y - 110)

func fire_button_center() -> Vector2:
	var vp := get_viewport().get_visible_rect().size
	return Vector2(vp.x - 90, vp.y - 220)

func wave_button_center() -> Vector2:
	var vp := get_viewport().get_visible_rect().size
	return Vector2(vp.x - 200, vp.y - 80)

func _capture_mouse() -> void:
	_panel_cursor = false
	_switch_finger = -1
	if GameState.touch_mode or GameState.autopilot:
		return
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	# Le verrouillage du pointeur est asynchrone dans un navigateur : on ne
	# conclut pas tout de suite qu'il a échoué.
	_capture_grace = 1.0

func _read_move() -> Vector3:
	var v := Vector2.ZERO
	if GameState.touch_mode:
		v = Vector2(touch_stick_vec.x, -touch_stick_vec.y)
	else:
		v.x = Input.get_action_strength("move_right") - Input.get_action_strength("move_left")
		v.y = Input.get_action_strength("move_forward") - Input.get_action_strength("move_back")
		v = v.limit_length(1.0)
	return camera.right_flat() * v.x + camera.forward_flat() * v.y

# --- Boucle ----------------------------------------------------------------

func _process(delta: float) -> void:
	if state != State.PAUSED:
		_clock = fmod(_clock + delta, CYCLE)
		_daylight(_clock)
	delta = minf(delta, 0.1 * Engine.time_scale)
	hurt_vignette = maxf(hurt_vignette - delta * 2.0, 0.0)
	if finale != null:
		if finale.advance(delta):
			EventBus.golden_gem_collected.emit()
		return
	_banner_t = maxf(_banner_t - delta, 0.0)
	_banner.modulate.a = clampf(_banner_t, 0.0, 1.0)
	if _intro != null:
		if state == State.PLAYING and _intro.is_node_ready() and _intro.advance(delta,camera):
			var boss := _intro.get_parent() as DestroyerBoss
			_end_intro()
			GameState.running = true
			if boss.pursuing:
				_start_lab(boss)
				return
			boss.announce()
			_show_banner("LE DESTRUCTEUR D'UNIVERS", 2.0)
		return
	if state == State.TITLE:
		camera.yaw += delta * 0.12   # lent tour d'horizon autour du mech
	if state != State.PLAYING or not GameState.running:
		# Réplique en cours (`DialogueBox`) : le jeu est figé, le pointeur
		# reste verrouillé.
		camera.follow(delta)
		if state == State.TITLE and _overlay.visible:
			# Cadrage du menu uniquement, sans toucher à la visée du joueur.
			var angle := 0.55 + 0.10 * sin(camera.yaw * 2.0)
			var view := Vector3(sin(angle), 0, cos(angle))
			camera.global_position = mech.position - view * 4.65 + Vector3.UP * 1.32
			camera.look_at(mech.position + Vector3.UP * 1.93 - view.cross(Vector3.UP) * 2.57)
		return
	_time += delta
	_capture_grace = maxf(_capture_grace - delta, 0.0)
	if not _panel_cursor and not GameState.touch_mode and not GameState.autopilot and _capture_grace <= 0.0 \
			and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		_pause()   # Échap a rendu le pointeur au navigateur
		return

	var enemies := get_tree().get_nodes_in_group("enemies")
	var auto_target: Enemy = null
	if lab != null and GameState.autopilot:
		var offset := lab.pilot_offset(mech.position)
		mech.move_dir = offset.limit_length(1.0)
		if offset.length() > 8.0 and waves.boss.distance_to_mech() < 9.0:
			mech.try_dash()
		if mech.move_dir.length_squared() > 0.01:
			camera.yaw = lerp_angle(camera.yaw, atan2(-mech.move_dir.x, -mech.move_dir.z),
				minf(1.0, delta * 6.0))
	elif GameState.autopilot:
		auto_target = _autopilot(delta, enemies)
	else:
		mech.move_dir = _read_move()
	mech.aim_yaw = camera.yaw
	# La marche de base fixe le rythme de la poursuite. Le dash permet
	# de prendre de l'avance sur le Destructeur.
	var motion := mech.step(delta, Mech.BASE_SPEED if lab else INF)
	if not mech.alive:
		return
	if challenge:
		challenge.tick(delta, enemies)
	var level := Village.current
	var moved := mech.flat()
	var displacement := Vector2(motion.x, motion.z)
	var steps := maxi(1, ceili(displacement.length() / (Village.CELL * 0.5))) if lab else 1
	for i in steps:
		var next := level.move_circle(moved, displacement / steps, 0.42 if mech.pilot else Mech.RADIUS)
		if lab != null and lab.crosses_ray(moved, next):
			_finish_sequence()
			return
		moved = next
	mech.position = Vector3(moved.x, 0.0, moved.y)
	level.update_flow(moved)

	if lab != null:
		camera.follow(delta)
		if GameState.smoke_test:
			_smoke_tick(delta, enemies)
		return
	camera.follow(delta)
	camera.update_aim(enemies)
	var want_fire := _firing
	var aim := camera.aim_point
	if GameState.autopilot and not auto_fire:
		want_fire = auto_target != null
		if auto_target != null:
			aim = auto_target.aim_point()
	elif auto_fire:
		var assisted := _aim_assist(enemies)
		if assisted != null:
			aim = assisted.aim_point()
			# Le torse se tourne vers la cible, même dans le dos : les canons
			# suivent ce qu'ils visent.
			var to := assisted.position - mech.position
			mech.aim_yaw = atan2(-to.x, -to.z)
		want_fire = _firing or assisted != null
	if want_fire:
		for shot in mech.fire(aim, delta):
			var b := Bullet.new()
			b.laser = mech.pilot != null
			b.setup(shot[0], shot[1], mech.bullet_damage)
			add_child(b)
	_separate(enemies)
	if GameState.smoke_test:
		_smoke_tick(delta, enemies)

## Cible du tir automatique, par ordre de préférence : l'ennemi sous le
## réticule ; sinon le plus près du réticule dans un cône de 12° ; sinon le
## plus proche à moins de `ASSIST_CLOSE` mètres, dans n'importe quelle
## direction. Toujours un ennemi touchable et visible (pas derrière un mur).
func _aim_assist(enemies: Array) -> Enemy:
	if camera.aim_enemy != null and not camera.aim_enemy.is_damage_immune():
		return camera.aim_enemy
	var fwd := camera.forward_flat()
	var eye := mech.center() + Vector3(0, 0.6, 0)
	var best_cos := cos(ASSIST_CONE)
	var cone: Enemy = null
	var close_d := ASSIST_CLOSE
	var close: Enemy = null
	for node in enemies:
		var e := node as Enemy
		if e == null or e.is_damage_immune():
			continue
		var v: Vector3 = e.position - mech.position
		v.y = 0
		var dist := v.length()
		if dist > ASSIST_RANGE or dist < 0.1:
			continue
		var cs := v.dot(fwd) / dist
		var in_cone := cs > best_cos
		var is_close := dist < close_d
		if not in_cone and not is_close:
			continue
		if village.segment_hit(eye, e.aim_point(), 0.4) != null:
			continue
		if in_cone:
			best_cos = cs
			cone = e
		if is_close:
			close_d = dist
			close = e
	return cone if cone != null else close

## Séparation entre ennemis : sans elle, la horde se fond en un seul point.
## La poussée est appliquée par chaque ennemi, à travers `move_circle`, pour
## ne jamais pousser quelqu'un dans un mur.
func _separate(enemies: Array) -> void:
	var n := enemies.size()
	for e in enemies:
		(e as Enemy).push = Vector3.ZERO
	for i in n:
		var a := enemies[i] as Enemy
		for j in range(i + 1, n):
			var b := enemies[j] as Enemy
			var v := a.position - b.position
			v.y = 0
			var min_d: float = (a.radius + b.radius) * 0.9
			var d2 := v.length_squared()
			if d2 < min_d * min_d and d2 > 0.0001:
				var d := sqrt(d2)
				var f := v / d * (min_d - d) * 6.0
				a.push += f
				b.push -= f

func _shockwave() -> void:
	if lab != null:
		return
	if challenge and challenge.interact():
		return
	if not mech.try_shockwave():
		return
	var fx := ShockwaveRing.new()
	fx.max_radius = mech.aoe_radius
	fx.position = mech.position
	add_child(fx)
	for node in get_tree().get_nodes_in_group("enemies"):
		var e := node as Enemy
		if e == null or e.is_damage_immune():
			continue
		if e.flat().distance_to(Vector2(mech.position.x, mech.position.z)) <= mech.aoe_radius + e.radius:
			e.take_damage(mech.aoe_damage, e.aim_point())

# --- Pilote automatique (smoke et ?demo) -------------------------------------

## Vise l'ennemi visible le plus proche et s'en tient à distance ; sans cible
## visible, va chercher le plus proche par les rues (second champ de
## distances du village). Renvoie la cible sur laquelle tirer, ou null.
func _autopilot(delta: float, enemies: Array) -> Enemy:
	var me := Vector2(mech.position.x, mech.position.z)
	var eye := mech.center() + Vector3(0, 0.6, 0)
	var target: Enemy = null
	var td := INF
	var nearest: Enemy = null
	var nd := INF
	var close := 0
	for node in enemies:
		var e := node as Enemy
		if e == null or not e.alive:
			continue
		var d := e.flat().distance_to(me)
		if d < mech.aoe_radius:
			close += 1
		if d < nd:
			nd = d
			nearest = e
		# Un boss visible passe avant ses invocations : sans quoi le pilote
		# s'acharne sur des renforts sans fin et le combat ne se conclut jamais.
		var dd := d - (1000.0 if e.is_boss else 0.0)
		if dd < td and d < 50.0 and not e.is_damage_immune() \
				and village.segment_hit(eye, e.aim_point(), 0.4) == null:
			td = dd
			target = e
	if target != null:
		td = target.flat().distance_to(me)
		var c: Vector3 = target.aim_point() - camera.global_position
		var flat := Vector2(c.x, c.z).length()
		var k := minf(1.0, delta * 25.0)
		camera.yaw = lerp_angle(camera.yaw, atan2(-c.x, -c.z), k)
		camera.pitch = lerpf(camera.pitch, clampf(atan2(c.y, flat), CameraRig.PITCH_MIN, CameraRig.PITCH_MAX), k)
	var move := Vector2.ZERO
	if target != null:
		var away := (me - target.flat()).normalized()
		var tangent := Vector2(-away.y, away.x) * (1.0 if int(_time / 4.0) % 2 == 0 else -1.0)
		if td < 6.0:
			move = away * 1.2 + tangent * 0.5
		elif td < 14.0:
			move = tangent
		else:
			move = -away * 0.6 + tangent * 0.4
	elif nearest != null:
		move = village.seek_dir(me, nearest.flat())
	mech.move_dir = Vector3(move.x, 0, move.y).limit_length(1.0) * 0.85
	if close >= 3 and mech.aoe_unlocked:
		_shockwave()
	if nd < 3.0 and mech.can_dash():
		mech.try_dash()
	if GameState.smoke_test and not _smoke_mortal:
		mech.hp = mech.max_hp
	return target

func _smoke_tick(delta: float, enemies: Array) -> void:
	var level := Village.current
	if int(_time / 10.0) != int((_time - delta) / 10.0):
		print("[smoke] t=%.0f s  vague %d  vivants %d  à venir %d  détruits %d  pouvoirs %d" % [
			_time, GameState.wave, enemies.size(), waves.remaining_to_spawn, kills,
			UpgradeManager.owned.size()])
		var b: Variant = waves.boss
		if b != null and is_instance_valid(b) and (b as Boss).alive:
			var boss := b as Boss
			var eye := mech.center() + Vector3(0, 0.6, 0)
			print("[smoke]   %s : phase %d/%d, %.0f/%.0f PV, à %.0f m, %s" % [boss.display_name,
				boss.phase + 1, boss.phase_count(), boss.hp, boss.max_hp, boss.distance_to_mech(),
				"visible" if level.segment_hit(eye, boss.aim_point(), 0.4) == null else "caché"])
	if _time > _smoke_budget:
		print("[smoke] ÉCHEC : %.0f s de jeu sans conclure %d vague(s) (vague %d, %d ennemis restants)" % [
			_time, _smoke_waves, GameState.wave, waves.remaining()])
		var eye := mech.center() + Vector3(0, 0.6, 0)
		for node in enemies:
			var e := node as Enemy
			if e == null or not e.alive:
				continue
			print("[smoke]   reste %s à %.0f m (%.0f, %.0f), %s, %s, %s" % [e.type_id, e.distance_to_mech(),
				e.position.x, e.position.z,
				"visible" if level.segment_hit(eye, e.aim_point(), 0.4) == null else "caché",
				"accessible" if level.is_reachable(e.flat()) else "HORS ZONE",
				"immunisé" if e.is_damage_immune() else "touchable"])
		get_tree().quit(1)

# --- Vagues et états ---------------------------------------------------------

func in_play() -> bool:
	return state == State.PLAYING or state == State.PAUSED or state == State.UPGRADE

## Les points de skin ne comptent que dans une vraie partie : ni pilote
## automatique, ni départ de capture (`?vague=N`).
func counts_points() -> bool:
	return not GameState.autopilot and not _debug_start

## Lance une partie : "waves" (les trente vagues, depuis `_start_wave`),
## "destroyer" / "destroyer_final" (le niveau spécial, raccourci PHASE 5) ou
## "crystal" (l'entraînement). Les modes hors vagues partent avec les
## pouvoirs et le tier d'une partie menée jusqu'à la vague finale.
func _choose_view(mode: String) -> void:
	if _choosing != "":
		_launch(_choosing,false)
		return
	_choosing = mode
	_title.text = "À BORD"
	_subtitle.text = "Choisis ta vue"
	_body.text = "Cockpit panoramique • C pour libérer ou reprendre le curseur.\nY ou bouton noir • Éjection à pied avec 20 PV et un pistolet laser."
	_set_menu([["EXTÉRIEURE",_launch.bind(mode,false)],["COCKPIT",_launch.bind(mode,true)],
		"|",["RETOUR",_back_to_title]])

func _launch(mode: String, inside: bool) -> void:
	_choosing = ""
	camera.cockpit = inside
	_start_game(mode)

func _start_game(mode := "waves") -> void:
	_panel_cursor = false
	_switch_finger = -1
	_overlay.material = null
	_center.anchor_right = 1.0
	_title.custom_minimum_size.x = 900
	_title.add_theme_font_size_override("font_size", 60)
	_body.custom_minimum_size.x = 900
	_subtitle.custom_minimum_size.x = 900
	_mode = mode
	garage.visible = false
	camera.lateral_target = CameraRig.SHOULDER
	_clear_transients()
	village.generate()
	mech.skin_index = Progress.skin
	mech.apply_skin(mech.skin_index)
	mech.reset_stats()
	mech.immortal = GameState.autopilot and not _smoke_mortal
	mech.position = village.start_position()
	UpgradeManager.reset()
	var from_wave := _start_wave if mode == "waves" else GameState.FINAL_WAVE
	# Commencer plus loin qu'à la vague 1 accorde les pouvoirs qu'on aurait eus.
	for i in from_wave - 1:
		var choices := UpgradeManager.draw_choices(mech, 1)
		if not choices.is_empty():
			UpgradeManager.apply(choices[0]["id"], mech)
	camera.pitch = -0.2
	camera.current_dist = CameraRig.DIST
	kills = 0
	run_points = 0
	_time = 0.0
	_smoke_cleared = 0
	_firing = false
	_release_stick()
	state = State.PLAYING
	GameState.running = true
	GameState.special_level = mode != "waves"
	GameState.crystal_training = mode == "crystal"
	_overlay.visible = false
	mech.visible = not camera.cockpit
	_capture_mouse()
	match mode:
		"robot":
			GameState.wave = GameState.FINAL_WAVE
			challenge = RobotMode.new(self)
			_banner_t = 0
		"waves":
			waves.start_wave(_start_wave)
			_show_banner("VAGUE %d" % _start_wave, 2.0)
		"crystal":
			GameState.wave = GameState.FINAL_WAVE
			waves.start_crystal()
			_show_banner("ENTRAÎNEMENT : LE CRISTAL", 2.0)
		_:
			GameState.wave = GameState.FINAL_WAVE
			GameState.running = false
			# L’avenue centrale est toujours dégagée. On garde les 18 m
			# de séparation et le centre de la place revient au boss.
			camera.yaw = 0.0
			mech.position = village.start_position() + Vector3.BACK * WaveManager.BOSS_DISTANCE
			camera.follow(0.0)
			var boss := waves.start_destroyer(mode == "destroyer_final")
			boss.cinematic = true
			boss.escape_started.connect(_escape, CONNECT_ONE_SHOT)
			_intro = DestroyerIntro.new()
			boss.add_child(_intro)
			boss.ready.connect(_intro.advance.bind(0.0, camera), CONNECT_ONE_SHOT)
			hud.hide()
			_banner_t = 0

func _end_intro() -> void:
	if _intro == null:
		return
	_intro.hide()
	_intro.queue_free()
	_intro = null
	village.show()
	mech.visible = not camera.cockpit
	hud.show()
	camera.follow(0.0)

## Vide le monde de tout ce qui n'est ni le village, ni le mech, ni les
## systèmes : ennemis, boss, projectiles, attaques, effets, objets.
func _clear_transients() -> void:
	if challenge and challenge.statue:
		challenge.statue.queue_free()
	challenge = null
	_leave_lab()
	if finale != null:
		finale.queue_free()
		finale = null
	_end_intro()
	for child in get_children():
		if child is Enemy or child is Bullet or child is EnemyProjectile or child is ShockwaveRing \
				or child is FloatText or child is CPUParticles3D or child is Telegraph \
				or child is LaserBeam or child is Blast or child is ChainFlail or child is LightningArc \
				or child is HomingMissile or child is WristBlade or child is GroundHazard or child is Pickup:
			child.queue_free()
	waves.stop()

func _on_wave_cleared(n: int) -> void:
	Progress.save()
	_show_banner("VAGUE %d TERMINÉE" % n, 2.0)
	if GameState.smoke_test:
		_smoke_cleared += 1
		print("[smoke] vague %d conclue (%.0f s de jeu, %d détruits)" % [n, _time, kills])
	if n >= GameState.FINAL_WAVE:
		_victory()
		return
	if GameState.smoke_test and _smoke_cleared >= _smoke_waves:
		print("[smoke] OK : %d vague(s) conclue(s), %d détruits, %.0f s de jeu" % [_smoke_cleared, kills, _time])
		get_tree().quit()
		return
	if GameState.autopilot:
		var choices := UpgradeManager.draw_choices(mech)
		_on_upgrade_chosen(choices[0]["id"])
		return
	state = State.UPGRADE
	GameState.running = false
	_firing = false
	_release_stick()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	upgrade_screen.present(UpgradeManager.draw_choices(mech))

func _on_upgrade_chosen(id: String) -> void:
	UpgradeManager.apply(id, mech)
	if GameState.smoke_test:
		print("[smoke] pouvoir : %s" % id)
	state = State.PLAYING
	GameState.running = not dialogue.is_open()
	_capture_mouse()
	var next := GameState.wave + 1
	waves.start_wave(next)
	_show_banner("VAGUE %d" % next, 2.0)

## Fin de partie commune : jeu figé, pointeur rendu, progression écrite.
func _end_run() -> void:
	state = State.OVER
	GameState.running = false
	_firing = false
	_release_stick()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	AudioManager.stop_music()
	Progress.save()

func _smoke_success(what: String) -> bool:
	if not GameState.smoke_test:
		return false
	print("[smoke] OK : %s, %d détruits, %.0f s de jeu" % [what, kills, _time])
	get_tree().quit()
	return true

## La vague 30 est tombée avec le Robot géant mutant : son patron attend
## dans le niveau spécial.
func _victory() -> void:
	if counts_points():
		Progress.unlock_robot()
	_end_run()
	AudioManager.sfx("boss_death")
	if _smoke_success("vague %d conclue — partie gagnée" % GameState.wave):
		return
	_title.text = "ROBOT GÉANT MUTANT VAINCU"
	_title.add_theme_color_override("font_color", Color(0.55, 1.0, 0.65))
	_subtitle.text = "Les %d vagues sont tombées  ·  %d ennemis détruits  ·  +%d points" % [
		GameState.FINAL_WAVE, kills, run_points]
	_body.text = "Mode Robot débloqué !"
	_set_menu([["MODE ROBOT", _choose_view.bind("robot")], "|", ["AFFRONTER LE DESTRUCTEUR", _choose_view.bind("destroyer")],
		["MENU PRINCIPAL", _back_to_title]])
	_overlay.visible = true

func _escape() -> void:
	GameState.running = false
	_firing = false
	_release_stick()
	_look_index = -1
	hud.hide()
	_banner_t = 0
	var boss := waves.boss as DestroyerBoss
	boss.position = village.start_position() - Vector3.RIGHT*8
	boss.rotation.y = -PI/2
	mech.position = boss.position + Vector3.RIGHT*22
	mech._dash_time = 0
	mech.move_dir = Vector3.ZERO
	mech.aim_yaw = boss.rotation.y
	mech.legs.rotation.y = mech.aim_yaw
	mech.torso.rotation.y = mech.aim_yaw
	camera.yaw = mech.aim_yaw
	camera.pitch = -0.16
	camera.follow(0.0)
	_intro = DestroyerIntro.new()
	boss.add_child(_intro)
	_intro.advance(0.0,camera)

func _start_lab(boss: DestroyerBoss) -> void:
	for child in get_children():
		if child is Bullet or child is GroundHazard or child is Pickup:
			child.hide()
			child.queue_free()
	lab = DestroyerLab.new()
	add_child(lab)
	lab.generate()
	village.hide()
	camera.environment = lab.lighting()
	camera.aim_enemy = null
	mech.position = lab.start_position()
	boss.position = mech.position - Vector3.RIGHT * 13.0
	boss._body.scale = Vector3.ONE
	boss.push = Vector3.ZERO
	camera.current_dist = CameraRig.DIST
	camera.follow(0.0)
	_show_banner("LABORATOIRE   •   SUIS LES SAS", 3.5)
	AudioManager.sfx("titan_charge")
	if GameState.smoke_test:
		print("[smoke] poursuite dans le laboratoire")

func _leave_lab() -> void:
	if lab == null:
		return
	lab.hide()
	lab.queue_free()
	lab = null
	Village.current = village
	village.show()
	camera.environment = null

func _finish_sequence() -> void:
	if GameState.smoke_test:
		print("[smoke] rayon atteint — téléportation sur la place de la ville")
	GameState.running = false
	camera.cockpit = false
	_firing = false
	_release_stick()
	hud.hide()
	_banner.hide()
	_leave_lab()
	finale = preload("res://fx/finale.gd").new()
	finale.position = village.start_position()
	finale.rotation.y = PI / 2.0
	add_child(finale)
	finale.begin(mech,waves.boss,camera)

const VICTORY_LINE := "Tu as réussi, mais bientôt tu auras d’autres adversaires à combattre."

func _on_golden_gem() -> void:
	_end_run()
	Progress.unlock_crystal()
	_banner.show()
	_back_to_title()
	_subtitle.text = "VICTOIRE  ·  Cristal débloqué"
	_body.text = VICTORY_LINE
	AudioManager.sfx("victoire_robot", 0, 0)
	_smoke_success("gemme dorée ramassée — jeu réussi")

func _on_crystal_destroyed() -> void:
	_end_run()
	if _smoke_success("cristal détruit — entraînement réussi"):
		return
	_title.text = "Bravo, tu as détruit le cristal !"
	_title.add_theme_color_override("font_color", Color(1.0, 0.86, 0.25))
	_subtitle.text = "+%d points" % run_points
	_body.text = "Recommence pour t'entraîner, ou quitte l'arène."
	_set_menu([["RECOMBATTRE", _choose_view.bind("crystal")], ["QUITTER L'ARÈNE", _back_to_title]])
	_overlay.visible = true

func _on_player_died() -> void:
	camera.cockpit = false
	_banner_t = 0.0
	camera.follow(0)
	Blast.spawn(self,mech.flat(),4.4,Color("ff892a"))
	if _smoke_success("mech détruit à la vague %d" % GameState.wave):
		return
	_end_run()
	Shapes.burst(self, mech.position + Vector3(0, 2, 0), Color(1, 0.5, 0.1), 40, 12.0, 0.35, true)
	mech.visible = false
	_title.text = "PILOTE À TERRE" if mech.pilot else "MECH DÉTRUIT"
	_title.add_theme_color_override("font_color", Color(1.0, 0.4, 0.35))
	if GameState.crystal_training:
		_subtitle.text = "Le cristal l'emporte. Bouge davantage entre ses rayons."
		_body.text = "+%d points" % run_points
		_set_menu([["RECOMBATTRE", _choose_view.bind("crystal")], ["QUITTER L'ARÈNE", _back_to_title]])
	else:
		_subtitle.text = ("Défi Robot" if challenge else "Le Destructeur d'univers l'emporte" if GameState.special_level \
			else "Vague %d" % GameState.wave) + "  ·  %d ennemis détruits" % kills
		_body.text = "+%d points  ·  total %d" % [run_points, Progress.points]
		_set_menu([["REJOUER", _choose_view.bind(_mode)], ["MENU PRINCIPAL", _back_to_title]])
	_overlay.visible = true

func _on_enemy_died(at: Vector3, col: Color, size: float) -> void:
	kills += 1
	Shapes.burst(self, at, col, 22, 9.0, 0.22 * (size / 2.0))

## Points de skin : voir `Skins.POINTS`.
func _on_enemy_killed(type_id: String, is_boss: bool) -> void:
	if challenge and state == State.PLAYING:
		challenge.killed(type_id)
	if not counts_points() or state != State.PLAYING:
		return
	var pts := Skins.points_for(type_id, is_boss)
	run_points += pts
	Progress.add_points(pts)
	if is_boss:
		_show_banner("+%d POINTS" % pts, 1.6)

func _on_skin_unlocked(index: int) -> void:
	_show_banner("SKIN DÉBLOQUÉ : %s" % Skins.get_skin(index)["name"], 3.0)
	AudioManager.sfx("upgrade_pick")

func _on_float_text(at: Vector3, text: String, col: Color) -> void:
	# Plafond : sous la salve en éventail, des dizaines de chiffres à la fois
	# ne se lisent plus et chacun est un Label3D à mettre en page.
	if GameState.smoke_test or FloatText.alive >= FloatText.MAX_ALIVE:
		return
	var ft := FloatText.new(text, col)
	ft.position = at + Vector3(randf_range(-0.3, 0.3), 0, randf_range(-0.3, 0.3))
	add_child(ft)

func _resume_or_start() -> void:
	match state:
		State.TITLE:
			_choose_view("waves")
		State.OVER:
			_back_to_title()
		State.PAUSED:
			state = State.PLAYING
			GameState.running = _intro == null and not dialogue.is_open()
			_overlay.visible = false
			_capture_mouse()

func _back_to_title() -> void:
	_choosing = ""
	camera.cockpit = false
	_panel_cursor = false
	hud.show()
	upgrade_screen.visible = false
	_clear_transients()
	village.generate()
	mech.skin_index = Progress.skin
	mech.apply_skin(mech.skin_index)
	mech.reset_stats()
	mech.position = village.start_position()
	UpgradeManager.reset()
	GameState.wave = 0
	GameState.running = false
	GameState.special_level = false
	GameState.crystal_training = false
	Progress.save()
	state = State.TITLE
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	AudioManager.play_music("menu")
	_show_title()

func _pause() -> void:
	state = State.PAUSED
	GameState.running = false
	_firing = false
	_release_stick()
	_title.text = "PAUSE"
	_title.add_theme_color_override("font_color", Color(1, 0.8, 0.4))
	_subtitle.text = "Cliquer pour reprendre  ·  P : menu principal"
	_body.text = ""
	_set_menu([["ABANDONNER", _back_to_title]])
	_overlay.visible = true

func _open_garage() -> void:
	AudioManager.sfx("ui_click", -6.0)
	_overlay.visible = false
	garage.open()

## Outil de capture : un exemplaire de chaque ennemi (ou de chaque boss), au
## tier de la vague demandée, en arc de cercle devant le mech. Rien ne bouge
## (`running` faux).
func _show_gallery() -> void:
	_overlay.visible = false
	state = State.PAUSED
	GameState.wave = _start_wave
	camera.yaw = 0.0
	camera.pitch = -0.1 if not _gallery_bosses else 0.12
	camera.fov = 48.0 if not _gallery_bosses else 70.0
	mech.visible = false
	var scripts: Array = []
	if _gallery_bosses:
		for w in WaveManager.BOSS_BY_WAVE:
			scripts.append(WaveManager.BOSS_BY_WAVE[w])
		scripts.append(WaveManager.DESTROYER)
		scripts.append(WaveManager.CRYSTAL)
	else:
		scripts = WaveManager.SCRIPTS.values()
	var types := WaveManager.SCRIPTS.keys()
	var dist := 8.0 if not _gallery_bosses else 30.0
	var spread := 0.5 if not _gallery_bosses else 0.75
	for i in scripts.size():
		var e: Enemy = scripts[i].new()
		if e is Boss:
			(e as Boss).configure_boss(GameState.tier())
		else:
			e.configure(EnemyStats.scaled(types[i], GameState.tier()))
		e.mech = mech
		var ang := lerpf(-spread, spread, float(i) / (scripts.size() - 1))
		e.position = mech.position + Vector3(sin(ang) * dist + 1.3, 0, -cos(ang) * dist + 2.0)
		e.rotation.y = atan2(e.position.x - mech.position.x, e.position.z - mech.position.z)
		add_child(e)
		if e is Risen:
			e.immune = false
			e._emerging = 0.0
			e._body.position.y = 0.0
	camera.follow(0.0)

# --- Monde -------------------------------------------------------------------

## Nuit sur le village : ciel crépusculaire, lune froide qui porte les ombres,
## brouillard qui avale le lointain. Les lanternes et braseros du village
## (`VillageBuilder`) font le reste.
const CYCLE := 600.0
var _clock := 0.0
var _last_light := -1.0
var _env: Environment
var _sun: DirectionalLight3D
var _rim: DirectionalLight3D

func _daylight(seconds: float) -> void:
	var day := 0.5 - 0.5*cos(TAU*seconds/CYCLE)
	# Espacer les mises à jour du ciel et des reflets sur le web.
	if absf(day-_last_light) < 0.002 and day != 0.0 and day != 1.0:
		return
	_last_light = day
	RenderingServer.global_shader_parameter_set("city_day", day)
	_env.sky.sky_material.set_shader_parameter("day",day)
	_env.ambient_light_color = Color("849cec").lerp(Color("e5f4ff"),day)
	_env.ambient_light_energy = lerpf(0.52,1.05,day)
	_env.fog_light_color = Color("172047").lerp(Color("7eacce"),day)
	_env.fog_density = lerpf(0.008,0.0025,day)
	_sun.light_color = Color("96b4ff").lerp(Color("fff3db"),day)
	_sun.light_energy = lerpf(0.85,1.65,day)
	_sun.rotation_degrees.x = -28.0-34.0*day
	_rim.light_energy = 0.68+sin(PI*day)*1.3
	_rim.light_color = Color("ae79fb").lerp(Color("ffb977"),day)

func _build_environment() -> void:
	var env := Environment.new()
	var sky_mat := ShaderMaterial.new()
	sky_mat.shader = preload("res://world/eclipse.gdshader")
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("abbcf7")
	env.ambient_light_energy = 0.64
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.1
	env.fog_enabled = true
	env.fog_light_color = Color(0.27, 0.22, 0.41)
	env.fog_density = 0.012
	env.fog_sky_affect = 0.06
	env.glow_enabled = true
	env.glow_intensity = 0.7
	env.glow_hdr_threshold = 1.1
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var moon := DirectionalLight3D.new()
	moon.rotation = Vector3(deg_to_rad(-42.0), deg_to_rad(28.0), 0)
	moon.light_color = Color(0.62, 0.7, 1.0)
	moon.light_energy = 1.15
	moon.shadow_enabled = true
	moon.directional_shadow_max_distance = 60.0
	add_child(moon)
	var sunset := DirectionalLight3D.new()
	sunset.rotation_degrees = Vector3(-19, -137, 0)
	sunset.light_color = Color("ff9753")
	sunset.light_energy = 1.8
	add_child(sunset)
	_env = env
	_sun = moon
	_rim = sunset
	_daylight(0.0)

# --- Interface ---------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	hud.game = self
	layer.add_child(hud)

	_banner = Label.new()
	_banner.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_banner.position.y = 120
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_banner.add_theme_font_size_override("font_size", 46)
	_banner.add_theme_color_override("font_color", Color(1, 0.85, 0.5))
	_banner.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	_banner.add_theme_constant_override("outline_size", 8)
	_banner.modulate.a = 0.0
	layer.add_child(_banner)

	_overlay = ColorRect.new()
	(_overlay as ColorRect).color = Color(0, 0, 0, 0.45)
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_overlay)
	_shade.shader = preload("res://ui/dusk.gdshader")
	var center := CenterContainer.new()
	_center = center
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.add_child(center)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(box)
	_title = _label(box, 64, Color(1, 0.8, 0.4))
	_subtitle = _label(box, 26, Color(1, 1, 1, 0.9))
	_body = _label(box, 18, Color(1, 1, 1, 0.75))
	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 10)
	_menu.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_menu)

	var version := Label.new()
	version.text = _version_text()
	version.add_theme_font_size_override("font_size", 12)
	version.modulate.a = 0.5
	version.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	version.position = Vector2(8, -20)
	_overlay.add_child(version)

	upgrade_screen = UpgradeScreen.new()
	add_child(upgrade_screen)
	dialogue = DialogueBox.new()
	add_child(dialogue)
	garage = Garage.new()
	garage.camera = camera
	add_child(garage)

## Boutons sous le texte de l'écran affiché : `[libellé, appel]`, et "|"
## pour passer à la ligne suivante. Vide : aucun bouton.
func _set_menu(items: Array) -> void:
	for child in _menu.get_children():
		_menu.remove_child(child)
		child.queue_free()
	var row: HBoxContainer = null
	var narrow := get_viewport().get_visible_rect().size.x < 700.0
	for item in items:
		if item is String:
			row = null
			continue
		if row == null:
			row = HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_theme_constant_override("separation", 12)
			_menu.add_child(row)
		if item is Control:
			row.add_child(item)
			continue
		var b := Button.new()
		b.text = str(item[0])
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(150 if narrow else 210, 44 if narrow else 50)
		b.add_theme_font_size_override("font_size", 16 if narrow else 20)
		Palette.style_button(b, b.text == "JOUER")
		var action: Callable = item[1]
		b.pressed.connect(func() -> void:
			AudioManager.sfx("ui_click", -6.0)
			action.call())
		row.add_child(b)

func _label(parent: Control, font_size: int, color: Color) -> Label:
	var l := Label.new()
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(minf(900.0, get_viewport().get_visible_rect().size.x - 40.0), 0)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l

func _show_title() -> void:
	state = State.TITLE
	mech.apply_skin(Progress.skin)
	_overlay.material = _shade
	_center.anchor_right = 0.52
	for label in [_title, _subtitle, _body]:
		label.custom_minimum_size.x = 590
	_title.add_theme_font_size_override("font_size", 76)
	_title.text = "MECHA\nSURVIVANT 2"
	_title.add_theme_color_override("font_color", Color(1, 0.8, 0.4))
	_subtitle.text = "Skin : %s   ·   %d points   ·   %d / %d skins" % [
		Skins.get_skin(Progress.skin)["name"], Progress.points,
		Skins.unlocked_count(Progress.points), Skins.count()]
	var items: Array = [_level_picker(), "|", ["JOUER", _choose_view.bind("waves")], ["GARAGE", _open_garage], "|",
		["LE DESTRUCTEUR D'UNIVERS", _choose_view.bind("destroyer")],
		["PHASE 5", _choose_view.bind("destroyer_final")]]
	if Progress.robot_unlocked:
		items.append(["ROBOT", _choose_view.bind("robot")])
	if Progress.crystal_unlocked:
		items.append_array(["|", ["ENTRAÎNEMENT : LE CRISTAL", _choose_view.bind("crystal")]])
	_set_menu(items)
	_body.text = "30 vagues   ·   Un boss toutes les 5 vagues   ·   20 skins\n" \
		+ "ZQSD / WASD   Marcher     •     Maj / Espace   Dash\n" \
		+ "Souris   Viser     •     Clic gauche   Tirer     •     F   Onde de choc\n" \
		+ "T / clic droit   Tir auto     •     Échap   Pause     •     P   Menu"
	if GameState.touch_mode:
		_body.text = "30 vagues   ·   Un boss toutes les 5 vagues   ·   20 skins\nGlisse à gauche pour marcher, à droite pour viser."
	_overlay.visible = true

## Liste déroulante du titre : la vague de départ de JOUER (et d'Entrée),
## de 1 à 30, boss nommés. Partir plus loin accorde les pouvoirs qu'on
## aurait eus (`_start_game`), et la partie compte pour les skins —
## contrairement au raccourci de capture `?vague=N`.
func _level_picker() -> Control:
	var narrow := get_viewport().get_visible_rect().size.x < 700.0
	var font := 16 if narrow else 20
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var label := Label.new()
	label.text = "NIVEAU"
	label.add_theme_font_size_override("font_size", font)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	label.add_theme_constant_override("outline_size", 6)
	row.add_child(label)
	var pick := OptionButton.new()
	pick.focus_mode = Control.FOCUS_NONE
	pick.custom_minimum_size = Vector2(240 if narrow else 330, 44 if narrow else 50)
	pick.add_theme_font_size_override("font_size", font)
	pick.get_popup().add_theme_font_size_override("font_size", font)
	for w in range(1, GameState.FINAL_WAVE + 1):
		var text := "Vague %d" % w
		if WaveManager.BOSS_NAMES.has(w):
			text += " — %s" % WaveManager.BOSS_NAMES[w]
		pick.add_item(text, w)
	Palette.style_button(pick, false)
	pick.select(_start_wave - 1)
	pick.item_selected.connect(func(i: int) -> void:
		AudioManager.sfx("ui_click", -6.0)
		_start_wave = pick.get_item_id(i)
		_debug_start = false)
	row.add_child(pick)
	return row

func _show_banner(text: String, duration: float) -> void:
	_banner.text = text
	_banner_t = duration

func _version_text() -> String:
	if FileAccess.file_exists("res://version.txt"):
		return FileAccess.get_file_as_string("res://version.txt").strip_edges()
	return "dev"

func _eject() -> void:
	if mech.pilot or not mech.alive:
		return
	camera.cockpit = false
	mech.eject()
	_capture_mouse()
	camera.follow(0)
	_show_banner("ÉJECTION   •   20 PV   •   PISTOLET LASER", 2.5)
