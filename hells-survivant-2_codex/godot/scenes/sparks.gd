extends Node2D
## Pas de tirage dans le générateur du jeu.
var bounds := Data.VIEW
var time := 0.0

func _process(delta: float) -> void:
	time += delta
	queue_redraw()

func _draw() -> void:
	for i in 48:
		var t := fmod(time*(0.07+0.02*(i%5))+i*0.618,1.0)
		var p := Vector2((i*347)%int(bounds.x)+sin(time+i)*13, bounds.y+10-t*(bounds.y+30)).round()
		var a := sin(t*PI)*0.76
		draw_circle(p,5, Color(1,0.24,0.04,a*0.15))
		draw_rect(Rect2(p-Vector2.ONE,Vector2(2,3)),Color(1,0.67,0.22,a))
