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
	UiFrame.center(root, 80, 40)
	# 排得紧凑些：触屏整体放大后（约 1280×720 级别的画布）也要一屏放下
	root.add_theme_constant_override("separation", 16)
	add_child(root)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 32)
	root.add_child(head)
	head.add_child(_label(48, INK, "选择守鼎人"))
	var stats := _label(22, MUTED, "已开局 %d 次 · 通关 %d 次 · 图鉴收录 %d/%d" % [Game.profile.runs_started, Game.profile.runs_won,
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
	asc_row.add_child(_label(30, INK, "鼎劫"))
	asc_row.add_child(_button("－", func() -> void: _set_level(_level - 1), 70))
	_level_label = _label(30, BRONZE)
	_level_label.custom_minimum_size = Vector2(320, 0)
	asc_row.add_child(_level_label)
	asc_row.add_child(_button("＋", func() -> void: _set_level(_level + 1), 70))
	_rules = _label(22, MUTED)
	_rules.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_rules.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rules.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	asc_row.add_child(_rules)

	var bottom := HBoxContainer.new()
	bottom.add_theme_constant_override("separation", 16)
	root.add_child(bottom)
	_start = _button("开始", _on_start, 220)
	bottom.add_child(_start)
	if Game.has_active_run():
		bottom.add_child(_button("继续当前一局", Game.goto_map, 220))
	bottom.add_child(_button("山海经图鉴", Game.goto_bestiary, 220))
	bottom.add_child(_button("战绩", Game.goto_history, 160))
	bottom.add_child(_button("美术预览", Game.goto_art_preview, 200))
	_note = _label(22, Color("b04f2c"))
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
	_level_label.text = "第 %d 级（已解锁到第 %d 级）" % [_level, max_level]
	var rules := Ascension.rules_up_to(_level)
	var next_hint := ""
	if max_level < Ascension.MAX_LEVEL:
		next_hint = "\n用这位守鼎人在第 %d 级通关，解锁第 %d 级：%s" % [max_level, max_level + 1, Ascension.LEVEL_TEXT[max_level]]
	_rules.text = ("本级规则：\n" + "\n".join(rules) if not rules.is_empty() else "第 0 级：没有额外规则。") + next_hint
	var keeper: KeeperDef = Content.lib.keepers.get(_selected)
	_start.disabled = keeper == null or not KeeperUnlocks.is_unlocked(keeper, Content.lib, Game.profile)
	_note.text = "点「开始」会放弃当前这一局。" if Game.has_active_run() else ""


## 每日挑战：今天的守鼎人与鼎劫，一天一次。
func _daily_row() -> Control:
	var date := DailyChallenge.today()
	var cfg := DailyChallenge.config(Content.lib, date)
	var keeper: KeeperDef = Content.lib.keepers.get(cfg["keeper"])
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	var played := Game.profile.has_played_daily(date)
	var btn := _button("今日已挑战" if played else "开始每日挑战", _on_daily, 260)
	btn.disabled = played or keeper == null
	row.add_child(btn)
	var trial := "（未解锁，今天可试用）" if keeper != null and not KeeperUnlocks.is_unlocked(keeper, Content.lib, Game.profile) else ""
	var lines := PackedStringArray(["每日挑战 %s（UTC）：%s%s · 鼎劫第 %d 级 · 所有人同一张路线图、同一组奖励，只有一次机会" % [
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
	var label := _label(22, BRONZE, "\n".join(lines))
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(label)
	return row


func _on_daily() -> void:
	if Game.start_daily():
		Game.goto_map()


func _keeper_card(id: StringName) -> Button:
	var k: KeeperDef = Content.lib.keepers[id]
	var unlocked := KeeperUnlocks.is_unlocked(k, Content.lib, Game.profile)
	var lines := PackedStringArray([k.display_name])
	if unlocked:
		lines.append(k.description)
		lines.append("技能 · %s：%s（灵气 %d）" % [k.skill.display_name, k.skill.description, k.skill.spirit_cost])
		for p in k.passives:
			lines.append("被动：" + p.description)
		var names := PackedStringArray()
		for b in k.starting_beasts:
			names.append(RunRules.beast_name(Content.lib, b))
		lines.append("开局：%s · 镇鼎符 %d" % ["、".join(names), k.starting_talismans])
		lines.append("鼎劫最高第 %d 级" % Game.profile.max_ascension(id))
	else:
		lines.append("未解锁")
		lines.append(k.unlock_hint)
		lines.append("进度：" + KeeperUnlocks.progress_text(k, Content.lib, Game.profile))
	var b := Button.new()
	b.text = "\n".join(lines)
	b.custom_minimum_size = Vector2(0, 0)
	b.add_theme_font_size_override("font_size", 22)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.toggle_mode = true
	b.button_pressed = id == _selected
	b.disabled = not unlocked
	b.pressed.connect(func() -> void:
		_selected = id
		_level = Game.profile.max_ascension(id)
		_refresh())
	return b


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
	b.custom_minimum_size = Vector2(width, 60)
	b.pressed.connect(callback)
	return b
