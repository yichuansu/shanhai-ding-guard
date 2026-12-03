extends Control
## 灰盒路线图：每层一列按钮，节点之间画连线，只有可前往的节点能点。正式版换成卷轴式地图。

const LINE_FAINT := Color(0.35, 0.33, 0.28, 0.25)
const LINE_TAKEN := Color("1f5a4e")
const LINE_OPEN := Color("c9a25a")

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
	UiFrame.center(root, 60, 40)
	root.add_theme_constant_override("separation", 24)
	add_child(root)
	_header = _label(30)
	# 阵容一长这行会很长：换行，别把整个界面撑出屏幕
	_header.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_header)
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
	# 各列等分宽度、节点居中：窄屏（触屏放大后）也能把整张路线图放下
	_columns.add_theme_constant_override("separation", 12)
	area.add_child(_columns)
	area.resized.connect(_lines.queue_redraw)
	_report = _label(22)
	_report.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_report)
	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 16)
	root.add_child(bottom)
	var progress := Bestiary.progress(Content.lib, Game.profile)
	var bestiary := Button.new()
	bestiary.text = "山海经图鉴 %d/%d" % [progress.x, progress.y]
	bestiary.custom_minimum_size = Vector2(280, 64)
	bestiary.pressed.connect(Game.goto_bestiary)
	bottom.add_child(bestiary)
	var history := Button.new()
	history.text = "战绩"
	history.custom_minimum_size = Vector2(200, 64)
	history.pressed.connect(Game.goto_history)
	bottom.add_child(history)
	var start := Button.new()
	start.text = "守鼎人与新的一局"
	start.custom_minimum_size = Vector2(280, 64)
	start.pressed.connect(Game.goto_start)
	bottom.add_child(start)
	if not Game.run.pending_reward.is_empty() or not Game.run.pending_learn.is_empty():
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
			var b := Button.new()
			var mark := "✓ " if run.visited.has(id) else ""
			b.text = mark + MapNode.DISPLAY[node.type]
			b.custom_minimum_size = Vector2(130, 72)
			b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			b.disabled = not available.has(id)
			b.pressed.connect(_on_node.bind(id))
			col.add_child(b)
			_buttons[id] = b
	_lines.queue_redraw.call_deferred()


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
			var width := 3.0
			if run.visited.has(n.id) and run.visited.has(t):
				col = LINE_TAKEN
				width = 6.0
			elif n.id == run.current_node and not run.finished:
				col = LINE_OPEN
				width = 5.0
			_lines.draw_line(p0, p1, col, width, true)


func _on_node(id: int) -> void:
	var message := Game.enter_node(id)
	if message != "":
		_refresh()


func _label(size: int) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", Color("1c2421"))
	return l
