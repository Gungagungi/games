class_name Projectile
extends Node2D
## Brique (Destruction), épée lancée (Soldat blessé) ou trait d'ombre.
## Déplacé par `World`.

var velocity := Vector2.ZERO
var dmg := 1.0
var radius := 6.0
var leaf := false
var brick := false
var sword := false
## Tiré par un boss : l'épée corrompue n'en esquive pas (`World.dodges`).
var from_boss := true
var spin := 0.0

var _sprite: Sprite2D

func _ready() -> void:
	_sprite = Sprite2D.new()
	var tint := Color(1, 0.3, 0.1, 0.7) if brick else Color(0.7, 0.35, 1, 0.8)
	if leaf:
		tint = Color("98ee46")
		material = Fx.unshaded()
	elif sword:
		tint = Color(0.85, 0.85, 0.95, 0.6)
		_sprite.texture = load("res://assets/sprites/fx/sword.png")
		_sprite.material = Fx.unshaded()
		_sprite.scale = Vector2.ONE * 2.0
	elif brick:
		_sprite.texture = load("res://assets/sprites/fx/brick.png")
		_sprite.scale = Vector2.ONE * (radius / 4.0)
	else:
		_sprite.texture = load("res://assets/sprites/fx/bolt.png")
		_sprite.modulate = Color(0.9, 0.55, 1.0)
		_sprite.material = Fx.unshaded()
		_sprite.scale = Vector2.ONE * (radius / 5.0)
	add_child(Fx.light(Color(tint, 1.0), 0.5 + radius / 12.0, 0.8))
	add_child(Fx.trail(tint))
	add_child(_sprite)

func _draw() -> void:
	if leaf:
		draw_colored_polygon(PackedVector2Array([Vector2(-8, 0), Vector2(-4, -5),
			Vector2(3, -5), Vector2(11, 0), Vector2(3, 5), Vector2(-4, 5)]), Color("65c735"))
		draw_line(Vector2(-11, 0), Vector2(8, 0), Color("edff99"), 2)

func _process(_delta: float) -> void:
	if leaf:
		rotation = velocity.angle()
	elif sword:
		# La lame du sprite pointe en haut à droite (−45°).
		_sprite.rotation = velocity.angle() + PI / 4.0
	else:
		_sprite.rotation = spin if brick else velocity.angle()
