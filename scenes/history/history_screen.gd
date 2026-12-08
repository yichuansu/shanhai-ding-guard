extends Control
## 战绩：总览 + 最近的若干局。每局一张卡：结果、止步处、死因、最终阵容、法宝、统计，败局附下一局的建议。

const INK := Color("1c2421")
const MUTED := Color("59655f")
const BRONZE := Color("9c6a27")
const ACCENT := Color("1f5a4e")
const DANGER := Color("8e2a1e")
const RESULT_COLORS := {"won": ACCENT, "lost": DANGER, "abandoned": MUTED}

var _list: VBoxContainer


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(PaperBg.make())
	var root := VBoxContainer.new()
	UiFrame.center(root, 60, 36)
	root.add_theme_constant_override("separation", 18)
	add_child(root)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 24)
	root.add_child(top)
	var back := Button.new()
	back.text = "返回"
	back.custom_minimum_size = Vector2(140, 60)
	back.pressed.connect(func() -> void:
		if Game.has_active_run():
			Game.goto_map()
		else:
			Game.goto_start())
	top.add_child(back)
	top.add_child(_label(40, INK, "战绩"))

	var history: Array = Game.profile.history
	var overview := _label(24, MUTED, _overview_text(history))
	overview.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(overview)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	root.add_child(scroll)
	UiFrame.touch_scroll(scroll)
	_list = VBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 16)
	scroll.add_child(_list)
	if history.is_empty():
		_list.add_child(_label(26, MUTED, "还没有记录。打完或放弃一局后，这里会记下止步处、死因和最终阵容。"))
	for e: Dictionary in history:
		_list.add_child(_entry_card(e))


func _overview_text(history: Array) -> String:
	var o := RunHistory.overview(history)
	var parts := PackedStringArray(["最近 %d 局" % int(o["runs"]), "通关 %d 局" % int(o["won"])])
	var wins: Dictionary = o["keeper_wins"]
	for id: String in wins:
		var k: KeeperDef = Content.lib.keepers.get(StringName(id))
		parts.append("%s通关 %d" % [k.display_name if k else id, int(wins[id])])
	if str(o["top_killer"]) != "":
		parts.append("最常打穿铜鼎的：%s（%d 局）" % [RunRules.beast_name(Content.lib, StringName(str(o["top_killer"]))), int(o["top_killer_count"])])
	parts.append("累计开局 %d · 通关 %d" % [Game.profile.runs_started, Game.profile.runs_won])
	return " · ".join(parts)


func _entry_card(e: Dictionary) -> Control:
	var panel := PanelContainer.new()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	box.add_child(_label(28, RESULT_COLORS.get(str(e.get("result", "")), INK), RunHistory.headline(Content.lib, e)))
	box.add_child(_label(24, INK, RunHistory.where_text(Content.lib, e)))
	var cause := RunHistory.cause_text(Content.lib, e)
	if cause != "":
		box.add_child(_label(24, DANGER, cause))
	for c in box.get_children():
		(c as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	var roster_row := HFlowContainer.new()
	roster_row.add_theme_constant_override("h_separation", 14)
	roster_row.add_theme_constant_override("v_separation", 8)
	box.add_child(roster_row)
	for b: Dictionary in e.get("roster", []):
		roster_row.add_child(_beast_chip(b))

	var stats: Dictionary = e.get("stats", {})
	var relic_names := PackedStringArray()
	for id: Variant in e.get("relics", []):
		var r: RelicDef = Content.lib.relics.get(StringName(str(id)))
		relic_names.append(r.display_name if r else str(id))
	var stat_line := _label(22, MUTED, "打赢 %d 场 · 致命一击 %d · 捕获 %d · 贝币 %d · 种子 %d%s" % [
		int(stats.get("battles", 0)), int(stats.get("kills", 0)), int(stats.get("captures", 0)), int(stats.get("shells", 0)),
		int(e.get("seed", 0)), "" if relic_names.is_empty() else " · 法宝：" + "、".join(relic_names)])
	stat_line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(stat_line)
	for tip in RunHistory.tips(Content.lib, e):
		var l := _label(22, BRONZE, "下一局：" + tip)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(l)
	return panel


func _beast_chip(b: Dictionary) -> Control:
	var id := StringName(str(b.get("id", "")))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var art := BeastArt.beast_texture(id)
	if art != null:
		var icon := TextureRect.new()
		icon.texture = art
		icon.custom_minimum_size = Vector2(48, 48)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)
	var tier := int(b.get("tier", 1))
	var learned := StringName(str(b.get("learned", "")))
	var text := RunRules.beast_name(Content.lib, id) + ("" if tier <= 1 else "★%d" % tier)
	if learned != &"":
		text += "·悟" + RunRules.beast_name(Content.lib, learned)
	row.add_child(_label(22, INK, text))
	return row


func _label(size: int, color: Color, text: String = "") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l
