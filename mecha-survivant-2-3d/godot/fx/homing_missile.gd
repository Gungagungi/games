class_name HomingMissile
extends Node3D
## Missile à tête chercheuse du Destructeur (v2 : `homing_missile.gd`) : part
## des épaulières, braque vers le mech à `turn_rate` rad/s au plus (pour
## rester esquivable), explose au contact, sur un mur ou au bout de sa vie.
## Le guidage se fait dans le plan XZ ; en hauteur, il descend vers le mech.

const PX := Units.PX
const BOOM_TIME := 0.28
const BODY := Color(0.2, 0.21, 0.26)
const TIP := Color(1.0, 0.86, 0.12)
const FLAME := Color(1.0, 0.55, 0.15)

var direction := Vector2.RIGHT
var speed := 230.0 * PX
var turn_rate := 2.2
var damage := 20.0
var blast_radius := 60.0 * PX
var life := 4.5

var _boom := false

func _ready() -> void:
	Shapes.box(self, Vector3(0.22, 0.22, 0.9), Vector3.ZERO, Shapes.mat(BODY, 0.6, 0.4))
	Shapes.box(self, Vector3(0.24, 0.24, 0.2), Vector3(0, 0, -0.5), Shapes.glow_mat(TIP, 2.5))
	Shapes.box(self, Vector3(0.5, 0.05, 0.2), Vector3(0, 0, 0.35), Shapes.mat(BODY, 0.6, 0.4))
	if not GameState.smoke_test:
		var trail := Shapes.flames(self, Vector3(0, 0, 0.5), 0.1, 10, FLAME)
		trail.direction = Vector3.ZERO
		trail.gravity = Vector3.ZERO
		trail.initial_velocity_max = 0.4

func flat() -> Vector2:
	return Vector2(position.x, position.z)

func _process(delta: float) -> void:
	if not GameState.running or _boom:
		return
	var mech := Mech.find(get_tree())
	if mech != null and mech.alive:
		var want := (mech.flat() - flat()).angle()
		var diff := wrapf(want - direction.angle(), -PI, PI)
		direction = direction.rotated(clampf(diff, -turn_rate * delta, turn_rate * delta))
		position.y = move_toward(position.y, Mech.CENTER_HEIGHT, delta * 2.0)
	var step := direction * speed * delta
	position += Vector3(step.x, 0.0, step.y)
	life -= delta
	look_at(position + Vector3(direction.x, 0.0, direction.y), Vector3.UP)
	var blocked := Village.current != null and Village.current.blocks_point(position)
	if life <= 0.0 or blocked:
		_explode()
	elif mech != null and mech.alive and flat().distance_to(mech.flat()) <= 22.0 * PX + Mech.RADIUS * 0.5:
		_explode()

func _explode() -> void:
	_boom = true
	AudioManager.sfx("shockwave", -8.0)
	EventBus.screen_shake_requested.emit(0.4)
	Blast.spawn(get_parent(), flat(), blast_radius, FLAME)
	var mech := Mech.find(get_tree())
	if mech != null and mech.alive and mech.flat().distance_to(flat()) <= blast_radius + 12.0 * PX:
		mech.take_damage(damage)
	queue_free()
