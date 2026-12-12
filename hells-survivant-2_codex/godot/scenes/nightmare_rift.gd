extends Node2D
## Entrée du boss du Chaos, au même pas fixe que le combat.
const DURATION := 218
var age := 0
var boss: Enemy

func _phase(start: float, stop: float) -> float:
	return smoothstep(start, stop, float(age))

func tick(world: World) -> void:
	age += 1
	if age == 85 or age == 130:
		world.shake(6.0)
		Audio.sfx("boss_charge", 0.58, 0.0)
	if age == DURATION:
		world.shake(10.0)
		Audio.sfx("boss_warning", 0.65, 0.0)
	var emerge := _phase(128, 207)
	var fall := clampf((age - 195.0) / 23.0, 0.0, 1.0)
	boss.visible = emerge > 0
	boss.modulate.a = _phase(128, 171)
	boss.scale = Vector2.ONE * lerpf(0.25, 1.0, emerge)
	boss.position = position + Vector2.DOWN * (26 * emerge + 64 * fall * fall)
	queue_redraw()

func _draw() -> void:
	var fade := 1.0 - _phase(183, DURATION)
	draw_rect(Rect2(-position - Vector2.ONE * 16, Data.ARENA + Vector2.ONE * 32),
		Color(0.025, 0.005, 0.065, 0.78 * _phase(0, 42) * fade))
	var tear := 0.32 * _phase(76, 90) + 0.28 * _phase(90, 130) + 0.4 * _phase(130, 143)
	var width := (5.0 + 90.0 * tear) * (1.0 - _phase(180, 214))
	var length := _phase(0, 47)
	if length <= 0 or width <= 0:
		return
	var edges: Array[PackedVector2Array] = []
	for side in [-1.0, 1.0]:
		var edge := PackedVector2Array()
		for i in 41:
			var u := i / 40.0
			var y := lerpf(-position.y - 16, 123.0, u * length)
			var spread := maxf(0, 1.0 - absf(y) / 124.0)
			var x := sin(i * 42.6) * 5 + sin(i * 2.4) * 3
			edge.append(Vector2(x + side * width * sqrt(spread), y))
		edges.append(edge)
		for thickness in [50, 24, 10]:
			draw_polyline(edge, Color(0.52, 0.03, 1, 0.19 * fade), thickness)
	# Remplissage par bandes pour garder une fissure irrégulière.
	for i in 40:
		var strip := PackedVector2Array([edges[0][i]])
		if edges[0][i] != edges[1][i]:
			strip.append(edges[1][i])
		strip.append(edges[1][i + 1])
		if edges[0][i + 1] != edges[1][i + 1]:
			strip.append(edges[0][i + 1])
		if strip.size() >= 3:
			draw_colored_polygon(strip, Color("090115"))
	for edge in edges:
		draw_polyline(edge, Color("9122ed"), 6)
		draw_polyline(edge, Color("edbaff"), 2)
	for i in 4:
		var side := -1.0 if i % 2 == 0 else 1.0
		var y := -42.0 if i < 2 else 39.0
		var grip := _phase(38 + i * 6, 74 + i * 4) * (1.0 - _phase(171 + i * 4, 210))
		if grip > 0:
			_arm(side, y, width, grip)

func _arm(side: float, y: float, width: float, grip: float) -> void:
	var start := Vector2(0, y * 0.3)
	var reach := width * 0.84
	var curl := 9 * sin(age * 0.08 + y) * (1.0 - _phase(65, 90))
	var a := Vector2(side * (reach + 20), y * 0.2 + curl)
	var b := Vector2(side * (reach + 47), y * 1.9)
	var tip := Vector2(side * (reach - 3), y)
	for i in 33:
		var t := grip * i / 32.0
		var p := start.bezier_interpolate(a, b, tip, t)
		var r := grip * (13 - 10 * t)
		draw_circle(p, r + 2, Color("210632"))
		draw_circle(p, r, Color("7414b0"))
		draw_circle(p - Vector2(0, r * 0.44), r * 0.36, Color("c465ff"))
