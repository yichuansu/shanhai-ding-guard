extends Control
## 开局界面：选守鼎人和鼎劫等级。未解锁的守鼎人显示解锁条件和进度。

const PAPER := Color("efe9dc")
const INK := Color("1c2421")
const MUTED := Color("59655f")
const ACCENT := Color("1f5a4e")
const BRONZE := Color("9c6a27")

var _selected: StringName = &""
var _level := 0
var _cards: HBoxContainer
var _level_label: Label
var _rules: Label
var _start: Button
var _note: Label


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(PaperBg.make())
	var root := VBoxContainer.new()
	UiFrame.center(root, 48, 16)
	# 排得紧凑些：手机上画布高度只有 720（iPhone 底部还要让出安全区），宽度 1280～1600，都要一屏放下
	root.add_theme_constant_override("separation", 12)
	add_child(root)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 32)
	root.add_child(head)
	head.add_child(_label(40, INK, "选择守鼎人"))
	var stats := _label(20, MUTED, "已开局 %d 次 · 通关 %d 次 · 图鉴收录 %d/%d" % [Game.profile.runs_started, Game.profile.runs_won,
		Bestiary.progress(Content.lib, Game.profile).x, Bestiary.progress(Content.lib, Game.profile).y])
	stats.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	head.add_child(stats)
	root.add_child(_daily_row())
	_cards = HBoxContainer.new()
	_cards.add_theme_constant_override("separation", 20)
	_cards.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_cards)

	var asc_row := HBoxContainer.new()
	asc_row.add_theme_constant_override("separation", 16)
	root.add_child(asc_row)
	asc_row.add_child(_label(26, INK, "鼎劫"))
	asc_row.add_child(_button("－", func() -> void: _set_level(_level - 1), 64))
	_level_label = _label(26, BRONZE)
	_level_label.custom_minimum_size = Vector2(210, 0)
	_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	asc_row.add_child(_level_label)
	asc_row.add_child(_button("＋", func() -> void: _set_level(_level + 1), 64))
	_rules = _label(20, MUTED)
	_rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# 规则多时只显示两行，免得把底部按钮挤出屏幕
	_rules.max_lines_visible = 2
	_rules.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_rules.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rules.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	asc_row.add_child(_rules)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 16)
	root.add_child(bottom)
	_start = _button("开始", _on_start, 180)
	bottom.add_child(_start)
	if Game.has_active_run():
		bottom.add_child(_button("继续当前一局", Game.goto_map, 200))
	bottom.add_child(_button("山海经图鉴", Game.goto_bestiary, 180))
	bottom.add_child(_button("战绩", Game.goto_history, 120))
	bottom.add_child(_button("美术预览", Game.goto_art_preview, 160))
	_note = _label(20, Color("b04f2c"))
	_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_note.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_note.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bottom.add_child(_note)

	var unlocked := KeeperUnlocks.unlocked_ids(Content.lib, Game.profile)
	_selected = unlocked[0] if not unlocked.is_empty() else &""
	if Game.run != null and unlocked.has(Game.run.keeper_id):
		_selected = Game.run.keeper_id
	_level = Game.profile.max_ascension(_selected)
	_refresh()


func _refresh() -> void:
	for child in _cards.get_children():
		_cards.remove_child(child)
		child.queue_free()
	for id in Content.lib.keeper_ids():
		_cards.add_child(_keeper_card(id))
	var max_level := Game.profile.max_ascension(_selected)
	_level = clampi(_level, 0, max_level)
	_level_label.text = "第 %d 级 / 最高 %d" % [_level, max_level]
	var rules := Ascension.rules_up_to(_level)
	var next_hint := ""
	if max_level < Ascension.MAX_LEVEL:
		next_hint = "\n第 %d 级通关解锁第 %d 级：%s" % [max_level, max_level + 1, Ascension.LEVEL_TEXT[max_level]]
	_rules.text = ("本级：" + "；".join(rules) if not rules.is_empty() else "第 0 级没有额外规则") + next_hint
	var keeper: KeeperDef = Content.lib.keepers.get(_selected)
	_start.disabled = keeper == null or not KeeperUnlocks.is_unlocked(keeper, Content.lib, Game.profile)
	_note.text = "「开始」会放弃当前这一局" if Game.has_active_run() else ""


## 每日挑战：今天的守鼎人与鼎劫，一天一次。
func _daily_row() -> Control:
	var date := DailyChallenge.today()
	var cfg := DailyChallenge.config(Content.lib, date)
	var keeper: KeeperDef = Content.lib.keepers.get(cfg["keeper"])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	var played := Game.profile.has_played_daily(date)
	var btn := _button("今日已挑战" if played else "每日挑战", _on_daily, 200)
	btn.disabled = played or keeper == null
	row.add_child(btn)
	var trial := "（未解锁，今天可试用）" if keeper != null and not KeeperUnlocks.is_unlocked(keeper, Content.lib, Game.profile) else ""
	var lines := PackedStringArray(["每日挑战 %s：%s%s · 鼎劫第 %d 级 · 人人同图同奖励，一天一次" % [
		date, keeper.display_name if keeper else "？", trial, int(cfg["ascension"])]])
	var info := PackedStringArray()
	if played:
		info.append("今日：" + DailyChallenge.result_text(Game.profile.daily[date]))
	var streak := Game.profile.daily_streak(date)
	if streak > 0:
		info.append("连续 %d 天" % streak)
	if Game.profile.best_daily_score() > 0:
		info.append("最高得分 %d" % Game.profile.best_daily_score())
	if not info.is_empty():
		lines.append(" · ".join(info))
	var label := _label(20, BRONZE, "\n".join(lines))
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(label)
	return row


func _on_daily() -> void:
	if Game.start_daily():
		Game.goto_map()


## 守鼎人卡片：按钮做底（点选），里面放分段文字，从顶部排起、避开四角的角花。
func _keeper_card(id: StringName) -> Button:
	var k: KeeperDef = Content.lib.keepers[id]
	var unlocked := KeeperUnlocks.is_unlocked(k, Content.lib, Game.profile)
	var selected := id == _selected
	var b := Button.new()
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.toggle_mode = true
	b.button_pressed = selected
	b.disabled = not unlocked
	b.clip_contents = true
	b.pressed.connect(func() -> void:
		_selected = id
		_level = Game.profile.max_ascension(id)
		_refresh())
	var color := b.get_theme_color("font_disabled_color" if not unlocked else ("font_pressed_color" if selected else "font_color"), "Button")
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	b.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.offset_left = CARD_PAD.x
	box.offset_right = -CARD_PAD.x
	box.offset_top = CARD_PAD.y
	box.offset_bottom = -CARD_PAD.y
	var title := HBoxContainer.new()
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(title)
	title.add_theme_constant_override("separation", 10)
	# 标题行：名字、"已选"、右侧鼎劫最高等级，都不折行，省出卡片高度
	title.add_child(_title_part(k.display_name, 26, color))
	if selected and unlocked:
		title.add_child(_title_part("已选", 20, Color("e2c07a")))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_child(spacer)
	if unlocked:
		title.add_child(_title_part("鼎劫最高 %d" % Game.profile.max_ascension(id), 18, color))
	if unlocked:
		box.add_child(_card_line(_trim_period(k.description), 20, color))
		box.add_child(_card_line("技能 · %s（灵气 %d）：%s" % [k.skill.display_name, k.skill.spirit_cost, _trim_period(k.skill.description)], 20, color))
		for p in k.passives:
			box.add_child(_card_line("被动 · " + _trim_period(p.description), 20, color))
		var names := PackedStringArray()
		for beast in k.starting_beasts:
			names.append(RunRules.beast_name(Content.lib, beast))
		box.add_child(_card_line("开局 · %s · 镇鼎符 %d" % ["、".join(names), k.starting_talismans], 20, color))
	else:
		box.add_child(_card_line("未解锁", 20, color))
		box.add_child(_card_line(_trim_period(k.unlock_hint), 20, color))
		box.add_child(_card_line("进度：" + KeeperUnlocks.progress_text(k, Content.lib, Game.profile), 20, color))
	return b


## 卡片里文字的内边距：避开按钮贴图四角的角花
const CARD_PAD := Vector2(26, 16)


func _title_part(text: String, size: int, color: Color) -> Label:
	var l := _label(size, color, text)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.size_flags_vertical = Control.SIZE_SHRINK_END
	return l


func _card_line(text: String, size: int, color: Color) -> Label:
	var l := _label(size, color, text)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## 去掉句末的句号：窄卡片里句号常被单独挤到下一行，分段排列时也不需要它。
func _trim_period(text: String) -> String:
	return text.strip_edges().trim_suffix("。")


func _set_level(level: int) -> void:
	_level = level
	_refresh()


func _on_start() -> void:
	Game.start_new_run(-1, _selected, _level)
	Game.goto_map()


func _label(size: int, color: Color, text: String = "") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, callback: Callable, width: int = 200) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 56)
	b.pressed.connect(callback)
	return b
