extends RefCounted

# Lightweight cutaway furniture; shares the world's isometric ground plane.
static func point(base: Vector2, x: float, y: float, z := 0.0) -> Vector2:
	return base + Vector2(x-y, (x+y)*.5-z)

static func box(canvas: Node2D, base: Vector2, x: float, y: float, w: float, d: float, h: float, color: Color) -> void:
	var a := point(base,x,y,h)
	var b := point(base,x+w,y,h)
	var c := point(base,x+w,y+d,h)
	var e := point(base,x,y+d,h)
	canvas.draw_colored_polygon(PackedVector2Array([e,c,c+Vector2(0,h),e+Vector2(0,h)]),color.darkened(.3))
	canvas.draw_colored_polygon(PackedVector2Array([b,c,c+Vector2(0,h),b+Vector2(0,h)]),color.darkened(.45))
	canvas.draw_colored_polygon(PackedVector2Array([a,b,c,e]),color)

static func door(canvas: Node2D, at: Vector2, opening: float) -> void:
	canvas.draw_rect(Rect2(at-Vector2(7,24),Vector2(14,24)),Color("282b26"))
	var width := lerpf(13,2,opening)
	canvas.draw_rect(Rect2(at-Vector2(7,24),Vector2(width,24)),Color("806347"))
	canvas.draw_line(at+Vector2(-7,-19),at+Vector2(width-7,-19),Color("463d30"),2)
	canvas.draw_line(at+Vector2(-7,-5),at+Vector2(width-7,-5),Color("463d30"),2)
	canvas.draw_circle(at+Vector2(width-9,-12),1,Color("d4b87a"))

static func draw(canvas: Node2D, base: Vector2, site: Dictionary) -> void:
	var origin := base-Vector2(0,35)
	box(canvas,origin,0,0,62,62,4,Color("92795b"))
	for i: int in range(1,9):
		canvas.draw_line(point(origin,i*7,0,4),point(origin,i*7,62,4),Color("78634c"),1)
	box(canvas,origin,0,0,62,3,25,Color("8d8977"))
	box(canvas,origin,0,0,3,62,25,Color("a49c83"))
	var kind := str(site.get("structure_type", "shelter")).to_lower()
	if kind in ["shelter","tent"]:
		for i: int in range(2 if kind == "shelter" else 1):
			var y := 8.0+i*24
			box(canvas,origin,7,y,25,17,7,Color("775438"))
			box(canvas,origin,8,y+1,23,15,9,Color("768b76"))
			box(canvas,origin,9,y+2,6,13,11,Color("d7ceb3"))
	# Table/workbench legs, top and practical objects, leaving the entrance clear.
	for x: float in [39.0,54.0]:
		for y: float in [10.0,24.0]:
			box(canvas,origin,x,y,2,2,12,Color("624931"))
	box(canvas,origin,37,8,22,21,14,Color("b28d5e"))
	if kind == "workbench":
		canvas.draw_line(point(origin,42,12,15),point(origin,51,21,15),Color("594735"),3)
		canvas.draw_line(point(origin,48,12,16),point(origin,54,17,16),Color("a6acaa"),4)
	else:
		canvas.draw_circle(point(origin,47,17,15),4,Color("dfd4b9"))
		canvas.draw_circle(point(origin,47,17,15),2,Color("b58b50"))
	box(canvas,origin,39,40,18,14,11,Color("96734e"))
	canvas.draw_line(point(origin,43,40,12),point(origin,43,54,12),Color("514e43"),2)
	canvas.draw_line(point(origin,53,40,12),point(origin,53,54,12),Color("514e43"),2)
