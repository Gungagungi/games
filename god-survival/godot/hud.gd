extends CanvasLayer

signal play
signal visit
signal resume
signal leave

const GOLD := Color("#ebc685")
const PAPER := Color("#f0eee7")
const MUTED := Color("#bfc8d0")
const PANEL := Color("#1c2943ee")

var menu: PanelContainer
var menu_detail: Label
var menu_stats: Label
var pause: PanelContainer
var combat: Control
var level_label: Label
var objective: Label
var points_label: Label
var health_label: Label
var health_bar: ProgressBar
var hint: Label
var reticle: ColorRect
var hit_tint: ColorRect

func _ready() -> void:
	var root := Control.new()
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	combat = Control.new()
	combat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(combat)
	combat.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hit_tint = ColorRect.new()
	hit_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hit_tint.color = Color.TRANSPARENT
	combat.add_child(hit_tint)
	hit_tint.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var status := card(combat, Vector2(26, 22), Vector2(359, 0), Control.PRESET_TOP_LEFT)
	level_label = line(status, "", 23, PAPER)
	objective = line(status, "", 16, MUTED)
	var balance := card(combat, Vector2(-190, 22), Vector2(164, 0), Control.PRESET_TOP_RIGHT)
	points_label = line(balance, "", 21, GOLD)
	var vitality := card(combat, Vector2(26, -110), Vector2(283, 0), Control.PRESET_BOTTOM_LEFT)
	health_label = line(vitality, "", 17, PAPER)
	health_bar = ProgressBar.new()
	health_bar.custom_minimum_size = Vector2(240, 13)
	health_bar.show_percentage = false
	health_bar.add_theme_stylebox_override("background", flat(Color("#2d3747")))
	health_bar.add_theme_stylebox_override("fill", flat(Color("#d4ad71")))
	vitality.add_child(health_bar)

	hint = Label.new()
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_font_size_override("font_size", 17)
	hint.add_theme_color_override("font_color", PAPER)
	hint.add_theme_constant_override("outline_size", 8)
	combat.add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hint.offset_left = -500
	hint.offset_top = -76
	hint.offset_right = 500
	hint.offset_bottom = -26

	var aim := Control.new()
	aim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	combat.add_child(aim)
	aim.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	for stroke in [Rect2(-12, -1, 7, 2), Rect2(5, -1, 7, 2), Rect2(-1, -12, 2, 7), Rect2(-1, 5, 2, 7)]:
		var mark := ColorRect.new()
		mark.position = stroke.position
		mark.size = stroke.size
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.color = Color("#ffffffe0")
		aim.add_child(mark)
	reticle = ColorRect.new()
	reticle.position = Vector2(-2, -2)
	reticle.size = Vector2(4, 4)
	reticle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	aim.add_child(reticle)

	var menu_layout := card(root, Vector2(48, -235), Vector2(425, 470), Control.PRESET_CENTER_LEFT)
	menu = menu_layout.get_parent().get_parent()
	line(menu_layout, "GOD\nSURVIVAL", 56, PAPER)
	menu_detail = line(menu_layout, "", 19, PAPER)
	menu_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	menu_stats = line(menu_layout, "", 17, GOLD)
	button(menu_layout, "Commencer au niveau 1", play)
	button(menu_layout, "Visiter le podium", visit)
	line(menu_layout, "ZQSD / WASD / flèches · Déplacements\nSouris · Viser     Clic gauche · Frapper\nÉchap · Pause     E · Acheter une évolution", 15, MUTED)

	var pause_layout := card(root, Vector2(-173, -113), Vector2(346, 226), Control.PRESET_CENTER)
	pause = pause_layout.get_parent().get_parent()
	line(pause_layout, "Pause", 32, PAPER)
	button(pause_layout, "Reprendre", resume)
	button(pause_layout, "Retour au menu", leave)
	pause.hide()

func card(parent: Control, offset: Vector2, dimensions: Vector2, preset: Control.LayoutPreset) -> VBoxContainer:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", flat(PANEL, Color("#74839761")))
	parent.add_child(panel)
	panel.set_anchors_and_offsets_preset(preset)
	panel.offset_left = offset.x
	panel.offset_top = offset.y
	panel.offset_right = offset.x + dimensions.x
	panel.offset_bottom = offset.y + dimensions.y
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var margin := MarginContainer.new()
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["top", "bottom", "left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 17)
	panel.add_child(margin)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.add_theme_constant_override("separation", 9)
	margin.add_child(stack)
	return stack

func line(parent: Control, value: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)
	return label

func button(parent: Control, value: String, action: Signal) -> void:
	var control := Button.new()
	control.text = value
	control.custom_minimum_size.y = 42
	control.add_theme_font_size_override("font_size", 17)
	control.add_theme_stylebox_override("normal", flat(Color("#283343"), Color("#728298")))
	control.add_theme_stylebox_override("hover", flat(Color("#3a485a"), GOLD))
	control.add_theme_stylebox_override("pressed", flat(Color("#55462f"), GOLD))
	control.pressed.connect(func(): action.emit())
	parent.add_child(control)

func flat(color: Color, border := Color.TRANSPARENT) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(9)
	return style
