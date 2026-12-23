extends Control
## 古籍舆图式分支路线图：柔和墨色曲线连线 + 按节点类型分化的朱砂/青铜印记牌面，只有可前往节点可点。

const LINE_FAINT := Color(0.32, 0.29, 0.24, 0.28)
const LINE_TAKEN := Color("246350")
const LINE_OPEN := Color("c48a28")

## 各节点类型的专属古籍印色（区分战斗、精英、首领与休整/机缘节点）
const NODE_ACCENTS := {
	MapNode.Type.BATTLE: Color("2b5e4e"),
	MapNode.Type.ELITE: Color("9c6a27"),
	MapNode.Type.EVENT: Color("3b5d7a"),
	MapNode.Type.SHOP: Color("876c3a"),
	MapNode.Type.FORGE: Color("9e4b2b"),
	MapNode.Type.REST: Color("3b7556"),
	MapNode.Type.BOSS: Color("9c2f24"),
}

var _header: Label
var _report: Label
var _columns: HBoxContainer
var _lines: Control
## node_id -> Button
var _buttons: Dictionary = {}


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(PaperBg.make())
	var root := VBoxContainer.new()
	UiFrame.center(root, 56, 30)
	root.add_theme_constant_override("separation", 18)
	add_child(root)

	# 顶部宣纸青铜卷头栏
	var head_panel := PanelContainer.new()
	var hsb := StyleBoxFlat.new()
	hsb.bg_color = Color("f6f1e6", 0.92)
	hsb.border_color = Color("8c7654")
	hsb.set_border_width_all(2)
	hsb.set_corner_radius_all(6)
	hsb.content_margin_left = 18
	hsb.content_margin_right = 18
	hsb.content_margin_top = 10
	hsb.content_margin_bottom = 10
	head_panel.add_theme_stylebox_override("panel", hsb)
	root.add_child(head_panel)
	_header = _label(26)
	_header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	head_panel.add_child(_header)

	var area := Control.new()
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(area)
	_lines = Control.new()
	_lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lines.draw.connect(_draw_lines)
	area.add_child(_lines)
	_columns = HBoxContainer.new()
	_columns.set_anchors_preset(Control.PRESET_FULL_RECT)
	_columns.add_theme_constant_override("separation", 14)
	area.add_child(_columns)
	area.resized.connect(_lines.queue_redraw)

	_report = _label(22)
	_report.add_theme_color_override("font_color", Color("4d5752"))
	_report.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_report)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 16)
	root.add_child(bottom)
	var progress := Bestiary.progress(Content.lib, Game.profile)
	var bestiary := Button.new()
	bestiary.text = "山海经图鉴 %d/%d" % [progress.x, progress.y]
	bestiary.custom_minimum_size = Vector2(280, 60)
	bestiary.pressed.connect(Game.goto_bestiary)
	bottom.add_child(bestiary)
	var history := Button.new()
	history.text = "战绩"
	history.custom_minimum_size = Vector2(180, 60)
	history.pressed.connect(Game.goto_history)
	bottom.add_child(history)
	var start := Button.new()
	start.text = "守鼎人与新的一局"
	start.custom_minimum_size = Vector2(280, 60)
	start.pressed.connect(Game.goto_start)
	bottom.add_child(start)
	if Game.has_pending_choice():
		Game.after_battle.call_deferred()
		return
	_refresh()


func _refresh() -> void:
	var run := Game.run
	var names: PackedStringArray = []
	for b in run.roster:
		var def: BeastDef = Content.lib.beasts.get(b.beast_id)
		var label := def.display_name if def else String(b.beast_id)
		names.append("%s%s%s" % [label, "" if b.tier == 1 else "★%d" % b.tier, Learning.short_tag(Content.lib, b)])
	var keeper: KeeperDef = Content.lib.keepers.get(run.keeper_id)
	_header.text = ("每日挑战 %s · " % run.daily if run.daily != "" else "") + ("%s · 鼎劫 %d · " % [keeper.display_name, run.ascension] if keeper else "") + Regions.display(run.region()) + "（%d/%d）" % [run.act + 1, Regions.ORDER.size()] + " · 鼎 %d/%d · 贝币 %d · 镇鼎符 %d · 法宝 %d · 阵容（%d/%d）：%s" % [
		run.ding_hp, run.ding_max, run.shells, run.talismans, run.relic_ids.size(),
		run.roster.size(), run.roster_cap, "、".join(names)]
	var status := ""
	if run.finished:
		status = "本局胜利！" if run.won else "本局失败。"
		status += " 点下方「守鼎人与新的一局」再来一局。"
	_report.text = "%s %s" % [Game.last_report, status]
	for child in _columns.get_children():
		_columns.remove_child(child)
		child.queue_free()
	_buttons.clear()
	var available := run.available_nodes()
	for layer in run.map.layers:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.alignment = BoxContainer.ALIGNMENT_CENTER
		col.add_theme_constant_override("separation", 18)
		_columns.add_child(col)
		for id in layer:
			var node := run.map.nodes[id]
			var b := _make_node_button(node, run.visited.has(id), available.has(id))
			b.pressed.connect(_on_node.bind(id))
			col.add_child(b)
			_buttons[id] = b
	_lines.queue_redraw.call_deferred()


func _make_node_button(node: MapNode, visited: bool, open: bool) -> Button:
	var b := Button.new()
	var is_boss := node.type == MapNode.Type.BOSS
	var is_elite := node.type == MapNode.Type.ELITE
	var accent: Color = NODE_ACCENTS.get(node.type, Color("2b5e4e"))
	var mark := "✓ " if visited else ""
	b.text = mark + MapNode.DISPLAY[node.type]
	b.custom_minimum_size = Vector2(148, 86) if is_boss else Vector2(126, 70)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.disabled = not open
	b.add_theme_font_size_override("font_size", 28 if is_boss else 23)

	if open:
		# 可前往节点：醒目的专属印色牌面 + 鎏金框，首领与精英更有仪式感
		for state_name: String in ["normal", "hover", "pressed", "focus"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = accent.lightened(0.1) if state_name == "hover" else (accent.darkened(0.12) if state_name == "pressed" else accent)
			sb.border_color = Color("f2cf83") if state_name == "hover" else Color("d4a448")
			sb.set_border_width_all(3)
			sb.set_corner_radius_all(8 if is_boss else 6)
			b.add_theme_stylebox_override(state_name, sb)
		for c in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
			b.add_theme_color_override(c, Color("fbf6ea"))
	else:
		# 未来节点与已走节点：温润宣纸印签底 + 顶部节点专属细色条，一眼识别整张图的策略路线！
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("e2ece6") if visited else Color("f3ede0")
		sb.border_color = LINE_TAKEN if visited else accent
		sb.set_border_width_all(2)
		sb.border_width_top = 6 if (is_boss or is_elite) else 5
		sb.set_corner_radius_all(8 if is_boss else 6)
		b.add_theme_stylebox_override("disabled", sb)
		b.add_theme_color_override("font_disabled_color", LINE_TAKEN if visited else (accent.darkened(0.18) if (is_boss or is_elite) else Color("454c48")))
	return b


func _draw_lines() -> void:
	var run := Game.run
	if run == null:
		return
	var origin := _lines.get_global_rect().position
	for n in run.map.nodes:
		var from: Button = _buttons.get(n.id)
		if from == null:
			continue
		for t in n.next:
			var to: Button = _buttons.get(t)
			if to == null:
				continue
			var a := from.get_global_rect()
			var b := to.get_global_rect()
			var p0 := Vector2(a.end.x, a.get_center().y) - origin
			var p1 := Vector2(b.position.x, b.get_center().y) - origin
			var col := LINE_FAINT
			var width := 2.6
			if run.visited.has(n.id) and run.visited.has(t):
				col = LINE_TAKEN
				width = 5.5
			elif n.id == run.current_node and not run.finished:
				col = LINE_OPEN
				width = 4.8
			_draw_scroll_curve(p0, p1, col, width)


## 柔和的古籍卷轴 S 形贝塞尔墨径连线。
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


func _on_node(id: int) -> void:
	var message := Game.enter_node(id)
	if message != "":
		_refresh()


func _label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color("1c2421"))
	return l
