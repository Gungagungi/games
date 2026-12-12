class_name TitanDecoy
extends Boss
## Le Titan de la Mort annoncé depuis la v1 — qui n'a qu'1 point de vie (v2 :
## `titan_decoy.gd`). Il ouvre le jeu à la vague 1 : sa barre s'affiche
## pleine, le premier coup la vide. Sa mort ne passe pas par `boss_defeated`
## (qui conclurait la vague) mais par `titan_decoy_defeated`, que
## `WaveManager` relaie en réplique ; la vague se termine ensuite normalement.

func configure_boss(tier: int) -> void:
	super(tier)
	type_id = "titan"
	display_name = "Titan de la Mort"
	radius = 68.0 * PX
	color = Color(0.72, 0.24, 0.28)
	bar_color = Color(0.85, 0.25, 0.3)
	phase_hp = [1.0]
	max_hp = phase_hp[0]
	hp = max_hp

## Un géant d'os noircis, crâne cornu, faux immense.
func _build_body() -> void:
	height = 10.5
	var bone := skin(Color(0.55, 0.5, 0.45), 0.0, 0.8)
	var dark := skin(Color(0.2, 0.08, 0.1), 0.2, 0.7)
	var robe := skin(color.darkened(0.5), 0.0, 1.0)
	var eye := Shapes.glow_mat(Color(1.0, 0.2, 0.15), 3.5)
	for side in [-1.0, 1.0]:
		var hip := Shapes.pivot(_body, Vector3(1.1 * side, 4.6, 0))
		Shapes.box(hip, Vector3(0.6, 4.6, 0.6), Vector3(0, -2.3, 0), bone)
		Shapes.box(hip, Vector3(1.0, 0.5, 1.6), Vector3(0, -4.5, -0.3), dark)
		_legs.append(hip)
	Shapes.cylinder(_body, 1.6, 4.2, Vector3(0, 4.4, 0), robe, 10, 2.4)
	Shapes.box(_body, Vector3(3.6, 3.0, 1.8), Vector3(0, 7.2, 0), dark)
	for i in 4:
		Shapes.box(_body, Vector3(3.0 - i * 0.3, 0.2, 1.9), Vector3(0, 6.3 + i * 0.6, -0.05), bone)
	Shapes.box(_body, Vector3(5.2, 0.8, 1.6), Vector3(0, 8.6, 0), bone)
	Shapes.box(_body, Vector3(1.8, 1.9, 1.8), Vector3(0, 9.8, -0.2), bone)
	Shapes.box(_body, Vector3(1.0, 0.5, 0.3), Vector3(0, 9.1, -1.1), dark)
	Shapes.box(_body, Vector3(0.4, 0.3, 0.1), Vector3(-0.45, 10.0, -1.12), eye)
	Shapes.box(_body, Vector3(0.4, 0.3, 0.1), Vector3(0.45, 10.0, -1.12), eye)
	for side in [-1.0, 1.0]:
		var horn := Shapes.cylinder(_body, 0.28, 2.0, Vector3(1.1 * side, 11.0, 0), dark, 6, 0.0)
		horn.rotation.z = -0.6 * side
		Shapes.box(_body, Vector3(0.5, 3.8, 0.5), Vector3(2.8 * side, 6.6, -0.6), bone)
		Shapes.cylinder(_body, 0.85, 1.05, Vector3(2.62*side, 8.67, -0.28), dark, 6, 0.52)
		Shapes.cylinder(_body, 0.87, 0.13, Vector3(2.62*side, 8.22, -0.28), eye, 6, 0.82)
		var spike := Shapes.cylinder(_body, 0.36, 1.65, Vector3(3.0*side, 9.5, -0.28), bone, 6, 0.0)
		spike.rotation.z = -side * 0.52
		var brow := Shapes.box(_body, Vector3(1.1, 0.26, 0.27), Vector3(0.5*side, 10.27, -1.14), dark)
		brow.rotation.z = side * 0.32
	var gem := Shapes.box(_body, Vector3(0.83,0.83,0.35), Vector3(0,7.36,-1.18), eye)
	gem.rotation.z = PI/4
	var scythe := Shapes.pivot(_body, Vector3(2.8, 4.8, -1.2))
	Shapes.cylinder(scythe, 0.15, 9.0, Vector3(0, 2.0, 0), Shapes.mat(Color(0.25, 0.18, 0.1)), 6)
	var blade := Shapes.box(scythe, Vector3(0.12, 0.8, 4.0), Vector3(0, 6.2, -1.8), Shapes.mat(Color(0.7, 0.72, 0.78), 0.9, 0.2))
	blade.rotation.x = -0.3

## Il n'a pas le temps d'agir : un coup suffit.
func _behaviour(delta: float) -> void:
	_face(mech_flat() - flat(), delta)

func _on_hp_depleted() -> void:
	_fall()
	EventBus.titan_decoy_defeated.emit()
