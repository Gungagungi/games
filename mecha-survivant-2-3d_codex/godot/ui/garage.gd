class_name Garage
extends CanvasLayer
## Le garage, depuis l'écran-titre : les 20 skins du mech, ce qu'ils
## apportent et combien de points il reste à gagner pour chacun.
##
## Le panneau occupe la gauche de l'écran ; à droite, le mech du titre porte
## le skin sélectionné pendant que la caméra en fait le tour (`preview`).
## Un skin verrouillé s'y montre en silhouette noire.

signal preview(index: int, silhouette: bool)
## La caméra du titre, décalée pour montrer le mech à droite du panneau.
var camera: CameraRig
signal closed()

const COLUMNS := 5
const CELL := Vector2(78, 54)

const Palette := preload("res://ui/palette.gd")
var _panel := PanelContainer.new()
var _points := Label.new()
var _grid := GridContainer.new()
var _name := Label.new()
var _status := Label.new()
var _desc: Label
var _stats: Label
var _equip := Button.new()
var _cells: Array[Button] = []
var _selected := 0

func _ready() -> void:
	layer = 22
	visible = false
	var style := StyleBoxFlat.new()
	style.bg_color = Color("07152af2")
	style.border_color = Color(1.0, 0.8, 0.4, 0.5)
	style.border_width_right = 2
	style.set_content_margin_all(16)
	_panel.add_theme_stylebox_override("panel", style)
	_panel.set_anchors_preset(Control.PRESET_LEFT_WIDE)
	add_child(_panel)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_panel.add_child(scroll)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	var title := _label(box, 34, Color(1, 0.8, 0.4))
	title.text = "GARAGE"
	_points.add_theme_font_size_override("font_size", 18)
	_points.add_theme_color_override("font_color", Color(1, 0.92, 0.7))
	box.add_child(_points)
	var hint := _label(box, 13, Color(1, 1, 1, 0.6))
	hint.text = "Boss 20 pts · mort-vivant 15 · squelette de feu et fantôme 10 · squelette, zombie, flameling 5"
	_grid.columns = COLUMNS
	_grid.add_theme_constant_override("h_separation", 6)
	_grid.add_theme_constant_override("v_separation", 6)
	box.add_child(_grid)
	for i in Skins.count():
		var b := Button.new()
		b.custom_minimum_size = CELL
		b.focus_mode = Control.FOCUS_NONE
		Palette.style_button(b, false, true)
		b.clip_text = true
		b.add_theme_font_size_override("font_size", 13)
		b.pressed.connect(_select.bind(i))
		_grid.add_child(b)
		_cells.append(b)
	box.add_child(HSeparator.new())
	_name.add_theme_font_size_override("font_size", 26)
	box.add_child(_name)
	_status.add_theme_font_size_override("font_size", 16)
	box.add_child(_status)
	_desc = _label(box, 16, Color(1, 1, 1, 0.9))
	_stats = _label(box, 15, Color(0.75, 0.95, 1.0))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	_equip.text = "ÉQUIPER"
	_equip.custom_minimum_size = Vector2(150, 46)
	_equip.focus_mode = Control.FOCUS_NONE
	_equip.add_theme_font_size_override("font_size", 20)
	_equip.pressed.connect(_on_equip)
	row.add_child(_equip)
	var back := Button.new()
	back.text = "RETOUR"
	back.custom_minimum_size = Vector2(150, 46)
	back.focus_mode = Control.FOCUS_NONE
	back.add_theme_font_size_override("font_size", 20)
	back.pressed.connect(close)
	Palette.style_button(back)
	Palette.style_button(_equip, true)
	row.add_child(back)

func _label(parent: Control, size: int, col: Color) -> Label:
	var l := Label.new()
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	parent.add_child(l)
	return l

func open() -> void:
	var vp := get_viewport().get_visible_rect().size
	var w := minf(COLUMNS * (CELL.x + 6) + 40, vp.x * 0.62)
	_panel.custom_minimum_size = Vector2(w, 0)
	_panel.size = Vector2(w, vp.y)
	# Écran étroit (téléphone) : des cases plus petites pour tenir sur cinq colonnes.
	var cell := CELL
	if w < COLUMNS * (CELL.x + 6) + 40:
		cell = Vector2((w - 40) / COLUMNS - 6, CELL.y)
	for b in _cells:
		b.custom_minimum_size = cell
	visible = true
	if camera != null:
		camera.lateral_target = -3.6
	_select(Progress.skin)

func close() -> void:
	AudioManager.sfx("ui_click", -6.0)
	visible = false
	if camera != null:
		camera.lateral_target = CameraRig.SHOULDER
	preview.emit(Progress.skin, false)
	closed.emit()

func _unhandled_input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()

func _select(i: int) -> void:
	_selected = i
	var sk := Skins.get_skin(i)
	var pts := Progress.points
	var unlocked := Skins.is_unlocked(i, pts)
	_points.text = "Points : %d   ·   %d / %d skins débloqués" % [pts, Skins.unlocked_count(pts), Skins.count()]
	for k in _cells.size():
		var b := _cells[k]
		var ok := Skins.is_unlocked(k, pts)
		b.text = "%d\n%s" % [k + 1, str(Skins.get_skin(k)["name"]) if ok else "verrou"]
		var col := Color(1, 1, 1)
		if k == Progress.skin:
			col = Color(1.0, 0.82, 0.35)
		elif not ok:
			col = Color(0.5, 0.5, 0.55)
		elif Skins.is_elite(k):
			col = Color(0.65, 0.9, 1.0)
		b.add_theme_color_override("font_color", col)
		b.add_theme_color_override("font_hover_color", col.lightened(0.2))
		b.modulate = Color(1.4, 1.4, 1.4) if k == i else Color(1, 1, 1)
	_name.text = "%d · %s%s" % [i + 1, sk["name"], "  (élite)" if Skins.is_elite(i) else ""]
	if i == Progress.skin:
		_status.text = "Équipé"
		_status.add_theme_color_override("font_color", Color(1.0, 0.82, 0.35))
	elif unlocked:
		_status.text = "Débloqué"
		_status.add_theme_color_override("font_color", Color(0.55, 1.0, 0.6))
	else:
		_status.text = "Verrouillé : encore %d points (seuil %d)" % [int(sk["cost"]) - pts, int(sk["cost"])]
		_status.add_theme_color_override("font_color", Color(1.0, 0.5, 0.4))
	_desc.text = ("Trait : " if Skins.is_elite(i) else "") + str(sk["desc"])
	_stats.text = Skins.describe_bonuses(i)
	_equip.disabled = not unlocked or i == Progress.skin
	_equip.text = "ÉQUIPÉ" if i == Progress.skin else "ÉQUIPER"
	preview.emit(i, not unlocked)
	AudioManager.sfx("ui_click", -10.0)

func _on_equip() -> void:
	if Progress.equip(_selected):
		AudioManager.sfx("upgrade_pick")
		_select(_selected)
