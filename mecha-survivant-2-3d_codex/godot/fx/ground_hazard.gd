class_name GroundHazard
extends Node3D
## Flaque toxique du Monstre des Égouts (v2 : `ground_hazard.gd`) : blesse le
## mech qui s'y tient, par à-coups de 0,5 s, puis s'efface.

var radius := 60.0 * Units.PX
var lifetime := 6.0
var damage_per_second := 10.0
var color := Color(0.45, 0.85, 0.3)

var _tick := 0.0
var _mat: StandardMaterial3D
var _bubbles: CPUParticles3D

func _ready() -> void:
	_mat = Shapes.ghost_mat(Color(color, 0.55), true)
	Shapes.disc(self, radius, _mat, 0.04)
	if not GameState.smoke_test:
		_bubbles = Shapes.flames(self, Vector3(0, 0.1, 0), radius * 0.7, 10, color.lightened(0.2))
		_bubbles.initial_velocity_max = 0.6

func _process(delta: float) -> void:
	if not GameState.running:
		return
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
		return
	_mat.albedo_color.a = 0.55 * clampf(lifetime / 2.0, 0.0, 1.0)
	_tick -= delta
	if _tick > 0.0:
		return
	var mech := Mech.find(get_tree())
	if mech != null and mech.alive and mech.flat().distance_to(Vector2(position.x, position.z)) <= radius:
		_tick = 0.5
		mech.take_damage(damage_per_second * 0.5)
