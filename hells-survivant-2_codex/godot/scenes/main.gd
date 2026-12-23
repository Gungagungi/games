extends Node
## Point d'entrée : arène en fond, écrans d'interface par-dessus, commandes
## clavier de la v1.
##
## Mode smoke : `godot --headless --path godot -- --smoke [--element=X]
## [--difficulty=X] [--class=X] [--wave=N] [--duration=S] [--boss-rush]` joue une partie
## accélérée sans rendu puis quitte, avec un code de sortie non nul en cas
## d'échec. Le héros y est immortel, équipé au maximum, et combat tout seul.
## `--boss-rush` lance le Conclave des boss : le pilote fait le tour des boss,
## qui doivent rester intacts (invulnérables) et figés tant que leur infobulle
## s'affiche ; la partie ne se gagne pas, elle doit être encore en cours à la fin.

const SMOKE_TIME_SCALE := 8.0

var world: World
var menu: MainMenu
var hud: Hud
var shop: Shop
var end_screen: EndScreen
var touch: TouchControls

var _smoke_left := 0.0
var _smoke_start_wave := 1
var _smoke_expect_victory := false
var _smoke_done := false
## Conclave : pire chevauchement de sprites de boss vu pendant la partie. Un
## léger recouvrement reste possible quand les boss sont acculés dans un coin ;
## au-delà de la tolérance, la séparation est cassée.
const SMOKE_MAX_OVERLAP := 8.0
var _smoke_overlap := -INF
## Conclave : boss inspectés (infobulle affichée), et plus grand déplacement
## d'un boss inspecté d'une frame à l'autre — il doit rester figé.
const SMOKE_MIN_INSPECTED := 3
const SMOKE_MAX_DRIFT := 0.5
## Frames de jeu passées auprès de chaque boss lors de la visite du Conclave.
const SMOKE_VISIT := 240
var _smoke_inspected := {}
var _smoke_last_inspected: Enemy = null
var _smoke_last_pos := Vector2.ZERO
var _smoke_drift := 0.0
## Conclave : plus grand nombre de mini-créatures de la Créature vues ensemble
## (plafonné à `Nightmare.MINIS_MAX_RUSH`), et mini-créatures blessées : elles y
## sont invulnérables.
var _smoke_minis := 0
var _smoke_minis_wounded := 0

func _ready() -> void:
	randomize()
	_register_inputs()
	world = World.new()
	add_child(world)

	var ui := CanvasLayer.new()
	ui.layer = 10
	add_child(ui)
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = UiTheme.build()
	ui.add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud = Hud.new()
	hud.world = world
	root.add_child(hud)
	menu = MainMenu.new()
	root.add_child(menu)
	shop = Shop.new()
	shop.world = world
	root.add_child(shop)
	end_screen = EndScreen.new()
	end_screen.world = world
	root.add_child(end_screen)
	touch = TouchControls.new()
	touch.world = world
	root.add_child(touch)
	touch.shop_requested.connect(Game.open_shop)
	touch.menu_requested.connect(_back_to_menu)
	touch.mute_requested.connect(func() -> void:
		Audio.toggle_mute()
		menu.refresh())

	menu.start_requested.connect(func() -> void: world.start_run(Game.start_wave))
	menu.boss_rush_requested.connect(world.start_boss_rush)
	menu.shop_requested.connect(Game.open_shop)
	shop.closed.connect(Game.close_shop)
	end_screen.back_requested.connect(_back_to_menu)
	Game.state_changed.connect(_on_state)
	_on_state(Game.state)
	Audio.play_music("menu")
	_start_smoke_if_asked()
	if not Game.smoke_test:
		_offer_resume()

var _choice: ColorRect

func _offer_resume() -> void:
	var saved := Save.checkpoint
	if saved.is_empty():
		return
	_choice = ColorRect.new()
	_choice.color = Color(0.03, 0, 0, 0.84)
	menu.add_child(_choice)
	_choice.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	_choice.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	panel.add_child(box)
	var title := UiTheme.label("Reprendre la partie ?", 34, UiTheme.GOLD, 5)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var info := UiTheme.label("%s  •  %s  •  Vague %d" % [
		Data.ELEMENTS[saved.element].label, Data.DIFFICULTIES[saved.difficulty].label, saved.wave], 20)
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(info)
	var resume := UiTheme.button("Reprendre au début de la vague  [Entrée]", Vector2(430, 50), 20)
	resume.pressed.connect(_choose_run.bind(true))
	box.add_child(resume)
	var fresh := UiTheme.button("Nouvelle partie  [N]", Vector2(430, 50), 20)
	fresh.pressed.connect(_choose_run.bind(false))
	box.add_child(fresh)

func _choose_run(resume: bool) -> void:
	_choice.queue_free()
	_choice = null
	if resume:
		world.resume_run()
	else:
		Game.set_start_wave(1)
		menu.refresh()

func _register_inputs() -> void:
	var map := {
		"move_up": [KEY_Z, KEY_UP],
		"move_down": [KEY_S, KEY_DOWN],
		"move_left": [KEY_Q, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
	}
	for action: String in map:
		if InputMap.has_action(action):
			continue
		InputMap.add_action(action)
		for key: Key in map[action]:
			var ev := InputEventKey.new()
			ev.keycode = key
			InputMap.action_add_event(action, ev)

func _on_state(s: String) -> void:
	var from_play := Game.shop_return_state == "playing"
	menu.visible = s == "menu" or (s == "shop" and not from_play)
	hud.visible = s in ["playing", "gameover", "victory"] or (s == "shop" and from_play)
	shop.visible = s == "shop"
	end_screen.visible = s in ["gameover", "victory"]
	if menu.visible:
		menu.refresh()
	if shop.visible:
		shop.refresh()
	if end_screen.visible:
		if not Game.boss_rush:
			Save.checkpoint = {}
			Save.write()
		end_screen.present(s == "victory")

func _back_to_menu() -> void:
	world.clear_run()
	world.reset_player()
	Game.set_state("menu")
	_offer_resume()
	Audio.play_music("menu")

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		# Sur écran tactile, le clic est imité depuis un doigt déjà traité par
		# `TouchControls` (joystick ou frapper) : ne pas frapper une seconde fois.
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and Game.state == "playing" and not Game.touch_mode:
			world.attack_toward(world.get_global_mouse_position())
		return
	if not (event is InputEventKey) or not event.pressed:
		return
	var key := (event as InputEventKey).keycode
	if _choice != null:
		if not event.is_echo() and key in [KEY_ENTER, KEY_KP_ENTER, KEY_N, KEY_ESCAPE]:
			_choose_run(key in [KEY_ENTER, KEY_KP_ENTER])
		return
	if Game.state == "menu" and not event.is_echo():
		menu.handle_key(key)
	elif Game.state == "playing" and key == KEY_SPACE:
		world.do_attack()
	if event.is_echo():
		return
	if key == KEY_I and Game.state in ["playing", "shop", "menu"]:
		if Game.state == "shop":
			Game.close_shop()
		else:
			Game.open_shop()
	elif key == KEY_P and Game.state != "menu":
		# La vague en cours reste disponible depuis le menu.
		_back_to_menu()
	elif key == KEY_ESCAPE and Game.state == "shop":
		Game.close_shop()
	elif key in [KEY_ENTER, KEY_KP_ENTER] and Game.state in ["gameover", "victory"]:
		_back_to_menu()
	elif key == KEY_M:
		Audio.toggle_mute()
		menu.refresh()

# ---------------------------------------------------------------------------
# Mode smoke
# ---------------------------------------------------------------------------

func _start_smoke_if_asked() -> void:
	var args := OS.get_cmdline_user_args()
	if not "--smoke" in args:
		return
	Game.smoke_test = true
	Engine.time_scale = SMOKE_TIME_SCALE
	_smoke_left = 20.0
	for a in args:
		if a.begins_with("--wave="):
			_smoke_start_wave = int(a.trim_prefix("--wave="))
		elif a.begins_with("--element="):
			Game.element = a.trim_prefix("--element=")
		elif a.begins_with("--difficulty="):
			Game.difficulty = a.trim_prefix("--difficulty=")
		elif a.begins_with("--class="):
			Save.hero_class = a.trim_prefix("--class=")
			Save.owned_classes.assign(Data.HERO_CLASS_ORDER)
		elif a.begins_with("--duration="):
			_smoke_left = float(a.trim_prefix("--duration="))
	# En mémoire seulement : Save.write() ne fait rien en mode smoke.
	Save.sword_tier = Data.SWORDS.size() - 1
	Save.armor_tier = Data.ARMORS.size() - 1
	# Équipement corrompu : la vitesse et l'esquive sont exercées à chaque partie.
	Save.sword_corrupt = true
	Save.armor_corrupt = true
	Save.eyes = 0
	var rush := "--boss-rush" in args
	_smoke_expect_victory = Data.is_final_boss_wave(Game.element, _smoke_start_wave) and not rush
	if rush:
		print("[smoke] %s / %s" % [Data.BOSS_RUSH["name"], Game.difficulty])
	else:
		print("[smoke] %s / %s / %s, départ vague %d" % [
			Game.element, Game.difficulty, Save.hero_class, _smoke_start_wave])
	Game.open_shop()
	Game.close_shop()
	if rush:
		world.start_boss_rush()
	else:
		world.start_run(_smoke_start_wave)

func _process(delta: float) -> void:
	if not Game.smoke_test or _smoke_done:
		return
	_drive_smoke_player()
	if Game.boss_rush:
		_smoke_overlap = maxf(_smoke_overlap, world.boss_overlap())
		_track_inspected()
		_track_minis()
	_smoke_left -= delta / Engine.time_scale
	if Game.state != "victory" and _smoke_left > 0.0:
		return
	_smoke_done = true
	var ok := Game.state == "victory" if _smoke_expect_victory else Game.wave > _smoke_start_wave
	if Game.boss_rush:
		var bosses := 0
		var wounded := 0
		for e in world.enemies:
			if e.is_boss:
				bosses += 1
				if e.hp < e.max_hp:
					wounded += 1
		print("[smoke] chevauchement max entre boss : %.1f px (tolérance %.0f)" % [
			_smoke_overlap, SMOKE_MAX_OVERLAP])
		print("[smoke] boss : %d vivants, %d blessés ; %d inspectés (min %d), déplacement max pendant l'infobulle : %.2f px (tolérance %.1f)" % [
			bosses, wounded, _smoke_inspected.size(), SMOKE_MIN_INSPECTED, _smoke_drift, SMOKE_MAX_DRIFT])
		print("[smoke] mini-créatures : %d au plus ensemble (max %d), %d blessées" % [
			_smoke_minis, Nightmare.MINIS_MAX_RUSH, _smoke_minis_wounded])
		ok = (Game.state == "playing" and bosses == world.rush_total and wounded == 0
			and _smoke_overlap <= SMOKE_MAX_OVERLAP
			and _smoke_inspected.size() >= SMOKE_MIN_INSPECTED
			and _smoke_drift <= SMOKE_MAX_DRIFT
			and _smoke_minis <= Nightmare.MINIS_MAX_RUSH and _smoke_minis_wounded == 0)
	if not BossMoves.played.is_empty():
		var moves: Array[String] = []
		for m: String in BossMoves.played:
			moves.append("%s×%d" % [m, BossMoves.played[m]])
		print("[smoke] attaques spéciales : %s" % ", ".join(moves))
	# Archer infernal : aucune flèche au but, c'est que le tir est cassé.
	if Save.is_archer():
		print("[smoke] flèches au but : %d" % world.arrow_hits)
		if world.arrow_hits == 0:
			ok = false
	if world.dodged > 0:
		print("[smoke] attaques de monstres esquivées (épée corrompue) : %d" % world.dodged)
	# Créature vaincue : la victoire passe par l'Œil corrompu ramassé.
	if _smoke_expect_victory and Game.is_chaos() and Save.eyes != 1:
		print("[smoke] Œil corrompu non ramassé")
		ok = false
	print("[smoke] %s — état : %s, vague atteinte : %d, ennemis vivants : %d, or gagné : %d" % [
		"OK" if ok else "ÉCHEC", Game.state, Game.wave, world.enemies.size(), Game.run_gold])
	get_tree().quit(0 if ok else 1)

## Conclave : boss de l'infobulle d'une frame à l'autre. Tant que c'est le
## même, il ne doit pas avoir bougé.
func _track_inspected() -> void:
	var e := world.inspected_boss()
	if e != null:
		_smoke_inspected[e.get_instance_id()] = true
		if e == _smoke_last_inspected:
			_smoke_drift = maxf(_smoke_drift, e.position.distance_to(_smoke_last_pos))
		_smoke_last_pos = e.position
	_smoke_last_inspected = e

func _track_minis() -> void:
	var n := 0
	for e in world.enemies:
		if Nightmare.is_chaos_mini(e):
			n += 1
			if e.hp < e.max_hp:
				_smoke_minis_wounded += 1
	_smoke_minis = maxi(_smoke_minis, n)

## Pilote automatique : marche sur l'ennemi le plus proche et frappe. Dans le
## Conclave, il fait plutôt le tour des boss, un toutes les `SMOKE_VISIT` frames.
func _drive_smoke_player() -> void:
	var p := world.player
	p.hp = p.max_hp
	world.smoke_dir = Vector2.ZERO
	if Game.state != "playing":
		return
	if Game.boss_rush:
		_visit_boss(p)
		return
	# La Créature vaincue, il va ramasser l'Œil corrompu : c'est ce qui gagne.
	if world.eye != null:
		var to_eye := world.eye.position - p.position
		if to_eye.length() > 4.0:
			world.smoke_dir = to_eye.normalized()
		return
	var nearest: Enemy = null
	var best := INF
	for e in world.enemies:
		var d := e.position.distance_to(p.position)
		if d < best:
			best = d
			nearest = e
	if nearest == null:
		return
	var to := nearest.position - p.position
	# L'archer tire de loin ; l'épée frappe à 70 % de sa portée.
	var reach := Data.ARROW_RANGE * 0.5 if Save.is_archer() else float(Save.sword()["range"]) * 0.7
	if to.length() > reach:
		world.smoke_dir = to.normalized()
	if to != Vector2.ZERO:
		p.facing = to.normalized()
	world.do_attack()

func _visit_boss(p: Player) -> void:
	var bosses: Array[Enemy] = []
	for e in world.enemies:
		if e.is_boss:
			bosses.append(e)
	if bosses.is_empty():
		return
	var target := bosses[(world.rush_ticks / SMOKE_VISIT) % bosses.size()]
	var to := target.position - p.position
	# S'arrête au bord de son sprite, dans le rayon de réveil, et frappe.
	if to.length() > target.top() + 50.0:
		world.smoke_dir = to.normalized()
	if to != Vector2.ZERO:
		p.facing = to.normalized()
	world.do_attack()
