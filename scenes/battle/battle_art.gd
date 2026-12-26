extends RefCounted
## 沿用行路图的墨色、朱印、双圈与金线。
const Art := preload("res://scenes/map/route_art.gd")
const INK := Art.INK
const PAPER := Art.PAPER
const GOLD := Art.GOLD
const RED := Art.RED
const JADE := Color("21574b")


static func panel(p: PanelContainer, large := false) -> void:
	var s := StyleBoxFlat.new()
	s.bg_color = Color("f6efde") if large else Color("f8f1e1fa")
	s.border_color = Color("886637")
	s.set_border_width_all(2)
	s.set_corner_radius_all(6)
	s.shadow_color = Color("30241438")
	s.shadow_size = 5
	s.shadow_offset = Vector2(0,3)
	s.content_margin_left = 28 if large else 14
	s.content_margin_right = s.content_margin_left
	s.content_margin_top = 22 if large else 10
	s.content_margin_bottom = s.content_margin_top
	p.add_theme_stylebox_override("panel",s)
	p.draw.connect(_trim.bind(p,large))


static func _trim(p: PanelContainer, large: bool) -> void:
	var pad := 8 if large else 5
	var tint := Color("c3a573")
	p.draw_rect(Rect2(Vector2.ZERO,p.size).grow(-pad),Color(tint,0.66),false,1.2)
	for x in [pad,p.size.x-pad]:
		for y in [pad,p.size.y-pad]:
			var v := Vector2(x,y)
			var d := 5 if large else 3
			p.draw_colored_polygon(PackedVector2Array([v+Vector2.UP*d,v+Vector2.RIGHT*d,v+Vector2.DOWN*d,v+Vector2.LEFT*d]),GOLD)


static func button(b: Button, tint := JADE, light := false) -> void:
	for state in ["normal","pressed","hover","disabled","hover_pressed"]:
		var s := StyleBoxFlat.new()
		var bg := PAPER if light else tint
		var fg := tint if light else PAPER
		if state == "disabled":
			bg = Color("ded7c6")
			fg = Color("655f53")
		elif state == "pressed" or state == "hover_pressed":
			bg = tint.darkened(0.15)
			fg = PAPER
		elif state == "hover":
			bg = Color("fff9e9") if light else tint.lightened(0.12)
		s.bg_color = bg
		s.border_color = GOLD if state == "hover" or not light else Color(tint,0.72)
		s.set_border_width_all(2)
		s.set_corner_radius_all(5)
		s.content_margin_left = 12
		s.content_margin_right = 12
		s.content_margin_top = 5
		s.content_margin_bottom = 5
		b.add_theme_stylebox_override(state,s)
		b.add_theme_color_override("font_color" if state == "normal" else "font_"+state+"_color",fg)
	b.add_theme_color_override("font_focus_color",tint if light else PAPER)
	if b.toggle_mode:
		b.add_theme_color_override("font_pressed_color",PAPER)
	b.add_theme_font_size_override("font_size",23)


static func resources(c: Control, sim: BattleSim, side: bool) -> void:
	var values := ["%d/%d" % [maxi(0,sim.ding_hp),sim.ding_max], str(sim.spirit), str(sim.talismans), str(sim.captured_beasts.size())]
	var labels := ["铜鼎","灵气","镇鼎符","捕获"]
	var colors := [RED if sim.ding_hp <= 4 else INK,JADE,Color("885420"),INK]
	Art.image(c,BeastArt.prop_texture("ding"),Vector2(84,38) if side else Vector2(37,35),67)
	for i in 4:
		var x := 0 if side else 79+i*98
		var y := 82+i*51 if side else 0
		if side:
			c.draw_line(Vector2(4,y-6),Vector2(162,y-6),Color("ccb997"),1)
			Art.text(c,labels[i],Vector2(4,y+23),20,INK,false)
			Art.text(c,values[i],Vector2(122,y+24),24,colors[i])
		else:
			if i > 0:
				c.draw_line(Vector2(x,9),Vector2(x,61),Color("ccb997"),1.5)
			Art.text(c,labels[i],Vector2(x+49,24),20,Color("685735"))
			Art.text(c,values[i],Vector2(x+49,58),29,colors[i])
	var base := Vector2(5,124) if side else Vector2(85,65)
	c.draw_rect(Rect2(base,Vector2(86,4)),Color("d9c9aa"))
	c.draw_rect(Rect2(base,Vector2(86*clampf(float(sim.ding_hp)/maxi(sim.ding_max,1),0,1),4)),colors[0])


static func skill(b: Button, sim: BattleSim, aiming: bool) -> void:
	var skill_def := sim.keeper.skill
	var v := Vector2(42,b.size.y/2)
	var cd := sim.skill_cooldown
	var fg := INK if b.disabled else PAPER
	Art.ring(b,v,28,Color(fg,0.3),4)
	var progress := 1.0 - float(cd)/maxi(skill_def.cooldown_ticks,1)
	b.draw_arc(v,28,-PI/2,TAU*progress-PI/2,54,GOLD,4,true)
	Art.text(b,skill_def.display_name.left(1),v+Vector2(0,10),28,fg)
	v.x = 70+(b.size.x-70)*0.5
	Art.text(b,skill_def.display_name,v-Vector2(0,2),24,fg)
	var detail := "灵气 %d" % skill_def.spirit_cost
	if aiming:
		detail = "点战场释放"
	elif cd > 0:
		detail = "%.1f 秒" % (cd/BattleSim.TICKS_PER_SECOND)
	Art.text(b,detail,v+Vector2(0,24),20,fg)


static func wave_marks(c: Control, sim: BattleSim) -> void:
	var gap := minf(40,c.size.x/sim.wave_count())
	for i in sim.wave_count():
		var pos := Vector2(c.size.x*0.5+(i-(sim.wave_count()-1)*0.5)*gap,c.size.y-10)
		var color := GOLD if i+1 == sim.current_wave_number() else (JADE if i+1 < sim.current_wave_number() else Color("d8c8a9"))
		c.draw_rect(Rect2(pos-Vector2(gap*0.41,2),Vector2(gap*0.82,4)),color)


static func badge(c: Control, glyph: String, tint: Color) -> void:
	var p := c.size*0.5
	c.draw_circle(p,38,tint)
	Art.ring(c,p,34,PAPER,1.5)
	Art.ring(c,p,41,GOLD,2)
	Art.text(c,glyph,p+Vector2(0,13),38,PAPER)


static func element_ink(element: StringName) -> Color:
	if element == Elements.JIN:
		return Color("535360")
	return Color(Elements.COLORS[element]).darkened(0.26)
