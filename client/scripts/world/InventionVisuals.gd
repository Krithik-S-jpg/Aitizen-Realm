extends RefCounted

static func draw(canvas: Node2D, base: Vector2, installed: Dictionary, seconds: float, flowing: bool, river: bool) -> void:
	if installed.has("drying"):
		var at := base+Vector2(-38,12)
		for x: int in [0,27]:
			canvas.draw_line(at+Vector2(x,0),at+Vector2(x,-26),Color("6d5134"),3)
		canvas.draw_line(at+Vector2(0,-25),at+Vector2(27,-25),Color("b19467"),3)
		for i: int in range(4):
			var fish := at+Vector2(4+i*6,-16+sin(seconds+i)*.5)
			canvas.draw_line(fish-Vector2(0,8),fish,Color("c5b990"),1)
			canvas.draw_colored_polygon(PackedVector2Array([fish+Vector2(0,-4),fish+Vector2(3,0),fish+Vector2(0,7),fish+Vector2(-2,0)]),Color("a18c68"))
	if installed.has("pottery"):
		for i: int in range(3):
			var at := base+Vector2(24+i*8,7+i%2*3)
			canvas.draw_circle(at,5,Color("a16c4d"))
			canvas.draw_line(at+Vector2(-3,-4),at+Vector2(3,-4),Color("d4a17a"),2)
	if installed.has("nets"):
		var at := base+Vector2(-30,8)
		for i: int in range(6):
			canvas.draw_line(at+Vector2(i*4,-21),at+Vector2(i*4+5,0),Color("c1b493"),1)
			canvas.draw_line(at+Vector2(0,-i*4),at+Vector2(25,-i*4+3),Color("c1b493"),1)
	if installed.has("irrigation"):
		var points := PackedVector2Array([base+Vector2(-34,0),base+Vector2(0,17),base+Vector2(35,0)])
		canvas.draw_polyline(points,Color("625947"),5)
		canvas.draw_polyline(points,Color("70a8ae") if flowing else Color("8c7960"),2)
	if installed.has("mill"):
		var at := base+Vector2(34,-9)
		canvas.draw_line(at+Vector2(0,20),at+Vector2(0,-4),Color("685339"),4)
		canvas.draw_arc(at,16,0,TAU,24,Color("b39160"),3)
		for i: int in range(8):
			var angle := i*TAU/8+seconds*.6 if river else i*TAU/8
			var edge := at+Vector2(cos(angle),sin(angle))*16
			canvas.draw_line(at,edge,Color("947449"),2)
			canvas.draw_line(edge-Vector2(3,2),edge+Vector2(3,2),Color("d3b17d"),3)
		canvas.draw_circle(at,3,Color("4a4840"))

static func site(canvas: Node2D, kind: String) -> void:
	if kind == "unusual_plants":
		for i: int in range(7):
			var at := Vector2(i*4-12,0)
			canvas.draw_line(at,at+Vector2(i%3-1,-16-i%3*4),Color("688257"),2)
			canvas.draw_circle(at+Vector2(i%3-1,-16-i%3*4),3,Color("b8bf82"))
	elif kind == "mineral_formation":
		for i: int in range(4):
			var at := Vector2(i*9-16,0)
			canvas.draw_colored_polygon(PackedVector2Array([at,at+Vector2(-4,-10),at+Vector2(3,-18),at+Vector2(11,-4)]),Color("ad8d71").darkened(i*.05))
	else:
		canvas.draw_line(Vector2(-20,0),Vector2(20,0),Color("6f604c"),6)
		canvas.draw_line(Vector2(-16,0),Vector2(-16,-16),Color("8e7755"),4)
		canvas.draw_line(Vector2(15,0),Vector2(15,-13),Color("8e7755"),4)
		canvas.draw_line(Vector2(-19,-16),Vector2(20,-12),Color("ad9269"),5)
		canvas.draw_arc(Vector2(10,-6),9,0,PI*1.6,12,Color("7f846f"),2)
