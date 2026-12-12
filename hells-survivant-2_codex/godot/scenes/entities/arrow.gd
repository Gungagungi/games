class_name Arrow
extends Node2D
## Flèche de l'Archer infernal. Déplacée par `World` (`_update_arrows`), qui
## la retire au premier ennemi touché ou au bout de `Data.ARROW_RANGE`.
## Dessinée en code : hampe, pointe et empennage, à la couleur de l'estoc de
## l'épée équipée (magenta si elle est corrompue).

var velocity := Vector2.ZERO
var dmg := 1.0
var travelled := 0.0
var color := Color.WHITE

func _ready() -> void:
	material = Fx.unshaded()
	add_child(Fx.light(color, 0.6, 0.7))
	add_child(Fx.trail(Color(color, 0.6)))
	rotation = velocity.angle()

func _draw() -> void:
	# Pointe vers +x ; `rotation` suit la trajectoire.
	const WOOD := Color(0.55, 0.36, 0.2)
	draw_line(Vector2(-16, 0), Vector2(8, 0), WOOD, 2.0)
	draw_colored_polygon(PackedVector2Array([Vector2(14, 0), Vector2(6, -4), Vector2(6, 4)]), color)
	for side: float in [-1.0, 1.0]:
		draw_colored_polygon(PackedVector2Array([
			Vector2(-10, 0), Vector2(-16, 4.0 * side), Vector2(-19, 4.0 * side), Vector2(-14, 0)]),
			Color(0.75, 0.12, 0.1))
