extends RefCounted
const ATLAS = preload("res://assets/world/cohesive/domestic-animals-v1.png")
const ROWS = {"dog":0,"sheep":1,"donkey":2,"chicken":3}
static func animal(canvas: Node2D, at: Vector2, metadata: Dictionary, seconds: float, moving: bool, facing: float) -> bool:
	var species := str(metadata.get("species",""))
	if not ROWS.has(species):
		return false
	var cell := Vector2(ATLAS.get_size())/4
	var frame := int(seconds*7)%4 if moving else 0
	var size := float({"dog":45,"sheep":48,"donkey":62,"chicken":24}[species])
	if metadata.get("age_stage", "adult") in ["young","juvenile"]:
		size *= .65
	canvas.draw_set_transform(at,0,Vector2(facing,1))
	canvas.draw_texture_rect_region(ATLAS,Rect2(Vector2(-size*.5,-size*.9),Vector2(size,size)),Rect2(Vector2(frame,ROWS[species])*cell,cell))
	if metadata.get("owner_id", "") != "":
		canvas.draw_circle(Vector2(0,3),2,Color("79c4ad"))
	if float(metadata.get("pack_load",0))>0:
		canvas.draw_rect(Rect2(Vector2(-10,-size*.53),Vector2(11,12)),Color("785c3d"))
		canvas.draw_line(Vector2(-10,-size*.53+4),Vector2(1,-size*.53+4),Color("c4ac7c"),2)
	if not str(metadata.get("warning", "")).is_empty():
		canvas.draw_arc(Vector2(size*.3,-size*.55),6+sin(seconds*8)*1.5,-.8,.8,8,Color("e3c980"),1.5)
	canvas.draw_set_transform(Vector2.ZERO)
	return true

static func habitat(canvas: Node2D, at: Vector2, habitat: Dictionary) -> void:
	if habitat.is_empty():
		return
	var a := at+Vector2(-44,17)
	var b := at+Vector2(-14,32)
	var c := at+Vector2(14,18)
	for edge: Array in [[a,b],[b,c]]:
		for i: int in range(4):
			var foot: Vector2 = edge[0].lerp(edge[1],float(i)/3)
			canvas.draw_line(foot,foot-Vector2(0,14),Color("96764f"),2)
		canvas.draw_line(edge[0]-Vector2(0,11),edge[1]-Vector2(0,11),Color("b19568"),2)
	var trough := at+Vector2(-17,11)
	canvas.draw_rect(Rect2(trough,Vector2(22,7)),Color("705943"))
	canvas.draw_line(trough+Vector2(2,1),trough+Vector2(20,1),Color("b7a06b") if habitat.get("feed",0)>0 else Color("403a32"),2)
