class_name ClassSelect
extends Control
## Écran « Classe de personnage », ouvert depuis le bouton du menu principal
## (ou la touche C) et posé par-dessus lui. Une carte par classe : on choisit
## une classe débloquée, on achète les autres avec l'or de la forge
## (`Save.buy_class`). Au clavier, 1/2/3 choisissent une classe débloquée —
## une touche n'achète jamais rien — et Échap, C ou Entrée referment.

signal closed

var _cards := {}
var _gold: Label
var _msg: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var dim := ColorRect.new()
	dim.color = Color(0.03, 0.0, 0.0, 0.7)
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(center)
	var panel := PanelContainer.new()
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)

	var title := UiTheme.label("Classe de personnage", 34, UiTheme.GOLD, 6)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	_gold = UiTheme.label("", 18, UiTheme.GOLD, 3)
	_gold.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_gold)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	box.add_child(row)
	for id: String in Data.HERO_CLASS_ORDER:
		var card := Card.new(id)
		card.action.pressed.connect(_pick.bind(id))
		row.add_child(card)
		_cards[id] = card

	_msg = UiTheme.label("", 16, UiTheme.EMBER)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_msg)
	var back_row := CenterContainer.new()
	box.add_child(back_row)
	var back := UiTheme.button("Retour", Vector2(200, 46), 20)
	back.pressed.connect(close)
	back_row.add_child(back)
	var hint := UiTheme.label("1/2/3 : choisir — Échap : retour", 13, UiTheme.MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(hint)

func open() -> void:
	_msg.text = ""
	visible = true
	refresh()

func close() -> void:
	Audio.sfx("click")
	visible = false
	closed.emit()

func refresh() -> void:
	if _gold == null:
		return
	_gold.text = "Or : %d" % Save.gold
	for id: String in _cards:
		(_cards[id] as Card).refresh()

## Classe débloquée : on la choisit. Sinon on l'achète si l'or suffit.
func _pick(id: String) -> void:
	_msg.text = ""
	if Save.owns_class(id):
		Save.hero_class = id
		Save.write()
		Audio.sfx("click")
	elif Save.buy_class(id):
		Audio.sfx("purchase")
	else:
		var cls: Dictionary = Data.HERO_CLASSES[id]
		_msg.text = "%s : il te manque %d or" % [cls["name"], int(cls["cost"]) - Save.gold]
		Audio.sfx("click")
	refresh()

func handle_key(key: Key) -> void:
	match key:
		KEY_ESCAPE, KEY_C, KEY_ENTER, KEY_KP_ENTER:
			close()
		KEY_1, KEY_2, KEY_3, KEY_KP_1, KEY_KP_2, KEY_KP_3:
			var i := (key - KEY_KP_1) if key >= KEY_KP_1 else (key - KEY_1)
			var id: String = Data.HERO_CLASS_ORDER[i]
			if Save.owns_class(id):
				_pick(id)

## Carte d'une classe : icône, nom, effet, et bouton Choisir / Acheter.
class Card extends PanelContainer:
	var id: String
	var action: Button
	var _state: Label

	func _init(class_id: String) -> void:
		id = class_id
		var cls: Dictionary = Data.HERO_CLASSES[id]
		custom_minimum_size = Vector2(230, 0)
		var box := VBoxContainer.new()
		box.add_theme_constant_override("separation", 8)
		add_child(box)
		var icon := TextureRect.new()
		icon.texture = load("res://assets/sprites/ui/%s.png" % cls["icon"])
		icon.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		icon.custom_minimum_size = Vector2(96, 96)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		box.add_child(icon)
		var name_label := UiTheme.label(cls["name"], 20, UiTheme.GOLD, 3)
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(name_label)
		var trait_label := UiTheme.label(cls["trait"], 15, UiTheme.PARCH)
		trait_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		trait_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		trait_label.custom_minimum_size = Vector2(210, 60)
		box.add_child(trait_label)
		_state = UiTheme.label("", 15, UiTheme.MUTED)
		_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(_state)
		action = UiTheme.button("", Vector2(200, 42), 18)
		box.add_child(action)

	func refresh() -> void:
		var cls: Dictionary = Data.HERO_CLASSES[id]
		var owned := Save.owns_class(id)
		var chosen := Save.hero_class == id
		var cost: int = cls["cost"]
		if chosen:
			_state.text = "Classe actuelle"
			action.text = "Choisie"
		elif owned:
			_state.text = "Débloquée"
			action.text = "Choisir"
		else:
			_state.text = "Verrouillée — %d or" % cost
			action.text = "Acheter — %d or" % cost
		action.disabled = chosen
		_state.add_theme_color_override("font_color",
			UiTheme.GOLD if chosen else (UiTheme.PARCH if owned else UiTheme.MUTED))
