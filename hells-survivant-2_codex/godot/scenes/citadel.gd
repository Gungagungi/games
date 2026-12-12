extends Node2D
## Panorama en pixels, dessiné une fois à chaque changement d'élément.
var element := ""

func _process(_delta: float) -> void:
	if element != Game.element:
		element = Game.element
		queue_redraw()

func _draw() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 131
	var glow: Color = Game.elem()["glow"]
	var sunset := glow.lerp(Color("#ff773c"), 0.53)
	var ink := Color("#0c091b")
	draw_set_transform(Vector2.ZERO, 0, Vector2(2, 2))
	for y in 150:
		var t := float(y) / 149
		var sky := Color("#120f32").lerp(sunset, t * t)
		draw_rect(Rect2(0, y, 450, 1), sky)
		draw_rect(Rect2(0, 299-y, 450, 1), sky)
	for i in 200:
		draw_rect(Rect2(rng.randi_range(0,449), rng.randi_range(0,110),1,1), Color(UiTheme.GOLD, rng.randf()))
	for side in 2:
		var x := 22 + side * 405
		if side == 0:
			for r in range(38, 15, -3):
				draw_circle(Vector2(x,45), r, Color(sunset, 0.09))
			for y in range(-16,17):
				var w := roundi(sqrt(272-y*y))
				draw_rect(Rect2(x-w,45+y,w*2,1), UiTheme.GOLD.lerp(sunset, (y+16)/34.0))
		for i in 38:
			draw_rect(Rect2(x+rng.randi_range(-40,25),rng.randi_range(46,145),rng.randi_range(6,42),rng.randi_range(1,3)),Color(ink,0.19))
		for layer in 3:
			for i in 6:
				var tx := x-30+i*12+layer*4
				var top := rng.randi_range(65,118)+layer*30
				var stone := ink.lerp(sunset, 0.22-layer*0.1)
				draw_rect(Rect2(tx-6,top,12,240-top),stone)
				for k in 9:
					draw_rect(Rect2(tx-k,top-25+k*3,k*2+1,3),stone)
				draw_rect(Rect2(tx,top-33,1,16),stone)
				draw_rect(Rect2(tx-8,top+3,16,2),stone)
				for j in 8:
					draw_rect(Rect2(tx-3+j%2*5,top+8+floori(j/2.0)*9,1,4),Color(UiTheme.GOLD,rng.randf()))
		for y in range(211,300):
			var water := sunset.lerp(ink, (y-211)/77.0)
			draw_rect(Rect2(x-30,y,60,1),water)
			draw_rect(Rect2(x+rng.randi_range(-36,13),y,rng.randi_range(4,26),1),Color(UiTheme.GOLD, rng.randf()*0.8))
			var cliff := (y-211)*0.46+rng.randi_range(0,4)
			draw_rect(Rect2(0 if side==0 else 450-cliff,y,cliff,1),ink)
