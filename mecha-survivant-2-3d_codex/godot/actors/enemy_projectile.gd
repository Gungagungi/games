class_name EnemyProjectile
extends Node3D
## Projectile ennemi : flèche, flèche enflammée, boule de feu (v2 :
## `enemy_projectile.gd`). Vole en ligne droite vers où était le mech, meurt
## sur un mur, et embrase le mech à l'impact si `ignite_dps` > 0.

var direction := Vector3.FORWARD
var speed := 18.0
var damage := 5.0
var radius := 0.3
var color := Color.WHITE
var kind := "arrow"
var ignite_dps := 0.0
var ignite_duration := 0.0
var impact_sfx := ""
var life := 5.0
## Secondes pendant lesquelles les murs ne l'arrêtent pas : les boss
## traversent les ruines, leurs tirs doivent pouvoir sortir du mur où ils
## se tiennent.
var wall_grace := 0.0

func setup(from: Vector3, dir: Vector3, spd: float, dmg: float, r: float, col: Color, k: String) -> void:
	position = from
	direction = dir
	speed = spd
	damage = dmg
	radius = r
	color = col
	kind = k

func _ready() -> void:
	if kind == "ball":
		# Boule de métal (robots du Destructeur, Robot géant mutant).
		Shapes.sphere(self, radius, Vector3.ZERO, Shapes.mat(color, 0.8, 0.3), 10)
	elif kind == "arrow":
		var shaft := Shapes.box(self, Vector3(0.05, 0.05, 1.0), Vector3.ZERO, Shapes.mat(Color(0.45, 0.35, 0.22)))
		shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		Shapes.box(self, Vector3(0.12, 0.12, 0.18), Vector3(0, 0, -0.5), Shapes.mat(color, 0.5, 0.4))
	elif kind == "fire_arrow":
		# Flèche enflammée (squelette de feu) : une vraie flèche, pointe
		# incandescente et petite traînée de flammes, et non plus une boule.
		var shaft := Shapes.box(self, Vector3(0.04, 0.04, 0.7), Vector3.ZERO, Shapes.mat(Color(0.3, 0.2, 0.12)))
		shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var tip := Shapes.box(self, Vector3(0.09, 0.09, 0.16), Vector3(0, 0, -0.38), Shapes.glow_mat(color, 3.0))
		tip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not GameState.smoke_test:
			var fire := Shapes.flames(self, Vector3(0, 0, -0.3), 0.07, 6, color)
			fire.direction = Vector3.ZERO
			fire.gravity = Vector3(0, 0.8, 0)
			fire.initial_velocity_max = 0.4
			fire.scale_amount_min = 0.5
			fire.scale_amount_max = 0.5
	else:
		# Boule de feu : cœur lumineux et traînée.
		var core := Shapes.sphere(self, maxf(radius, 0.18), Vector3.ZERO, Shapes.glow_mat(color, 3.0), 8)
		core.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if not GameState.smoke_test:
			var trail := Shapes.flames(self, Vector3.ZERO, radius * 0.6, 10, color)
			trail.direction = Vector3.ZERO
			trail.gravity = Vector3(0, 0.8, 0)
			trail.initial_velocity_max = 0.6
	look_at(position + direction, Vector3.UP if absf(direction.y) < 0.99 else Vector3.RIGHT)

func _process(delta: float) -> void:
	if not GameState.running:
		return
	var from := position
	var to := from + direction * speed * delta
	life -= delta
	wall_grace -= delta
	var mech := get_tree().get_first_node_in_group("player") as Mech
	if mech != null and mech.alive:
		var c := mech.center()
		var closest := Geometry3D.get_closest_point_to_segment(c, from, to)
		var reach := radius + (.42 if mech.pilot else Mech.RADIUS)
		# Le mech est une capsule : on mesure à plat, et la hauteur à part.
		if Vector2(closest.x - c.x, closest.z - c.z).length() < reach and closest.y < (1.93 if mech.pilot else Mech.HEIGHT) + radius:
			_hit(mech)
			return
	if life <= 0.0 or (wall_grace <= 0.0 and Village.current != null and Village.current.segment_hit(from, to, 0.35) != null):
		if kind != "arrow":
			Shapes.burst(get_parent(), position, color, 4 if kind == "fire_arrow" else 8, 4.0, 0.12, true)
		queue_free()
		return
	position = to

func _hit(mech: Mech) -> void:
	# L'embrasement d'abord : le coup donne au mech un instant
	# d'invulnérabilité, qui empêcherait sinon l'embrasement de prendre.
	if ignite_dps > 0.0:
		mech.ignite(ignite_dps, ignite_duration)
	mech.take_damage(damage)
	if impact_sfx != "":
		AudioManager.sfx(impact_sfx, -4.0)
	if kind != "arrow":
		Shapes.burst(get_parent(), position, color, 12, 5.0, 0.14, true)
	queue_free()
