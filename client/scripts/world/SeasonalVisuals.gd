extends RefCounted

# Small bounded geometry, drawn only through the renderer's visible-object pass.
static func polygon(c: Node2D, points: Array, color: Color) -> void:
	c.draw_colored_polygon(PackedVector2Array(points), color)

static func stall(c: Node2D, base: Vector2, site: Dictionary, seconds: float, detail: int, snow: float, night: bool) -> void:
	c.draw_set_transform(base)
	polygon(c,[Vector2(-39,0),Vector2(12,-18),Vector2(49,3),Vector2(-5,25)],Color(0.07,0.09,0.07,.23))
	# A covered counter follows the same isometric axes as the occupied storage tile.
	for x: int in [-30,30]:
		c.draw_line(Vector2(x,6),Vector2(x,-49),Color("493b2d"),5)
		c.draw_line(Vector2(x-1,5),Vector2(x-1,-49),Color("9d7950"),2)
	polygon(c,[Vector2(-32,-9),Vector2(10,-21),Vector2(36,-8),Vector2(-6,6)],Color("b18b58"))
	polygon(c,[Vector2(-32,-9),Vector2(-6,6),Vector2(-6,22),Vector2(-32,7)],Color("725136"))
	polygon(c,[Vector2(-6,6),Vector2(36,-8),Vector2(36,9),Vector2(-6,22)],Color("88633f"))
	for i: int in range(6):
		var x := -5+i*7
		c.draw_line(Vector2(x,6-i*2.25),Vector2(x,21-i*2.25),Color("59452f"),1)
		if detail > 0:
			c.draw_line(Vector2(x+2,10-i*2.25),Vector2(x+3,17-i*2.25),Color("a28252"),1)
	c.draw_line(Vector2(-5,19),Vector2(36,6),Color("bd9867"),2)
	var stock: Dictionary = site.get("stockpile",{}).get("items",{})
	var colors := [Color("c49c55"),Color("a9ac62"),Color("a66042")]
	var types := ["grain","food","fruit"]
	for i: int in range(3):
		var at := Vector2(-22+i*17,-10-i*2)
		polygon(c,[at+Vector2(-6,0),at+Vector2(3,-3),at+Vector2(9,1),at+Vector2(0,5)],Color("4f4230"))
		c.draw_line(at+Vector2(-6,0),at+Vector2(0,5),Color("ccaa70"),2)
		var quantity := mini(5,int(ceil(float(stock.get(types[i],0)))))
		for n: int in range(quantity):
			c.draw_circle(at+Vector2((n%3)*3-2,-float(n/3)*2),2,colors[i])
	# Empty shelves stay empty; packed food gets a tied sack rather than fake fruit.
	if float(stock.get("dried_fish",0))+float(stock.get("bread",0)) > 0:
		c.draw_circle(Vector2(21,-3),5,Color("bdab7b"))
		c.draw_line(Vector2(18,-7),Vector2(23,-7),Color("60513b"),2)
	for i: int in range(8):
		var x := -37+i*9
		var a := Vector2(x,-46-float(i)*.9)
		var b := a+Vector2(9,-.9)
		var front := Vector2(8,19)
		var fabric := Color("ba7950") if i%2==0 else Color("d1c5a0")
		polygon(c,[a,b,b+front,a+front],fabric)
		c.draw_line(a,b,Color("e0d2aa"),1)
		var sway := sin(seconds*1.8+i*.5)*.8 if detail>0 else 0.0
		polygon(c,[a+front,b+front,b+front+Vector2(0,5+sway),a+front+Vector2(0,5+sway)],fabric.darkened(.17))
		if snow > .15:
			c.draw_line(a+Vector2(1,1),b,Color("dce5e1"),2+snow*3)
	c.draw_line(Vector2(-38,-46),Vector2(35,-53),Color("674c33"),2)
	# Hanging price board and a restrained dusk lantern.
	c.draw_line(Vector2(30,-35),Vector2(37,-29),Color("604b31"),1)
	c.draw_rect(Rect2(32,-29,11,8),Color("514335"))
	c.draw_line(Vector2(34,-26),Vector2(40,-26),Color("d4c99b"),1)
	if night:
		c.draw_circle(Vector2(-29,-27),9,Color(1,.72,.32,.10))
		c.draw_rect(Rect2(-31,-30,4,6),Color("e8bd70"))
	c.draw_set_transform(Vector2.ZERO)

static func work(c: Node2D, kind: String, seconds: float, detail: int) -> void:
	var cycle := fposmod(seconds*1.5,1.0)
	var hand := Vector2(9,-23)+Vector2(sin(cycle*TAU)*3,cos(cycle*TAU)*2)
	if kind in ["tend","harvest"]:
		var tip := Vector2(23,0)+Vector2(sin(cycle*TAU)*5,-absf(sin(cycle*PI))*5)
		c.draw_line(hand,tip,Color("99764b"),2)
		c.draw_line(tip-Vector2(4,0),tip+Vector2(4,0),Color("878d81"),2)
		if detail>0:
			for i: int in range(3):
				var age := fposmod(cycle+i*.22,1.0)
				c.draw_circle(Vector2(17+age*12+i*2,-sin(age*PI)*7),1,Color(.65,.54,.32,1-age))
	elif kind in ["repair","build_market"]:
		var head := hand+Vector2(9,-8+sin(cycle*TAU)*8)
		c.draw_line(hand,head,Color("88633e"),2)
		c.draw_line(head-Vector2(4,1),head+Vector2(4,-1),Color("a7ada4"),4)
	elif kind in ["market","stockpile","fuel","preserve","browse","serve"]:
		var item := hand.lerp(Vector2(23,-13),sin(cycle*PI))
		if kind=="fuel":
			c.draw_line(item-Vector2(5,2),item+Vector2(5,-2),Color("9c784b"),4)
		elif kind=="preserve":
			polygon(c,[item-Vector2(5,0),item+Vector2(0,-2),item+Vector2(6,0),item+Vector2(0,3)],Color("b9b5a0"))
		else:
			c.draw_rect(Rect2(item-Vector2(5,4),Vector2(10,8)),Color("b89c68"))
			c.draw_line(item-Vector2(4,0),item+Vector2(4,0),Color("796344"),1)
