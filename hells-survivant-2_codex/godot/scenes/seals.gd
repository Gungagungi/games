extends Node2D
## Incrustations décoratives sous les personnages et les zones d'attaque.
var element := ""

func _process(_delta: float) -> void:
	if element != Game.element:
		element = Game.element
		queue_redraw()

func _draw() -> void:
	var center := Data.ARENA * 0.5
	var glow: Color = Game.elem()["glow"]
	var edge := Color(glow.lerp(UiTheme.GOLD, 0.48), 0.52)
	var brass := Color(UiTheme.GOLD, 0.27)
	for i in 24:
		draw_rect(Rect2(Vector2.ONE*i*3, Data.ARENA-Vector2.ONE*i*6), Color(0.03,0.02,0.12,0.038),false,3)
	for inset in [5,10]:
		draw_rect(Rect2(Vector2.ONE*inset,Data.ARENA-Vector2.ONE*inset*2),edge,false,2)
	for r in [100, 105, 132, 135]:
		draw_arc(center,r,0,TAU,128,brass,1.5)
	for i in 64:
		var d := Vector2.from_angle(i*TAU/64)
		if i%8 == 0:
			var p := center+d*118
			var h := d.orthogonal()*7
			draw_polyline(PackedVector2Array([p-d*13,p+h,p+d*13,p-h,p-d*13]),edge,2)
			draw_circle(p,3,brass)
			draw_line(center+d*99,center+d.rotated(PI/2)*99,brass,1)
		else:
			draw_line(center+d*110,center+d*(127 if i%2==0 else 116),brass,2)
