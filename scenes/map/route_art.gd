extends RefCounted
## 以印章中心为原点，图案使用 64 × 64 的局部坐标。
const INK := Color("243e39")
const PAPER := Color("faf3e1")
const GOLD := Color("c28a32")
const RED := Color("953e32")
const FONT := preload("res://assets/fonts/NotoSansSC-Subset.ttf")


static func text(c: Control, value: String, pos: Vector2, px: int, color: Color, centered := true) -> void:
	if centered:
		pos.x -= FONT.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x * 0.5
	c.draw_string(FONT, pos, value, HORIZONTAL_ALIGNMENT_LEFT, -1, px, color)


static func ring(c: Control, pos: Vector2, radius: float, color: Color, width: float) -> void:
	c.draw_arc(pos, radius, 0, TAU, 80, color, width, true)


static func image(c: Control, tex: Texture2D, pos: Vector2, side: float, tint := Color.WHITE) -> void:
	if tex == null:
		return
	var size := tex.get_size() * side / maxf(tex.get_width(), tex.get_height())
	c.draw_texture_rect(tex, Rect2(pos - size / 2, size), false, tint)


static func stroke(c: Control, points: Array, color: Color, width := 3.6) -> void:
	c.draw_polyline(PackedVector2Array(points), color, width, true)


static func symbol(c: Control, node: MapNode, color: Color, boss: StringName, bg: Color) -> void:
	if node.phantom or node.type == MapNode.Type.BOSS:
		image(c, BeastArt.beast_texture(boss), Vector2(0, -6), 89 if node.phantom else 184, Color("ae9a8d") if node.phantom else Color.WHITE)
	elif node.nest:
		for p in [Vector2(-22,-6), Vector2(-9,-20), Vector2(9,-20), Vector2(22,-6)]:
			c.draw_circle(p, 6.8, color)
		c.draw_colored_polygon(PackedVector2Array([Vector2(-19,15),Vector2(-7,-3),Vector2(7,-3),Vector2(19,15),Vector2(15,23),Vector2(0,20),Vector2(-15,23)]), color)
	elif node.type == MapNode.Type.FORGE:
		image(c, BeastArt.prop_texture("ding"), Vector2.ZERO, 62)
	elif node.type == MapNode.Type.EVENT:
		# 阴阳鱼
		ring(c, Vector2.ZERO, 24, color, 3)
		var half := PackedVector2Array()
		for i in 33:
			half.append(Vector2.UP.rotated(PI * i / 32.0) * 24)
		c.draw_colored_polygon(half, color)
		for sign_y in [-1, 1]:
			var p := Vector2(0, 12 * sign_y)
			c.draw_circle(p, 12, color if sign_y < 0 else bg)
			c.draw_circle(p, 4, bg if sign_y < 0 else color)
	elif node.type == MapNode.Type.SHOP:
		stroke(c,[Vector2(-21,0),Vector2(-21,21),Vector2(21,21),Vector2(21,0)],color)
		stroke(c,[Vector2(-27,-5),Vector2(-18,-21),Vector2(18,-21),Vector2(27,-5),Vector2(-27,-5)],color)
		for x in [-18,0,18]:
			c.draw_arc(Vector2(x,-5), 9, 0, PI, 16, color, 3, true)
		c.draw_rect(Rect2(-6,10,12,11),color)
	elif node.type == MapNode.Type.REST:
		for i in [-1,0,1]:
			var p := Vector2(i * 14,0)
			c.draw_line(p, p + Vector2(i*4,-26), color, 4, true)
		stroke(c,[Vector2(-27,0),Vector2(-16,16),Vector2(16,16),Vector2(27,0),Vector2(-27,0)],color)
		c.draw_line(Vector2(-20,24), Vector2(20,24), color, 4, true)
	else:
		# 双剑与精英军徽
		for sign_x in [-1, 1]:
			var d := Vector2(sign_x, -1)
			var n := Vector2(1, sign_x)
			c.draw_colored_polygon(PackedVector2Array([d*25,d*14+n*3,-d*10+n*3,-d*10-n*3,d*14-n*3]),color)
			c.draw_line(-d*12-n*8,-d*12+n*8,color,4,true)
			c.draw_line(-d*12,-d*23,color,5,true)
		if node.type == MapNode.Type.ELITE:
			c.draw_colored_polygon(PackedVector2Array([Vector2(0,-32),Vector2(6,-21),Vector2(0,-11),Vector2(-6,-21)]),color)


static func landscape(c: Control, blue: bool) -> void:
	var noise := FastNoiseLite.new()
	noise.seed = 418 if blue else 128
	noise.frequency = 0.004
	noise.fractal_octaves = 6
	var ink := Color("31596a") if blue else Color("3c574a")
	for band in 5:
		var pts := PackedVector2Array()
		var colors := PackedColorArray()
		for x in range(0, 1801, 3):
			var edge := pow(absf(x - 900.0) / 900.0, 1.8)
			var v := noise.get_noise_2d(x, band * 437)
			var h := 774.0 + band * 41.0 - (edge * 230 + 84) * (0.87 + v)
			pts.append(Vector2(x,h))
			colors.append(Color(ink, (0.052 + band * 0.023) * smoothstep(0,220,minf(x,1800-x))))
		pts.append(Vector2(1800,1000))
		pts.append(Vector2(0,1000))
		colors.append(Color(ink,0))
		colors.append(Color(ink,0))
		c.draw_polygon(pts,colors)
	var fog := Color("efe9dc")
	c.draw_polygon(PackedVector2Array([Vector2(0,615),Vector2(1800,615),Vector2(1800,1000),Vector2(0,1000)]),
		PackedColorArray([Color(fog,0),Color(fog,0),Color(fog,0.94),Color(fog,0.94)]))
	# 远雁
	for p in [Vector2(1340,163), Vector2(1378,150), Vector2(1400,172)]:
		stroke(c,[p+Vector2(-10,-3),p+Vector2(-4,-3),p,p+Vector2(5,-5),p+Vector2(12,-6)],Color(INK,0.5),2)
