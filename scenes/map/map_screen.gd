extends Control
## 舆图在统一的设计坐标中绘制，点击区域与印章同步缩放。
const Art := preload("res://scenes/map/route_art.gd")
const SIZE := Vector2(1800, 1000)
const INK := Art.INK
const GOLD := Art.GOLD
const RED := Art.RED
const PAPER := Art.PAPER
const TEAL := Color("246350")
const NOTES := ["迎战兽群，战后可选异兽", "战胜精英可选法宝", "探索山海奇遇，选择事件结果", "购买法宝、异兽和补给", "同种升阶或五行融合", "修复铜鼎或增加耐久上限", "守住最后一波，首领漏过即败"]

var _board := Control.new()
var _lines := Control.new()
var _buttons := {}
var _points := {}
var _report := Label.new()
var _legend := Label.new()
var _run: RunState
var _boss: StringName
var _hover := -1


func _ready() -> void:
	if Game.has_pending_choice():
		Game.after_battle.call_deferred()
		return
	_run = Game.run
	_boss = &"xiangliu" if _run.act == 0 else &"fei"
	add_child(PaperBg.make())
	var frame := Control.new()
	UiFrame.center(frame, 22, 14)
	add_child(frame)
	frame.add_child(_board)
	_board.size = SIZE
	var fit := func() -> void:
		var ratio := minf(frame.size.x / SIZE.x, frame.size.y / SIZE.y)
		_board.scale = Vector2.ONE * ratio
		_board.position = (frame.size - SIZE * ratio) * 0.5
	frame.resized.connect(fit)
	fit.call()
	_board.draw.connect(_draw_page)
	_board.add_child(_lines)
	_lines.size = SIZE
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.draw.connect(_draw_lines)
	_build_map()
	_build_footer()
	_describe(-1)


func _draw_page() -> void:
	var c := _board
	Art.landscape(c, _run.act == 1)
	for y in [120, 815]:
		c.draw_line(Vector2(24,y),Vector2(1776,y),Color("907951",0.6),2)
		for x in [20,1780]:
			c.draw_colored_polygon(PackedVector2Array([Vector2(x-7,y),Vector2(x,y-7),Vector2(x+7,y),Vector2(x,y+7)]),GOLD)
	var seal := Rect2(25,26,54,70)
	c.draw_rect(seal,RED)
	c.draw_rect(seal.grow(-4),PAPER,false,1.5)
	Art.text(c,"山",Vector2(52,56),23,PAPER)
	Art.text(c,"海",Vector2(52,84),23,PAPER)
	Art.text(c,Regions.display(_run.region())+"行路图",Vector2(100,83),53,INK,false)
	var keeper: KeeperDef = Content.lib.keepers.get(_run.keeper_id)
	var who := keeper.display_name if keeper else "守鼎人"
	Art.text(c,who+"  ·  鼎劫 %d" % _run.ascension,Vector2(403,60),26,INK,false)
	var context := "每日挑战 " + _run.daily if _run.daily != "" else "第 %d / %d 州" % [_run.act+1,Regions.ORDER.size()]
	Art.text(c,context,Vector2(403,92),21,Color("756446"),false)
	var resources := [["铜鼎","%d / %d" % [_run.ding_hp,_run.ding_max]],["贝币",str(_run.shells)],["镇鼎符",str(_run.talismans)],["法宝",str(_run.relic_ids.size())]]
	Art.image(c,BeastArt.prop_texture("ding"),Vector2(874,64),81)
	for i in resources.size():
		var x := 995 + i * 212
		if i > 0:
			c.draw_line(Vector2(x-106,37),Vector2(x-106,89),Color("ac9771"),1.5)
		Art.text(c,resources[i][0],Vector2(x,47),21,Color("79623c"))
		Art.text(c,resources[i][1],Vector2(x,90),34,RED if i == 0 and _run.ding_hp <= 4 else INK)
	if _run.use_routes:
		for i in range(1,4):
			var pos: Vector2 = _points[_run.map.layers[0][i-1]]
			var col := Color(MapNode.COLORS[i])
			var y := pos.y
			c.draw_rect(Rect2(25,y-35,5,76),col)
			Art.text(c,MapNode.TITLES[i],Vector2(49,y-1),33,col,false)
			Art.text(c,MapNode.NOTES[i],Vector2(49,y+37),21,INK,false)
	Art.text(c,"阵容 %d / %d" % [_run.roster.size(),_run.roster_cap],Vector2(24,901),24,INK,false)
	for i in _run.roster.size():
		var inst := _run.roster[i]
		var def: BeastDef = Content.lib.beasts[inst.beast_id]
		var p := Vector2(222+i*132,875)
		c.draw_circle(p,42,Color(PAPER,0.85))
		Art.ring(c,p,42,Elements.COLORS[def.element],2.5)
		Art.image(c,BeastArt.beast_texture(inst.beast_id),p,75)
		var tag := def.display_name + ("★%d" % inst.tier if inst.tier > 1 else "")
		Art.text(c,tag,p+Vector2(0,72),22,INK)
		if inst.learned != &"":
			Art.text(c,Learning.short_tag(Content.lib,inst),p+Vector2(0,99),18,RED)


func _build_map() -> void:
	for layer in _run.map.layers:
		for id in layer:
			var n := _run.map.nodes[id]
			var x := (351.0 + n.layer * 177 if _run.use_routes else 115.0 + n.layer * 213)
			if n.type == MapNode.Type.BOSS:
				x = 1655
			var y := 455.0 + (n.column - (layer.size()-1)*0.5) * (155 if layer.size() > 3 else 200)
			_points[id] = Vector2(x,y)
			var b := Button.new()
			b.flat = true
			b.size = Vector2(218,248) if n.type == MapNode.Type.BOSS else Vector2(154,184)
			if layer.size() > 3:
				b.size.y = 154
			b.position = _points[id] - b.size/2 + Vector2(0, 15)
			b.accessibility_name = MapNode.TITLES[n.route] + n.caption()
			b.disabled = id not in _run.available_nodes()
			b.mouse_default_cursor_shape = Control.CURSOR_ARROW if b.disabled else Control.CURSOR_POINTING_HAND
			for state in ["normal","hover","pressed","focus","disabled"]:
				b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
			b.draw.connect(_draw_node.bind(b,n))
			b.pressed.connect(_on_node.bind(id))
			b.mouse_entered.connect(_describe.bind(id))
			b.mouse_exited.connect(_describe.bind(-1))
			b.focus_entered.connect(_describe.bind(id))
			_board.add_child(b)
			_buttons[id] = b


func _draw_node(b: Button, n: MapNode) -> void:
	var boss := n.type == MapNode.Type.BOSS
	var visited := n.id in _run.visited
	var current := n.id == _run.current_node
	var active := not b.disabled
	var hover := (_hover == n.id or b.has_focus()) and active
	var tint := Color(MapNode.COLORS[n.route]) if n.route else INK
	if boss or n.phantom or n.type == MapNode.Type.ELITE:
		tint = RED
	var radius := 84.0 if boss else (50.0 if active or current else 43.0)
	var center := b.size / 2 - Vector2(0,15)
	b.draw_set_transform(center, 0, Vector2.ONE * (1.045 if hover else 1.0))
	var color := tint if active or boss else (TEAL if visited else PAPER)
	b.draw_circle(Vector2(0,4),radius+4,Color("473320",0.14))
	b.draw_circle(Vector2.ZERO,radius+3,PAPER)
	b.draw_circle(Vector2.ZERO,radius,color)
	Art.ring(b,Vector2.ZERO,radius,tint if not active else GOLD,3.0)
	Art.ring(b,Vector2.ZERO,radius-6,Color(PAPER if active or visited or boss else tint,0.55),1.6)
	if active or current:
		Art.ring(b,Vector2.ZERO,radius+7,GOLD if active else TEAL,3.5)
		if active:
			b.draw_colored_polygon(PackedVector2Array([Vector2(-10,-radius-25),Vector2(10,-radius-25),Vector2(0,-radius-13)]),GOLD)
	if visited and not current:
		Art.stroke(b,[Vector2(-20,0),Vector2(-6,15),Vector2(22,-15)],PAPER,6)
	else:
		Art.symbol(b,n,PAPER if active or visited else tint,_boss,color)
	var label := n.caption()
	if n.layout() != MapNode.Layout.SINGLE and not n.nest:
		label = n.layout_name()
	if boss:
		label = "首领 · " + RunRules.beast_name(Content.lib,_boss)
	elif current:
		label = "当前 · " + label if label.length() <= 2 else label
	if active or current or boss:
		var w := 174 if boss else (144 if current else 132)
		b.draw_rect(Rect2(-w/2,radius+11,w,39),TEAL if current else tint)
		Art.text(b,label,Vector2(0,radius+39),24,PAPER)
	else:
		Art.text(b,label,Vector2(0,radius+34),24,tint)
	b.draw_set_transform(Vector2.ZERO)


func _build_footer() -> void:
	for label in [_legend, _report]:
		_board.add_child(label)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.size = Vector2(1760,45)
		label.add_theme_font_size_override("font_size",24)
		label.add_theme_color_override("font_color",INK)
	_legend.position = Vector2(20,137)
	_report.position = Vector2(20,760)
	_report.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_report.text = Game.last_report.replace("\n","　")
	_report.tooltip_text = Game.last_report
	_report.mouse_filter = Control.MOUSE_FILTER_PASS
	_report.gui_input.connect(_toggle_report)
	var progress := Bestiary.progress(Content.lib,Game.profile)
	var x := 1030
	for item in [["山海经图鉴 %d/%d" % [progress.x,progress.y],270,Game.goto_bestiary],["战绩",160,Game.goto_history],["守鼎人与新的一局",286,Game.goto_start]]:
		var b := Button.new()
		b.text = item[0]
		b.size = Vector2(item[1],66)
		b.position = Vector2(x,868)
		b.add_theme_font_size_override("font_size",24)
		b.pressed.connect(item[2])
		_board.add_child(b)
		x += item[1]+15


func _toggle_report(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if Game.last_report.is_empty():
		return
	var report := AcceptDialog.new()
	report.title = "行程记录"
	report.dialog_text = Game.last_report
	report.dialog_autowrap = true
	report.ok_button_text = "返回路线图"
	report.close_requested.connect(report.queue_free)
	report.confirmed.connect(report.queue_free)
	report.canceled.connect(report.queue_free)
	add_child(report)
	report.popup_centered_ratio(0.55)


func _describe(id: int) -> void:
	_hover = id
	if _legend == null:
		return
	if _run.finished:
		_legend.text = "本局胜利！" if _run.won else "本局失败。"
	elif id < 0:
		_legend.text = "选择一路出发　·　途中可沿金线换道" if _run.current_node < 0 else "第 %d / 8 站　·　沿金线选择下一站" % (_run.visited.size()+1)
		for next_id in _run.available_nodes():
			if _run.map.nodes[next_id].phantom:
				_legend.text = "首领幻影　·　漏过即败，胜利可选专属法宝，也可换道绕行"
				break
			if _run.map.nodes[next_id].nest:
				_legend.text = "兽巢　·　捕获线提高 15 个百分点，优先奖励同种异兽"

	else:
		var n := _run.map.nodes[id]
		var info: String = n.route_detail() if n.nest or n.phantom else NOTES[n.type]
		if n.layout() == MapNode.Layout.SIEGE:
			info = "四方围鼎 · 先守东西，再守南北，末波四路齐攻，开局额外 10 灵气"
		elif n.layout() == MapNode.Layout.MERGE:
			info = "双路合流 · " + info
		_legend.text = "%s　·　%s" % [n.caption(),info]
		if n.route and n.type == MapNode.Type.BATTLE and not n.nest:
			_legend.text += "　·　" + MapNode.NOTES[n.route]
	for b: Button in _buttons.values():
		b.queue_redraw()
	_lines.queue_redraw()


func _draw_lines() -> void:
	for top in [false,true]:
		for n in _run.map.nodes:
			for dest in n.next:
				var taken := n.id in _run.visited and dest in _run.visited
				var open := n.id == _run.current_node and not _run.finished
				if (taken or open) != top:
					continue
				var col := Color(INK,0.24)
				if n.route and n.route == _run.map.nodes[dest].route:
					col = Color(Color(MapNode.COLORS[n.route]),0.56)
				if taken:
					col = TEAL
				elif open:
					col = GOLD
				_draw_scroll_curve(_points[n.id],_points[dest],col,7.0 if open and dest == _hover else (5.0 if top else 2.8))


func _on_node(id: int) -> void:
	var message := Game.enter_node(id)
	if message != "":
		_report.text = message


func _draw_scroll_curve(p0: Vector2, p1: Vector2, col: Color, width: float) -> void:
	var dx := (p1.x - p0.x) * 0.48
	var c0 := p0 + Vector2(dx, 0)
	var c1 := p1 - Vector2(dx, 0)
	var pts := PackedVector2Array()
	const STEPS := 14
	for i in STEPS + 1:
		var t := float(i) / float(STEPS)
		var u := 1.0 - t
		var pt := p0 * (u * u * u) + c0 * (3.0 * u * u * t) + c1 * (3.0 * u * t * t) + p1 * (t * t * t)
		pts.append(pt)
	_lines.draw_polyline(pts, col, width, true)
