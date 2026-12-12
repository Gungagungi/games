extends RefCounted

static func switch_at(size: Vector2) -> Vector2:
	return Vector2(size.x*0.5+143,size.y-44)

static func draw(h: Control, size: Vector2) -> void:
	var steel := Color("36546d")
	var dark := Color("081426")
	var cyan := Color("49dfff")
	for side in [-1,1]:
		var edge := size.x if side==1 else 0.0
		var p := Vector2(edge,size.y*0.65)
		h.draw_polyline(PackedVector2Array([Vector2(edge-side*200,0),Vector2(edge-side*28,0),p]),steel,18,true)
		h.draw_line(Vector2(edge-side*28,0),p,dark,11,true)
		h.draw_line(Vector2(edge-side*34,0),p-Vector2(side*6,0),cyan,2,true)
		for k in 6:
			var a := Vector2(edge-side*24,size.y*0.36+k*16)
			h.draw_line(a,a-Vector2(side*(22 if k%3==0 else 9),0),cyan,2)
	var c := Vector2(size.x*0.5,size.y)
	var rim := PackedVector2Array([c+Vector2(-267,0),c+Vector2(-186,-86),
		c+Vector2(186,-86),c+Vector2(267,0)])
	h.draw_colored_polygon(rim,dark)
	h.draw_polyline(rim,steel,10,true)
	h.draw_line(c+Vector2(-182,-78),c+Vector2(182,-78),cyan,2)
	for i in 8:
		var b := c+Vector2(-171+i*34,-43)
		var col: Color = [Color("259fff"),Color("ffcc29"),Color("ff3936")][i%3]
		h.draw_rect(Rect2(b-Vector2(15,18),Vector2(30,36)),steel)
		h.draw_rect(Rect2(b-Vector2(12,14),Vector2(24,28)),col.darkened(.4))
		h.draw_rect(Rect2(b-Vector2(11,13),Vector2(22,20)),col)
	var black := switch_at(size)
	h.draw_circle(black,31,steel)
	h.draw_circle(black,27,Color("ff5336"))
	h.draw_circle(black,24,Color.BLACK)
	h.draw_arc(black,19,3.8,5.55,24,Color("577084"),2,true)
