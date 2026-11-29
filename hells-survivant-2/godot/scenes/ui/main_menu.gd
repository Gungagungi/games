class_name MainMenu
extends Control
## Choix de l'arène : difficulté, élément des monstres, classe de personnage,
## accès à la forge et au Conclave des boss.

signal start_requested
signal shop_requested
signal boss_rush_requested

var _diff_buttons := {}
var _elem_buttons := {}
var _class_buttons := {}
var _class_trait: Label
## Message après un achat refusé (or insuffisant), à la place de la description.
var _class_msg := ""
var _trait: Label
var _wave_label: Label
var _wave_info: Label
var _equip: Label
var _hints: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.0, 0.0, 0.5)
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var box := VBoxContainer.new()
	# Serré : la rangée des classes doit tenir dans les 600 px de haut.
	box.add_theme_constant_override("separation", 4)
	panel.add_child(box)

	var title := UiTheme.label("Hell's Survivant II", 40, UiTheme.GOLD, 8)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	var subtitle := UiTheme.label("Choisis ton arène", 20, UiTheme.EMBER, 4)
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(subtitle)

	box.add_child(_section("Difficulté"))
	var diffs := HBoxContainer.new()
	diffs.alignment = BoxContainer.ALIGNMENT_CENTER
	diffs.add_theme_constant_override("separation", 12)
	box.add_child(diffs)
	for id in Data.DIFFICULTY_ORDER:
		# Même présentation que les éléments : sprite à gauche, texte aligné.
		var b := UiTheme.button(Data.DIFFICULTIES[id]["label"], Vector2(176, 40))
		b.icon = load("res://assets/sprites/ui/difficulty_%s.png" % id)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.pressed.connect(_pick_difficulty.bind(id))
		diffs.add_child(b)
		_diff_buttons[id] = b

	box.add_child(_section("Élément des monstres"))
	var grid_center := CenterContainer.new()
	box.add_child(grid_center)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	grid_center.add_child(grid)
	for id in Data.ELEMENT_ORDER:
		var elem: Dictionary = Data.ELEMENTS[id]
		var b := UiTheme.button(elem["label"], Vector2(168, 42))
		b.icon = load("res://assets/sprites/monsters/%s.png" % elem["sprite"])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		var glow: Color = elem["glow"]
		var color: Color = elem["color"]
		var selected := UiTheme.button_style(color.darkened(0.3), glow)
		selected.set_border_width_all(3)
		b.add_theme_stylebox_override("pressed", selected)
		b.add_theme_stylebox_override("hover_pressed", selected)
		b.pressed.connect(_pick_element.bind(id))
		grid.add_child(b)
		_elem_buttons[id] = b
	_trait = UiTheme.label("", 15, UiTheme.MUTED)
	_trait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_trait)

	box.add_child(_section("Classe de personnage"))
	var classes := HBoxContainer.new()
	classes.alignment = BoxContainer.ALIGNMENT_CENTER
	classes.add_theme_constant_override("separation", 12)
	box.add_child(classes)
	for id in Data.HERO_CLASS_ORDER:
		var cls: Dictionary = Data.HERO_CLASSES[id]
		var b := UiTheme.button(cls["label"], Vector2(176, 40))
		b.icon = load("res://assets/sprites/ui/%s.png" % cls["icon"])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.toggle_mode = true
		b.pressed.connect(_pick_class.bind(id))
		classes.add_child(b)
		_class_buttons[id] = b
	_class_trait = UiTheme.label("", 15, UiTheme.MUTED)
	_class_trait.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_class_trait)

	# Sélecteur de niveau : départ direct à la vague choisie (« téléportation »).
	box.add_child(_section("Vague de départ"))
	var waves := HBoxContainer.new()
	waves.alignment = BoxContainer.ALIGNMENT_CENTER
	waves.add_theme_constant_override("separation", 8)
	box.add_child(waves)
	for step: int in [-5, -1]:
		waves.add_child(_wave_button(step))
	_wave_label = UiTheme.label("", 22, UiTheme.GOLD, 4)
	_wave_label.custom_minimum_size = Vector2(130, 0)
	_wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wave_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	waves.add_child(_wave_label)
	for step: int in [1, 5]:
		waves.add_child(_wave_button(step))
	_wave_info = UiTheme.label("", 14, UiTheme.MUTED)
	_wave_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_wave_info)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 20)
	box.add_child(actions)
	var start := UiTheme.button("Entrer dans l'arène", Vector2(220, 46), 20)
	start.pressed.connect(func() -> void:
		Audio.sfx("click")
		start_requested.emit())
	actions.add_child(start)
	# Niveau spécial : ignore l'élément et la vague, garde la difficulté.
	var rush := UiTheme.button(Data.BOSS_RUSH["name"], Vector2(220, 46), 20)
	rush.icon = load("res://assets/sprites/monsters/%s.png" % Data.final_boss("ombre")["sprite"])
	rush.pressed.connect(func() -> void:
		Audio.sfx("click")
		boss_rush_requested.emit())
	actions.add_child(rush)
	var shop := UiTheme.button("Forge infernale", Vector2(220, 46), 20)
	shop.pressed.connect(func() -> void:
		Audio.sfx("click")
		shop_requested.emit())
	actions.add_child(shop)

	_equip = UiTheme.label("", 14, UiTheme.MUTED)
	_equip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_equip)
	_hints = UiTheme.label("", 13, UiTheme.MUTED)
	_hints.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_hints)

	var version := UiTheme.label(GameVersion.read(), 12, UiTheme.MUTED)
	add_child(version)
	version.set_anchor_and_offset(SIDE_LEFT, 0.0, 10)
	version.set_anchor_and_offset(SIDE_TOP, 1.0, -24)
	version.set_anchor_and_offset(SIDE_BOTTOM, 1.0, 0)
	refresh()

func _section(text: String) -> Label:
	var l := UiTheme.label(text, 18, Color.WHITE, 4)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	return l

func _wave_button(step: int) -> Button:
	var text := ("−%d" if step < 0 else "+%d") % absi(step)
	var b := UiTheme.button(text, Vector2(56, 34), 18)
	b.pressed.connect(func() -> void:
		Game.set_start_wave(Game.start_wave + step)
		Audio.sfx("click")
		refresh())
	return b

func _pick_difficulty(id: String) -> void:
	Game.difficulty = id
	Audio.sfx("click")
	refresh()

## Classe débloquée : on la choisit. Sinon on l'achète si l'or suffit.
func _pick_class(id: String) -> void:
	_class_msg = ""
	if Save.owns_class(id):
		Save.hero_class = id
		Save.write()
		Audio.sfx("click")
	elif Save.buy_class(id):
		Audio.sfx("purchase")
	else:
		var cls: Dictionary = Data.HERO_CLASSES[id]
		_class_msg = "%s : %d or pour la débloquer, il t'en manque %d" % [
			cls["name"], cls["cost"], int(cls["cost"]) - Save.gold]
		Audio.sfx("click")
	refresh()

func _pick_element(id: String) -> void:
	Game.element = id
	Game.set_start_wave(Game.start_wave)
	Audio.sfx("click")
	refresh()

func refresh() -> void:
	if _trait == null:
		return
	for id in _diff_buttons:
		(_diff_buttons[id] as Button).set_pressed_no_signal(id == Game.difficulty)
	for id in _elem_buttons:
		(_elem_buttons[id] as Button).set_pressed_no_signal(id == Game.element)
	for id: String in _class_buttons:
		var b := _class_buttons[id] as Button
		b.set_pressed_no_signal(id == Save.hero_class)
		var c: Dictionary = Data.HERO_CLASSES[id]
		b.text = String(c["label"]) if Save.owns_class(id) else "%s — %d or" % [c["label"], c["cost"]]
	var cls: Dictionary = Data.HERO_CLASSES[Save.hero_class]
	_class_trait.text = _class_msg if _class_msg != "" else "%s : %s" % [cls["name"], cls["trait"]]
	var elem := Game.elem()
	var final := Data.final_boss(Game.element)
	var tag := "  —  boss final en vague %d" % final["wave"] if not final.is_empty() else ""
	_trait.text = "%s : %s%s" % [elem["label"], elem["trait"], tag]
	_wave_label.text = "Vague %d" % Game.start_wave
	_wave_info.text = _wave_description(Game.start_wave)
	_equip.text = "Équipement : %s — %s — Or : %d" % [
		Save.item_name(Save.sword(), true), Save.item_name(Save.armor(), false), Save.gold]
	if Save.eyes > 0:
		_equip.text += " — Œil corrompu : %d" % Save.eyes
	_hints.text = "QD : difficulté — ZS : élément — C : classe — AE : vague — Entrée : combattre — B : conclave — I : forge — M : %s" % (
		"réactiver le son" if Save.muted else "couper le son")

func _wave_description(w: int) -> String:
	if Data.is_final_boss_wave(Game.element, w):
		return "Boss final : %s" % Data.final_boss(Game.element)["name"]
	if Data.is_boss_wave(w):
		if Game.is_chaos():
			return "Vague de boss (tiré au hasard)" if w <= 35 else "Vague ordinaire"
		return "Vague de boss : %s" % Data.BOSS_NAMES[Game.element]
	return "Prochain boss en vague %d" % (w + 5 - w % 5)

## Commandes clavier de la v1. Z/S bouclent sur les 7 éléments et le Chaos :
## la v1 bouclait sur 6 et sautait l'Ombre au clavier.
func handle_key(key: Key) -> void:
	var d := Data.DIFFICULTY_ORDER.find(Game.difficulty)
	var e := Data.ELEMENT_ORDER.find(Game.element)
	var nd := Data.DIFFICULTY_ORDER.size()
	var ne := Data.ELEMENT_ORDER.size()
	match key:
		KEY_Q, KEY_LEFT:
			Game.difficulty = Data.DIFFICULTY_ORDER[(d - 1 + nd) % nd]
		KEY_D, KEY_RIGHT:
			Game.difficulty = Data.DIFFICULTY_ORDER[(d + 1) % nd]
		KEY_Z, KEY_UP:
			Game.element = Data.ELEMENT_ORDER[(e - 1 + ne) % ne]
			Game.set_start_wave(Game.start_wave)
		KEY_S, KEY_DOWN:
			Game.element = Data.ELEMENT_ORDER[(e + 1) % ne]
			Game.set_start_wave(Game.start_wave)
		KEY_C:
			# Seulement parmi les classes débloquées : une touche n'achète rien.
			var c := Save.owned_classes.find(Save.hero_class)
			Save.hero_class = Save.owned_classes[(c + 1) % Save.owned_classes.size()]
			Save.write()
			_class_msg = ""
		KEY_A, KEY_PAGEDOWN:
			Game.set_start_wave(Game.start_wave - 1)
		KEY_E, KEY_PAGEUP:
			Game.set_start_wave(Game.start_wave + 1)
		KEY_ENTER, KEY_KP_ENTER, KEY_SPACE:
			start_requested.emit()
			return
		KEY_B:
			boss_rush_requested.emit()
			return
		_:
			return
	refresh()
