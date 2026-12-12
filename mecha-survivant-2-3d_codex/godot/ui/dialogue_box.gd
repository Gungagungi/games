class_name DialogueBox
extends CanvasLayer
## Réplique pausée (v2 : `dialogue_box.gd`) : coupe `GameState.running` (donc
## mech, ennemis, projectiles et vagues) le temps du texte, et le relâche au
## clic, au toucher ou à une touche. En smoke, la réplique passe aussitôt —
## sinon `check.sh` attendrait une entrée qui ne viendra jamais.
##
## `_input` et non `_unhandled_input` : le voile plein écran est un Control,
## qui avalerait le clic avant qu'il n'arrive ici.

## Délai avant qu'une entrée ne ferme la réplique : le clic qui tirait au
## moment où elle s'ouvre ne doit pas la fermer aussitôt.
const ARM_DELAY := 0.4
## Sous le pilote automatique (`?demo`), personne ne clique : la réplique se
## referme seule au bout de ce délai.
const AUTOPILOT_HOLD := 2.5

var _speaker := Label.new()
var _text := Label.new()
var _hint := Label.new()
var _armed := 0.0
var _auto := 0.0
var _queue: Array = []
## État de `GameState.running` à l'ouverture, rendu à la fermeture : une
## réplique peut s'ouvrir par-dessus l'écran de pouvoirs (la mort d'un boss
## conclut sa vague dans le même appel), qui doit rester figé.
var _resume := true
var _panel: PanelContainer

func _ready() -> void:
	layer = 25
	visible = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	EventBus.dialogue_requested.connect(_show)
	var dim := ColorRect.new()
	dim.color = Color(0.0, 0.0, 0.0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	# Centrée au milieu de l'écran par un CenterContainer plein écran. Avant,
	# le panneau était ancré en bas au centre puis déplacé de `-w / 2` en
	# `position.x`, qui se compte depuis le bord gauche du parent et non
	# depuis l'ancre : la réplique sortait à moitié par la gauche.
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("07152af5")
	style.border_color = Color(1.0, 0.55, 0.3, 0.8)
	style.set_border_width_all(1)
	style.border_width_left = 6
	style.set_content_margin_all(18)
	style.set_corner_radius_all(6)
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	_panel = panel
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	panel.add_child(box)
	_speaker.add_theme_font_size_override("font_size", 24)
	_speaker.add_theme_color_override("font_color", Color(1.0, 0.55, 0.3))
	box.add_child(_speaker)
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.add_theme_font_size_override("font_size", 20)
	box.add_child(_text)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_hint.modulate = Color(1.0, 1.0, 1.0, 0.55)
	_hint.add_theme_font_size_override("font_size", 14)
	box.add_child(_hint)

func is_open() -> bool:
	return visible

func _show(speaker: String, text: String) -> void:
	if GameState.smoke_test:
		print("[smoke] réplique — %s : %s" % [speaker, text])
		EventBus.dialogue_finished.emit()
		return
	if visible:
		_queue.append([speaker, text])
		return
	var vp := get_viewport().get_visible_rect().size
	var w := minf(640.0, vp.x - 32.0)
	_panel.custom_minimum_size = Vector2(w, 0)
	_text.custom_minimum_size = Vector2(w - 36.0, 0)
	_speaker.text = speaker
	_text.text = text
	_hint.text = "touche l'écran pour continuer" if GameState.touch_mode else "clic ou touche pour continuer"
	visible = true
	_armed = ARM_DELAY
	_auto = 0.0
	_resume = GameState.running
	GameState.running = false

func _process(delta: float) -> void:
	_armed = maxf(0.0, _armed - delta)
	if visible and GameState.autopilot:
		_auto += delta
		if _auto >= AUTOPILOT_HOLD:
			_close()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	var pressed: bool = (event is InputEventMouseButton and event.pressed) \
		or (event is InputEventScreenTouch and event.pressed) \
		or (event is InputEventKey and event.pressed and not event.echo)
	if not pressed:
		return
	get_viewport().set_input_as_handled()
	if _armed > 0.0:
		return
	_close()

func _close() -> void:
	visible = false
	AudioManager.sfx("ui_click", -6.0)
	if not _queue.is_empty():
		var next: Array = _queue.pop_front()
		GameState.running = _resume
		EventBus.dialogue_finished.emit()
		_show(next[0], next[1])
		return
	GameState.running = _resume
	EventBus.dialogue_finished.emit()
