extends Node2D
## 守鼎战控制器：驱动 SimClock → BattleSim，把点击翻译成意图，刷新 HUD，按事件播音效和震屏。
## 布局（按手机横屏排）：战场铺满，界面只占边角的小条，建造 / 升级就地弹出。两种排法，_fit_camera 自动挑战场更大的那种：
##   顶栏：左上资源条、顶部中间波次条（含提前召唤）、右上暂停 / 倍速、左下技能、右下五行阵（成阵才显示）
##   侧栏（宽屏手机，战场左右本来就有空）：左列资源 + 技能，右列暂停 / 倍速 + 波次，顶部完全让给战场
## 界面都在安全区以内（避开圆角、灵动岛、底部横条），战场背景照样铺满全屏。
## 操作：
##   点空鼎位 → 鼎位旁弹出可部署的异兽，点一只就部署（鼠标悬停选项可预览射程）
##   点已部署的异兽 → 旁边弹出升级 / 收回（长按面板看特性）
##   点带"可收"金圈的敌人 → 消耗镇鼎符捕获
##   点技能按钮 → 再点战场释放（金色圈是范围，右键取消）
##   波次条倒计时期间可"提前召唤"下一波，剩余时间越多奖励灵气越多
##   长按（触屏）或悬停（鼠标）建造选项、技能按钮、升级面板，弹出详情：数值、特性、习得进度

const SLOT_PICK_RADIUS := 56.0
const ENEMY_PICK_PADDING := 24.0
const SHAKE_DECAY := 6.0
const LONG_PRESS_MS := 400
const LONG_PRESS_SLOP := 24.0
## 弹出菜单离鼎位中心的距离（战场坐标）
const POPUP_GAP := 70.0
const BattleArt := preload("res://scenes/battle/battle_art.gd")

var _dialog: CanvasLayer
var sim: BattleSim
var clock := SimClock.new()
var selected_slot := -1

@onready var view: BattleView = $View
@onready var camera: Camera2D = $Camera

var _status: Control
var _res_chip: PanelContainer
var _wave_chip: PanelContainer
var _wave_box: BoxContainer
var _ctl: BoxContainer
var _right_col: VBoxContainer
var _side_layout := false
var _build_panel: PanelContainer
var _build_row: GridContainer
var _build_buttons: Dictionary = {}  # uid → Button
var _build_slot := -1
var _speed_button: Button
var _pause_button: Button
var _skill_button: Button
var _commands: VBoxContainer
var _hero_button: Button
var _formation_label: Label
var _formation_chip: PanelContainer
var _wave_label: Label
var _call_button: Button
var _tower_panel: PanelContainer
var _tower_title: Label
var _upgrade_button: Button
var _recall_button: Button
var _guard_row: HBoxContainer
var _guard_button: Button
var _guard_reset: Button
var _guard_cancel: Button
var _result_panel: PanelContainer
var _result_details: Label
var _result_label: Label
var _skill_aiming := false
var _finished := false
var _shake := 0.0
var _hud: Control
var _detail_panel: PanelContainer
var _detail_label: Label
var _tower_info: Label
var _hover_details := not DisplayServer.is_touchscreen_available()
# 长按状态：按下的控件、按下时刻与位置；触发后吞掉这次松手的点击
var _lp_control: Control
var _lp_text := Callable()
var _lp_start_ms := 0
var _lp_origin := Vector2.ZERO
var _lp_fired := false
# 弹窗与 HUD 微动效状态：只在显隐切换或数值突变时触发，避免每帧重复重置 Tween
var _build_panel_shown_slot := -1
var _tower_panel_shown_slot := -1
var _prev_formation_text := ""
var _ui_tweens: Dictionary = {}  # Control → Tween


func _ready() -> void:
	var node_id := Game.pending_node_id
	if node_id < 0:
		Game.goto_map.call_deferred()
		return
	var def := Game.battle_def_for_node(node_id)
	sim = BattleSim.create(def, Content.lib.beasts, Content.lib.chart, Game.make_battle_setup(node_id))
	if sim.error != "":
		push_error(sim.error)
		Game.goto_map.call_deferred()
		return
	clock.speed = Game.profile.sim_speed
	view.sim = sim
	view.clock = clock
	_build_hud(def)
	_fit_camera()
	get_viewport().size_changed.connect(_fit_camera)
	sim.begin()
	_refresh_hud()


func _process(delta: float) -> void:
	if sim == null:
		return
	_shake = maxf(_shake - delta * SHAKE_DECAY, 0.0)
	_check_long_press()
	camera.offset = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * 18.0 * _shake * _shake
	if _finished or _dialog != null:
		return
	var ticks := clock.advance(delta)
	for i in ticks:
		sim.step()
		view.on_events(sim.events)
		_react(sim.events)
		if sim.battle.trial_enabled and not sim.trial_offers().is_empty():
			_show_trial()
			break
		if not sim.is_running():
			break
	_refresh_hud()
	if not sim.is_running():
		_show_result()


func _react(events: Array[Dictionary]) -> void:
	for ev in events:
		match ev["type"]:
			"hit":
				var is_crit := bool(ev.get("crit", false))
				Sfx.play("crit" if is_crit else "hit")
				if is_crit:
					_shake = maxf(_shake, 0.14)
			"splash":
				_shake = maxf(_shake, 0.12)
			"killed":
				Sfx.play("kill")
			"captured":
				Sfx.play("capture")
				_shake = maxf(_shake, 0.4)
				_pulse_chip(_res_chip, Color(1.0, 0.96, 0.78, 1.0))
			"leaked":
				Sfx.play("leak")
				_shake = 1.0
				_pulse_chip(_res_chip, Color(1.0, 0.76, 0.72, 1.0))
			"deployed", "recalled":
				Sfx.play("deploy")
			"upgraded":
				Sfx.play("upgrade")
				if _tower_panel != null and _tower_panel.visible:
					_pulse_chip(_tower_panel, Color(1.0, 0.96, 0.80, 1.0))
			"skill":
				Sfx.play("skill")
				var op := StringName(ev.get("op", &""))
				if op == &"smite_strongest":
					_shake = maxf(_shake, 0.72)
				elif op == &"damage_area":
					_shake = maxf(_shake, 0.6)
				else:
					_shake = maxf(_shake, 0.28)
			"wave_called":
				Sfx.play("wave")
			"guard_broken":
				_shake = maxf(_shake, 0.3)
			"towers_stunned":
				Sfx.play("skill")
				_shake = maxf(_shake, 0.4)
			"spirit_drained":
				Sfx.play("skill")
			"summoned":
				Sfx.play("leak")
				_shake = maxf(_shake, 0.7)
			"spawned":
				pass


func _unhandled_input(event: InputEvent) -> void:
	if sim == null or _finished or _dialog != null:
		return
	if event is InputEventMouseMotion:
		var p := get_global_mouse_position()
		if _skill_aiming or view.hero_selected or view.guard_slot >= 0:
			view.aim_position = p
		view.hover_slot = -1 if view.hero_selected or view.guard_slot >= 0 else _slot_at(p)
		return
	var mb := event as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_RIGHT:
		view.hero_selected = false
		_set_aiming(false)
		_select_slot(-1)
		return
	if mb.button_index != MOUSE_BUTTON_LEFT:
		return
	var pos := get_global_mouse_position()
	if view.guard_slot >= 0:
		if sim.queue_guard(view.guard_slot, pos):
			_select_slot(-1)
		get_viewport().set_input_as_handled()
		return
	if _skill_aiming:
		sim.queue_skill(pos)
		_set_aiming(false)
		get_viewport().set_input_as_handled()
		return
	if view.hero_selected:
		sim.queue_hero_move(pos)
		view.hero_selected = false
		get_viewport().set_input_as_handled()
		return
	for e in sim.enemies:
		if not sim.can_capture(e):
			continue
		var center := sim.enemy_position(e)
		var reach := 22.0 + ENEMY_PICK_PADDING + (20.0 if e.def.rarity >= BeastDef.Rarity.ELITE else 0.0)
		if BeastArt.has_art(e.def.id):
			# 有美术时点在身体上，而不是脚底
			var h := BeastArt.display_height(e.def)
			center += Vector2(0, -h * 0.45)
			reach = h * 0.5 + ENEMY_PICK_PADDING
		if center.distance_to(pos) <= reach:
			if sim.talismans > 0:
				_show_capture(e)
			get_viewport().set_input_as_handled()
			return
	if sim.keeper != null and pos.distance_to(view.hero_center()) <= 46 and _slot_at(pos) < 0:
		_toggle_hero()
		get_viewport().set_input_as_handled()
		return
	var slot := _slot_at(pos)
	if slot >= 0:
		# 空鼎位弹建造菜单，有异兽的弹升级菜单；再点一次收起
		_select_slot(-1 if slot == selected_slot else slot)
		get_viewport().set_input_as_handled()
		return
	_select_slot(-1)


func _slot_at(pos: Vector2) -> int:
	for i in sim.battle.slots.size():
		if sim.battle.slots[i].distance_to(pos) <= SLOT_PICK_RADIUS:
			return i
	return -1


func _build_hud(_def: BattleDef) -> void:
	var canvas := CanvasLayer.new()
	add_child(canvas)
	# CanvasLayer 会切断主题继承，所以在下面包一层全屏 Control 显式挂上界面主题。
	# 宽屏时 HUD 和战场一样居中在 1920 宽的设计画幅里
	var layer := Control.new()
	UiFrame.center(layer, 0, 0)
	_hud = layer
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.theme = get_tree().root.theme
	canvas.add_child(layer)

	# 资源条（顶栏时在左上一行，侧栏时在左列竖排）
	_res_chip = _chip()
	layer.add_child(_res_chip)
	_res_chip.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT, Control.PRESET_MODE_MINSIZE, HUD_MARGIN)
	_status = Control.new()
	_status.draw.connect(func(): BattleArt.resources(_status,sim,_side_layout))
	_res_chip.add_child(_status)

	# 波次条：倒计时 + 提前召唤（顶栏时在顶部中间，侧栏时在右列）
	_wave_chip = _chip()
	layer.add_child(_wave_chip)
	_wave_box = BoxContainer.new()
	_wave_box.add_theme_constant_override("separation", 10)
	_wave_chip.add_child(_wave_box)
	_wave_label = _label(22, BattleArt.INK)
	_wave_chip.draw.connect(func(): BattleArt.wave_marks(_wave_chip,sim))
	_wave_label.custom_minimum_size = Vector2(0, 76)
	_wave_label.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_wave_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_wave_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_wave_box.add_child(_wave_label)
	_call_button = _button("", _on_call_pressed)
	_call_button.custom_minimum_size = Vector2(0, 52)
	_call_button.add_theme_font_size_override("font_size", 22)
	_wave_box.add_child(_call_button)

	# 暂停、倍速（右上）
	_ctl = BoxContainer.new()
	_ctl.add_theme_constant_override("separation", 10)
	_ctl.size_flags_horizontal = Control.SIZE_SHRINK_END
	layer.add_child(_ctl)
	_pause_button = _button("暂停", _toggle_pause)
	_pause_button.custom_minimum_size = Vector2(90, 56)
	_ctl.add_child(_pause_button)
	_speed_button = _button("", _toggle_speed)
	_speed_button.custom_minimum_size = Vector2(90, 56)
	_ctl.add_child(_speed_button)

	# 侧栏时的右列：暂停 / 倍速在上，波次在下
	_right_col = VBoxContainer.new()
	_right_col.add_theme_constant_override("separation", 10)
	_right_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_right_col)
	_right_col.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, HUD_MARGIN)
	_right_col.grow_horizontal = Control.GROW_DIRECTION_BEGIN

	if sim.keeper != null:
		_commands = VBoxContainer.new()
		layer.add_child(_commands)
		_hero_button = _button("", _toggle_hero)
		_hero_button.add_theme_font_size_override("font_size", 21)
		_commands.add_child(_hero_button)
	if sim.keeper != null and sim.keeper.skill != null:
		_skill_button = _button("", _on_skill_pressed)
		_skill_button.draw.connect(func(): BattleArt.skill(_skill_button,sim,_skill_aiming))
		_add_detail(_skill_button, func() -> String: return sim.keeper.skill.description)
		_commands.add_child(_skill_button)

	# 右下：五行阵（成阵才显示）
	_formation_chip = _chip()
	_formation_chip.visible = false
	_formation_chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_formation_chip)
	_formation_label = _label(20, Color("1f5a4e"))
	_formation_chip.add_child(_formation_label)
	_formation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_formation_chip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, HUD_MARGIN)
	_formation_chip.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_formation_chip.grow_vertical = Control.GROW_DIRECTION_BEGIN

	# 建造菜单：点空鼎位时在旁边弹出
	_build_panel = _chip()
	_build_panel.visible = false
	layer.add_child(_build_panel)
	_build_row = GridContainer.new()
	_build_row.add_theme_constant_override("h_separation", 8)
	_build_row.add_theme_constant_override("v_separation", 8)
	_build_panel.add_child(_build_row)

	# 升级菜单：点已部署的异兽时在旁边弹出；长按面板看特性
	_tower_panel = _chip()
	_tower_panel.visible = false
	layer.add_child(_tower_panel)
	_add_detail(_tower_panel, _selected_tower_detail)
	var tbox := VBoxContainer.new()
	tbox.add_theme_constant_override("separation", 8)
	_tower_panel.add_child(tbox)
	_tower_title = _label(22, Color("1c2421"))
	_tower_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tbox.add_child(_tower_title)
	_tower_info = _label(18, Color("3d4a44"))
	_tower_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tbox.add_child(_tower_info)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	tbox.add_child(row)
	_upgrade_button = _button("", _on_upgrade_pressed)
	_upgrade_button.custom_minimum_size = Vector2(150, 60)
	_upgrade_button.add_theme_font_size_override("font_size", 22)
	row.add_child(_upgrade_button)
	_recall_button = _button("", _on_recall_pressed)
	BattleArt.button(_recall_button,BattleArt.RED,true)
	_recall_button.custom_minimum_size = Vector2(110, 60)
	_recall_button.add_theme_font_size_override("font_size", 22)
	row.add_child(_recall_button)
	_guard_row = HBoxContainer.new()
	_guard_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tbox.add_child(_guard_row)
	_guard_button = _button("调整驻守", _start_guard_order)
	_guard_reset = _button("恢复自动", _reset_guard)
	for button in [_guard_button, _guard_reset]:
		button.add_theme_font_size_override("font_size", 21)
		_guard_row.add_child(button)
	_guard_cancel = _button("点击高亮路段驻守  ·  取消", _select_slot.bind(-1))
	_guard_cancel.add_theme_font_size_override("font_size", 21)
	layer.add_child(_guard_cancel)
	_guard_cancel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, HUD_MARGIN)
	_guard_cancel.hide()

	# 详情浮层：不挡点击
	_detail_panel = _chip()
	_detail_panel.visible = false
	_detail_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_detail_panel.custom_minimum_size = Vector2(520, 0)
	layer.add_child(_detail_panel)
	_detail_label = _label(22, Color("1c2421"))
	_detail_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_label.custom_minimum_size = Vector2(520, 0)
	_detail_panel.add_child(_detail_label)

	_build_title_card()

	_result_panel = _chip(true)
	_result_panel.custom_minimum_size = Vector2(600, 240)
	_result_panel.visible = false
	layer.add_child(_result_panel)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 20)
	_result_panel.add_child(box)
	_result_label = _label(40, Color("1c2421"))
	_result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_result_label)
	_result_details = _label(24,BattleArt.INK)
	_result_details.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_result_details)
	box.add_child(_button("继续", _leave))
	_result_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER, Control.PRESET_MODE_MINSIZE)
	_result_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_result_panel.grow_vertical = Control.GROW_DIRECTION_BOTH


## 开场标题卡：这座山的篇目、山名和原文摘句，顶部居中，几秒后淡出；不挡点击。
const TITLE_CARD_HOLD := 4.0
const TITLE_CARD_FADE := 1.2


var _title_card: Control


## 放在顶部：左上资源条和右上一列之间放得下就放中间，放不下就放到它们下面。
func _place_title_card() -> void:
	if not is_instance_valid(_title_card):
		return
	var sz := _title_card.get_combined_minimum_size()
	_title_card.size = sz
	var left := _res_chip.position.x + _res_chip.size.x + HUD_MARGIN
	var right := _right_col.position.x - HUD_MARGIN
	if right - left >= sz.x:
		_title_card.position = Vector2((left + right - sz.x) / 2.0, HUD_MARGIN)
	else:
		var below := maxf(_res_chip.position.y + _res_chip.size.y, _right_col.position.y + _right_col.size.y)
		_title_card.position = Vector2((_hud.size.x - sz.x) / 2.0, below + HUD_MARGIN)


func _build_title_card() -> void:
	var m: BattleMapDef = Content.lib.maps.get(sim.battle.map_id)
	if m == null:
		return
	var card := _chip()
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)
	var title := _label(30, BattleArt.RED)
	title.text = m.display_name()
	if Game.pending_node_id >= 0:
		var node := Game.run.map.nodes[Game.pending_node_id]
		if node.route != MapNode.PathKind.SHARED:
			title.text += " · " + MapNode.TITLES[node.route]
			if not sim.battle.branches.is_empty():
				title.text = node.layout_name()
			if node.phantom or node.nest:
				title.text += " · " + node.caption()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(title)
	if Game.pending_node_id >= 0 and Game.run.use_routes:
		var stop := Game.run.map.nodes[Game.pending_node_id]
		if stop.route != MapNode.PathKind.SHARED:
			if stop.layout() == MapNode.Layout.SIEGE:
				_note(box, "末波四路齐攻")
			elif stop.layout() == MapNode.Layout.MERGE:
				_note(box, "捕获线 +15%" if stop.nest else "合流处可拦两路")
			else:
				_note(box, stop.route_detail())
	if m.quote != "" and sim.paths.size() == 1:
		var quote := _label(20, Color("4a5650"))
		quote.text = "「%s」" % m.quote
		quote.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		quote.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		quote.custom_minimum_size = Vector2(minf(640.0, 26.0 * m.quote.length()), 0)
		box.add_child(quote)
	if not sim.battle.fords.is_empty():
		var ford := _label(20, Color("2f5a63"))
		ford.text = "涉水：水属加速 · 火属受阻 · 木属回血 · 土属无碍"
		ford.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(ford)
	_hud.add_child(card)
	_title_card = card
	_place_title_card.call_deferred()
	var tw := card.create_tween()
	tw.tween_interval(TITLE_CARD_HOLD)
	tw.tween_property(card, "modulate:a", 0.0, TITLE_CARD_FADE)
	tw.tween_callback(card.queue_free)


## 角落小条和弹出菜单用的紧凑底板：半透明宣纸 + 青铜细边，比主题面板省地方。
func _chip(large := false) -> PanelContainer:
	var panel := PanelContainer.new()
	BattleArt.panel(panel,large)
	return panel


## 镜头尽量把战场放大：路线、鼎位、铜鼎（连同敌人身高、异兽和铜鼎名字的位置）铺满安全区，
## 只避开界面元素实际占的那几块（四角的小条和按钮），而不是整条顶栏或整列侧栏都让出来。
## 顶栏、侧栏两种排法各算一次，取战场放得更大的那种。
## 每种排法从「整片安全区放得下」的最大倍数往下试，每档再试几种平移，第一个谁也不挡的就用。
## 都不行时退回老办法：整条顶栏 / 整列侧栏都让出来（这样一定不挡）。
const HUD_MARGIN := 10
## 顶栏布局占的高度、侧栏布局每列的宽度（界面画布单位），只在退回老办法时用
const TOP_BAR := 72.0
const RAIL_WIDTH := 196.0
## 每样东西在世界里要占的框（相对它的坐标）：敌人画在路上方、异兽画在鼎位上方、铜鼎下面有名字
const PATH_BOX := Rect2(-40, -100, 80, 140)
const SLOT_BOX := Rect2(-70, -130, 140, 200)
const DING_BOX := Rect2(-90, -110, 180, 260)
## 界面元素四周再留一点空
const OBSTACLE_PAD := 6.0
const FIT_STEP := 0.96
const FIT_MIN_RATIO := 0.6


func _fit_camera() -> void:
	var vp := get_viewport_rect().size
	var hud := _hud_rect(vp)
	var boxes := _content_boxes()
	var bb := boxes[0]
	for r in boxes:
		bb = bb.merge(r)
	var best := {}
	var best_side := false
	for side: bool in [false, true]:
		_side_layout = side
		_apply_layout()
		var fit := _search_fit(boxes, bb, hud, _hud_obstacles(hud))
		if fit.is_empty():
			fit = _rail_fit(bb, hud, side)
		if best.is_empty() or float(fit["z"]) > float(best["z"]) * 1.001:
			best = fit
			best_side = side
	if _side_layout != best_side:
		_side_layout = best_side
		_apply_layout()
	var bg := _bg_rect()
	var z := maxf(float(best["z"]), maxf(vp.x / bg.size.x, vp.y / bg.size.y))
	camera.zoom = Vector2(z, z)
	# 屏幕中心对应的世界坐标
	var c: Vector2 = bb.position + (vp / 2.0 - (best["tl"] as Vector2)) / z
	var half := vp / z / 2.0
	camera.position = Vector2(
		clampf(c.x, bg.position.x + half.x, bg.end.x - half.x),
		clampf(c.y, bg.position.y + half.y, bg.end.y - half.y))


## 背景铺满的世界范围（镜头不能看出它的边）
func _bg_rect() -> Rect2:
	var bg: Texture2D = null
	if sim.paths.size() > 1:
		var m: BattleMapDef = Content.lib.maps.get(sim.battle.map_id)
		var region := m.region if m != null else &"jizhou"
		bg = BeastArt.multi_route_background(sim.paths.size(), region)
	else:
		bg = BeastArt.map_background(sim.battle.map_id)
	if bg != null:
		return BeastArt.map_background_rect(bg)
	return Rect2(-300, -180, 2520, 1440)


## HUD 层在视口里的范围（就是安全区，宽屏时居中最宽 1920）
func _hud_rect(vp: Vector2) -> Rect2:
	return Rect2(Vector2(_hud.offset_left, _hud.offset_top),
		vp + Vector2(_hud.offset_right - _hud.offset_left, _hud.offset_bottom - _hud.offset_top))


func _content_boxes() -> Array[Rect2]:
	var out: Array[Rect2] = []
	for road in sim.paths:
		var last := road.points[0]
		out.append(Rect2(last + PATH_BOX.position, PATH_BOX.size).grow(28 if sim.paths.size() > 1 else 0))
		for p in road.points:
			if p.distance_to(last) >= 50.0:
				out.append(Rect2(p + PATH_BOX.position, PATH_BOX.size))
				last = p
	for sp in sim.battle.slots:
		out.append(Rect2(sp + SLOT_BOX.position, SLOT_BOX.size))
	var ding := sim.path.points[-1]
	out.append(Rect2(ding + DING_BOX.position, DING_BOX.size))
	return out


## 当前排法下各个界面元素在视口里占的框。控件刚换过父节点、还没排版，所以按最小尺寸和锚定的角自己算。
func _hud_obstacles(hud: Rect2) -> Array[Rect2]:
	var out: Array[Rect2] = []
	var m := Vector2(HUD_MARGIN, HUD_MARGIN)
	var add := func(c: Control, corner: Vector2) -> void:
		if c == null or not c.visible:
			return
		var sz := c.get_combined_minimum_size()
		# corner：(0,0) 左上、(1,0) 右上、(0.5,0) 顶部居中、(0,1) 左下
		var pos := hud.position + Vector2(
			m.x if corner.x == 0.0 else (hud.size.x - m.x - sz.x if corner.x == 1.0 else (hud.size.x - sz.x) / 2.0),
			m.y if corner.y == 0.0 else hud.size.y - m.y - sz.y)
		out.append(Rect2(pos, sz).grow(OBSTACLE_PAD))
	add.call(_res_chip, Vector2(0, 0))
	if _commands != null:
		add.call(_commands, Vector2(0, 1))
	add.call(_right_col, Vector2(1, 0))
	return out


func _search_fit(boxes: Array[Rect2], bb: Rect2, hud: Rect2, obstacles: Array[Rect2]) -> Dictionary:
	var z_max := minf(hud.size.x / bb.size.x, hud.size.y / bb.size.y)
	var fracs: Array[float] = [0.5, 0.25, 0.75, 0.0, 1.0]
	var z := z_max
	while z >= z_max * FIT_MIN_RATIO:
		var slack := hud.size - bb.size * z
		for fy in fracs:
			for fx in fracs:
				var tl := hud.position + Vector2(slack.x * fx, slack.y * fy)
				if _fits(boxes, bb, z, tl, obstacles):
					return {"z": z, "tl": tl}
		z *= FIT_STEP
	return {}


func _fits(boxes: Array[Rect2], bb: Rect2, z: float, tl: Vector2, obstacles: Array[Rect2]) -> bool:
	for r in boxes:
		var sr := Rect2((r.position - bb.position) * z + tl, r.size * z)
		for o in obstacles:
			if sr.intersects(o):
				return false
	return true


## 退回老办法：整条顶栏或整列侧栏都让出来，内容居中放在剩下的区域里。
func _rail_fit(bb: Rect2, hud: Rect2, side: bool) -> Dictionary:
	var area := hud.grow_individual(-RAIL_WIDTH - HUD_MARGIN, 0, -RAIL_WIDTH - HUD_MARGIN, 0) if side \
		else hud.grow_side(SIDE_TOP, -TOP_BAR)
	var z := minf(area.size.x / bb.size.x, area.size.y / bb.size.y)
	return {"z": z, "tl": area.get_center() - bb.size * z / 2.0}


## 暂停 / 倍速和波次条两种排法都在右上一列；顶栏、侧栏只差在小条是横着排（矮而宽）还是竖着排（窄而高）。
func _apply_layout() -> void:
	var side := _side_layout
	var rail := Vector2(RAIL_WIDTH, 0) if side else Vector2.ZERO
	_reparent_to(_ctl, _right_col)
	_reparent_to(_wave_chip, _right_col)
	_right_col.move_child(_ctl, 0)
	_wave_box.vertical = side
	_ctl.alignment = BoxContainer.ALIGNMENT_END
	_res_chip.custom_minimum_size = rail
	_status.custom_minimum_size = Vector2(168,280) if side else Vector2(472,73)
	_wave_chip.custom_minimum_size = rail
	_wave_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if side else TextServer.AUTOWRAP_OFF
	_wave_label.custom_minimum_size = Vector2(0, 76) if side else Vector2(310,76)
	_formation_chip.custom_minimum_size = rail
	_formation_label.custom_minimum_size = Vector2(RAIL_WIDTH - 28, 0) if side else Vector2.ZERO
	if _skill_button != null:
		_skill_button.custom_minimum_size = Vector2(0, 84)
	if _commands != null:
		_commands.custom_minimum_size.x = RAIL_WIDTH if side else 220
		_commands.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT, Control.PRESET_MODE_MINSIZE, HUD_MARGIN)
		_commands.grow_vertical = Control.GROW_DIRECTION_BEGIN
	# 先按新排法刷新文字（横排、竖排行数不同），再把小条缩回最小尺寸，免得留着另一种排法时的大小
	if sim != null:
		_refresh_hud()
	_shrink_hud()
	_shrink_hud.call_deferred()
	_place_title_card.call_deferred()


func _shrink_hud() -> void:
	for c: Control in [_res_chip, _wave_chip, _ctl, _right_col, _commands, _formation_chip]:
		if c != null:
			c.reset_size()
	# 右上一列、右下五行阵是从右边往左长的：缩小后重新贴回右边
	_right_col.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT, Control.PRESET_MODE_MINSIZE, HUD_MARGIN)
	_formation_chip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT, Control.PRESET_MODE_MINSIZE, HUD_MARGIN)


func _reparent_to(c: Control, parent: Control) -> void:
	if c.get_parent() != parent:
		c.get_parent().remove_child(c)
		parent.add_child(c)


## 建造菜单：列出没上场的异兽，图在上、名字和灵气在下。
func _open_build_menu(slot: int) -> void:
	_build_slot = slot
	_build_buttons.clear()
	for child in _build_row.get_children():
		_build_row.remove_child(child)
		child.queue_free()
	for inst in sim.roster:
		if sim.is_deployed(inst.uid):
			continue
		var def := sim.beast_def(inst.beast_id)
		var b := Button.new()
		BattleArt.button(b,BattleArt.element_ink(def.element),true)
		b.custom_minimum_size = Vector2(124, 134)
		b.add_theme_font_size_override("font_size", 20)
		var art := BeastArt.beast_texture(inst.beast_id)
		if art != null:
			b.icon = art
			b.add_theme_constant_override("icon_max_width", 64)
			b.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
			b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.expand_icon = false
		var star := "" if inst.tier == 1 else "★%d" % inst.tier
		if sim.roster.find(inst) >= Game.run.roster.size():
			star += "·新"
		b.text = "%s%s\n灵气 %d" % [def.display_name, star, def.deploy_cost]
		_add_detail(b, _beast_detail.bind(inst))
		b.pressed.connect(_on_build_pressed.bind(inst.uid))
		if _hover_details:
			b.mouse_entered.connect(func() -> void:
				view.selected_uid = inst.uid
				view.hover_slot = slot)
			b.mouse_exited.connect(func() -> void: view.selected_uid = -1)
		_build_row.add_child(b)
		_build_buttons[inst.uid] = b
	if _build_buttons.is_empty():
		var l := _label(22, Color("59655f"))
		l.text = "阵容都已上场"
		l.custom_minimum_size = Vector2(0, 56)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_build_row.add_child(l)
	var limit := maxi(1, int((_hud.size.x - 64) / 156))
	var count := _build_row.get_child_count()
	_build_row.columns = count if count <= limit else mini(limit, ceili(count / 2.0))
	_build_panel.reset_size()


func _on_build_pressed(uid: int) -> void:
	if _consume_long_press():
		return
	if _build_slot >= 0:
		sim.queue_deploy(uid, _build_slot)
	_select_slot(-1)


## 把弹出菜单摆到鼎位上方（放不下就放下方），并夹在屏幕内。
func _place_popup(panel: Control, world_pos: Vector2) -> void:
	panel.reset_size()
	var size := panel.size
	panel.pivot_offset = size * 0.5
	var xf := get_viewport().get_canvas_transform()
	var gap := POPUP_GAP * xf.get_scale().y
	var p := xf * world_pos - _hud.global_position
	var area := _hud.size
	var x := p.x - size.x / 2.0
	var y := p.y - gap - size.y
	if y < (8.0 if _side_layout else TOP_BAR):
		y = p.y + gap
	panel.position = Vector2(clampf(x, 8.0, area.x - size.x - 8.0), clampf(y, 8.0, area.y - size.y - 8.0))


## 弹窗弹性显现：短促克制的缩放回弹与淡入，复用同一控件前会先停掉旧 Tween。
func _pop_panel(panel: Control, duration := 0.15) -> void:
	_kill_ui_tween(panel)
	panel.reset_size()
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2(0.88, 0.88)
	panel.modulate = Color(1.0, 1.0, 1.0, 0.0)
	var tw := panel.create_tween()
	tw.set_parallel(true)
	tw.tween_property(panel, "scale", Vector2.ONE, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate:a", 1.0, duration * 0.8).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_ui_tweens[panel] = tw


## HUD 小条反馈微动效：用于成阵、收服、漏怪或升级时的轻弹与短暂染色。
func _pulse_chip(panel: Control, tint: Color) -> void:
	if panel == null or not is_instance_valid(panel):
		return
	_kill_ui_tween(panel)
	panel.pivot_offset = panel.size * 0.5
	panel.scale = Vector2.ONE
	panel.modulate = tint
	var tw := panel.create_tween()
	tw.set_parallel(true)
	tw.tween_property(panel, "scale", Vector2(1.07, 1.07), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "scale", Vector2.ONE, 0.16).set_delay(0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(panel, "modulate", Color.WHITE, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_ui_tweens[panel] = tw


func _kill_ui_tween(panel: Control) -> void:
	var old: Variant = _ui_tweens.get(panel)
	if old is Tween and (old as Tween).is_valid():
		(old as Tween).kill()
	_ui_tweens.erase(panel)


func _beast_detail(inst: BeastInstance) -> String:
	var def := sim.beast_def(inst.beast_id)
	var lines: PackedStringArray = ["%s · %s" % [def.display_name, Elements.DISPLAY[def.element]],
		"伤害 %d · 每 %.1f 秒 · 射程 %d" % [def.damage, def.attack_interval_ticks / BattleSim.TICKS_PER_SECOND, int(def.attack_range)]]
	lines.append_array(_trait_lines(inst))
	for id in sim.inscriptions:
		if BattleSim.Styles.STYLES.has(id) and sim.style_matches(inst, id):
			lines.append("可触发 · " + sim.inscription_data(id)[0])
	return "\n".join(lines)


func _trait_lines(inst: BeastInstance) -> PackedStringArray:
	var lines: PackedStringArray = []
	var def := sim.beast_def(inst.beast_id)
	if def.guard_hp > 0:
		lines.append("镇守：生命 %d，同时挡 %d 只" % [def.guard_hp, def.block_count])
	for t in def.traits:
		lines.append(t.description)
	var learn := Learning.describe(Content.lib, inst)
	if learn != "":
		lines.append(learn)
	return lines


## 给控件挂上详情：触屏长按弹出（松手后保留，下次点按收起），鼠标悬停弹出。
func _add_detail(c: Control, text: Callable) -> void:
	c.gui_input.connect(_on_detail_input.bind(c, text))
	if _hover_details:
		c.mouse_entered.connect(func() -> void: _show_detail(c, text.call()))
		c.mouse_exited.connect(_hide_detail)


func _on_detail_input(event: InputEvent, c: Control, text: Callable) -> void:
	var mb := event as InputEventMouseButton
	if mb != null and mb.button_index == MOUSE_BUTTON_LEFT:
		if mb.pressed:
			_lp_control = c
			_lp_text = text
			_lp_start_ms = Time.get_ticks_msec()
			_lp_origin = mb.global_position
			_lp_fired = false
		elif _lp_control == c:
			_lp_control = null
		return
	var mm := event as InputEventMouseMotion
	if mm != null and _lp_control == c and mm.global_position.distance_to(_lp_origin) > LONG_PRESS_SLOP:
		_lp_control = null


func _check_long_press() -> void:
	if _lp_control == null or _lp_fired:
		return
	if not is_instance_valid(_lp_control):
		_lp_control = null
		return
	if Time.get_ticks_msec() - _lp_start_ms >= LONG_PRESS_MS:
		_lp_fired = true
		_show_detail(_lp_control, _lp_text.call())
		Input.vibrate_handheld(30)


## 长按刚触发时吞掉随后松手产生的点击。
func _consume_long_press() -> bool:
	if not _lp_fired:
		return false
	_lp_fired = false
	_lp_control = null
	return true


func _show_detail(anchor: Control, text: String) -> void:
	_detail_label.text = text
	var was_visible := _detail_panel.visible
	_detail_panel.visible = true
	_detail_panel.reset_size()
	var size := _detail_panel.get_combined_minimum_size()
	# 坐标换算到 HUD 层（安全区）内，放不下就往回夹
	var r := anchor.get_global_rect()
	r.position -= _hud.global_position
	var x := clampf(r.position.x, 8.0, _hud.size.x - size.x - 8.0)
	var y := r.position.y - size.y - 12.0
	if y < 8.0:
		y = r.end.y + 12.0
	_detail_panel.position = Vector2(x, clampf(y, 8.0, _hud.size.y - size.y - 8.0))
	if not was_visible:
		_kill_ui_tween(_detail_panel)
		_detail_panel.modulate.a = 0.0
		var tw := _detail_panel.create_tween()
		tw.tween_property(_detail_panel, "modulate:a", 1.0, 0.1).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		_ui_tweens[_detail_panel] = tw


func _hide_detail() -> void:
	_detail_panel.visible = false


func _input(event: InputEvent) -> void:
	# 任意一次新的按下都先收起上一条详情（长按会重新弹出）
	var mb := event as InputEventMouseButton
	if mb != null and mb.pressed and _detail_panel != null and _detail_panel.visible:
		_hide_detail()


func _start_guard_order() -> void:
	var slot := selected_slot
	_select_slot(-1)
	_tower_panel.hide()
	view.guard_slot = slot
	view.hover_slot = -1
	view.aim_position = get_global_mouse_position()
	_guard_cancel.show()


func _reset_guard() -> void:
	sim.queue_guard(selected_slot)
	_select_slot(-1)


func _select_slot(slot: int) -> void:
	view.guard_slot = -1
	_guard_cancel.hide()
	selected_slot = slot
	view.selected_slot = slot
	view.selected_uid = -1
	_hide_detail()
	if slot >= 0 and not sim.towers.has(slot):
		_open_build_menu(slot)
	else:
		_build_slot = -1


func _refresh_hud() -> void:
	if _hero_button != null:
		_hero_button.text = "点地移动 · 取消" if view.hero_selected else sim.keeper.display_name + " · 移动"
	_status.queue_redraw()
	_wave_chip.queue_redraw()
	# 按钮上写"点了会变成什么"容易误会，这里写当前倍速
	_speed_button.text = "%d 倍速" % int(clock.speed)
	_pause_button.text = "继续" if clock.paused else "暂停"
	if _skill_button != null:
		_skill_button.accessibility_name = sim.keeper.skill.display_name
		_skill_button.queue_redraw()
		_skill_button.disabled = not sim.skill_ready() and not _skill_aiming
	var parts: PackedStringArray = []
	for f in Content.lib.formation_list():
		if sim.active_formations.has(f.element):
			parts.append("%s阵·%s（%d）" % [Elements.DISPLAY[f.element], f.display_name, sim.active_formations[f.element]])
	for id in sim.inscriptions:
		if BattleSim.Styles.STYLES.has(id):
			var active := 0
			for tower: TowerUnit in sim.towers.values():
				if sim.style_matches(tower.instance, id):
					active += 1
			var suffix := "·专精" if BattleSim.Styles.MASTERY in sim.inscriptions else ""
			parts.append("%s%s ×%d" % [sim.inscription_data(id)[0], suffix, active])
	var form_text := ("\n" if _side_layout else "　").join(parts)
	_formation_label.text = form_text
	_formation_chip.visible = not parts.is_empty()
	if form_text != _prev_formation_text:
		_prev_formation_text = form_text
		if form_text != "":
			_pulse_chip.call_deferred(_formation_chip, Color(1.0, 0.95, 0.76, 1.0))
	_refresh_wave_panel()
	_refresh_popups()


func _refresh_wave_panel() -> void:
	var preview := sim.next_wave_preview()
	var gap := sim.wave_gap_remaining()
	var head := "第 %d/%d 波" % [sim.current_wave_number(), sim.wave_count()]
	if sim.battle.trial_enabled:
		var wave := sim.battle.waves[sim.current_wave_number() - 1]
		var tag: String = WaveDef.NAMES[wave.trait_id]
		if sim.current_wave_number() in sim.challenged:
			tag += "·引劫"
		if tag != "":
			head += " " + tag
	if sim.paths.size() > 1:
		var lanes := PackedStringArray()
		for lane in sim.battle.entrance_ids(sim.current_wave_number()-1):
			lanes.append(sim.battle.entrance_name(lane))
		head += ("\n" if _side_layout else " · ") + "".join(lanes) + "路"
	var sep := "\n" if _side_layout else " · "
	if preview.is_empty():
		_wave_label.text = head + ("\n" if sim.paths.size() > 1 else sep) + "最后一波，守住！"
		_call_button.visible = false
		return
	var names: PackedStringArray = []
	for id: StringName in preview:
		var def := sim.beast_def(id)
		names.append("%s×%d" % [def.display_name if def else String(id), preview[id]])
	# 敌人种类多时只列前两种，免得波次条把顶部撑满
	var who := ("\n" if _side_layout else "、").join(names.slice(0, 2)) + ("等" if names.size() > 2 else "")
	if gap > 0:
		_wave_label.text = "%s%s%.0f 秒后\n%s" % [head, sep, ceilf(gap / BattleSim.TICKS_PER_SECOND), who]
		_call_button.visible = true
		var bonus := sim.early_call_bonus()
		_call_button.text = "提前召唤 +%d" % bonus if bonus > 0 else "立即召唤"
	else:
		_wave_label.text = ("%s\n来袭：\n%s" if _side_layout else "%s\n%s 来袭") % [head, who]
		_call_button.visible = false


func _refresh_popups() -> void:
	if selected_slot < 0:
		_tower_panel.visible = false
		_build_panel.visible = false
		_build_panel_shown_slot = -1
		_tower_panel_shown_slot = -1
		return
	var slot_pos := sim.battle.slots[selected_slot]
	if not sim.towers.has(selected_slot):
		# 建造菜单：刚部署成功（异兽上了鼎位）时这里会切到升级菜单，所以先关掉
		if _build_slot != selected_slot:
			_select_slot(-1)
			return
		_tower_panel.visible = false
		_tower_panel_shown_slot = -1
		_build_panel.visible = true
		for uid: int in _build_buttons:
			var inst := sim.instance_by_uid(uid)
			var b: Button = _build_buttons[uid]
			b.disabled = inst == null or sim.is_deployed(uid) or sim.spirit < sim.beast_def(inst.beast_id).deploy_cost
		_place_popup(_build_panel, slot_pos)
		if _build_panel_shown_slot != selected_slot:
			_build_panel_shown_slot = selected_slot
			_pop_panel(_build_panel)
		return
	if _build_slot == selected_slot:
		# 刚从建造菜单部署上去：收起菜单，不自动弹升级
		_select_slot(-1)
		return
	_build_panel.visible = false
	_build_panel_shown_slot = -1
	var t: TowerUnit = sim.towers[selected_slot]
	_guard_row.visible = t.is_guard
	_guard_button.disabled = not t.guard_active
	_guard_button.text = "调整驻守" if t.guard_active else "无可守路段"
	_guard_reset.disabled = t.lane_blocks == t.auto_blocks
	_tower_panel.visible = true
	_tower_title.text = "%s · %s · %d 级" % [Elements.DISPLAY[t.def.element],t.def.display_name,t.level]
	_tower_title.add_theme_color_override("font_color",BattleArt.element_ink(t.def.element))
	if t.branch != &"":
		_tower_title.text += " · " + TowerUnit.BRANCHES[t.branch][0]
	_tower_info.text = "伤害 %d · 射程 %d" % [
		int(sim.tower_damage(t)), int(sim.tower_range(t))]
	if t.guard_active:
		_tower_info.text += "\n换位会放开已拦截的敌人" if not t.blocked.is_empty() else "\n点击高亮路段设置驻守点"
	var cost := sim.upgrade_cost(selected_slot)
	if cost < 0:
		_upgrade_button.text = "已满级"
		_upgrade_button.disabled = true
	else:
		_upgrade_button.text = ("进化 %d" if t.level == 2 else "升级 %d") % cost
		_upgrade_button.disabled = sim.spirit < cost
	_recall_button.text = "收回 +%d" % sim.recall_refund(selected_slot)
	_place_popup(_tower_panel, slot_pos)
	if _tower_panel_shown_slot != selected_slot:
		_tower_panel_shown_slot = selected_slot
		_pop_panel(_tower_panel)


func _selected_tower_detail() -> String:
	if selected_slot < 0 or not sim.towers.has(selected_slot):
		return ""
	var t: TowerUnit = sim.towers[selected_slot]
	var lines: PackedStringArray = ["%s · %s · Lv.%d" % [t.def.display_name, Elements.DISPLAY[t.def.element], t.level]]
	lines.append_array(_trait_lines(t.instance))
	if t.is_guard:
		lines[1] = "镇守：生命 %d，同时挡 %d 只" % [int(t.guard_hp_max), t.block_capacity()]
	if t.branch != &"":
		lines.append("%s · %s" % TowerUnit.BRANCHES[t.branch])
	for id in sim.inscriptions:
		if BattleSim.Styles.STYLES.has(id) and sim.style_matches(t.instance, id):
			var data := sim.inscription_data(id)
			lines.append("%s · 每 %d 次命中%s" % [data[0], sim.style_interval(t, id), data[1]])
	return "\n".join(lines)


func _show_result() -> void:
	_finished = true
	var won := sim.outcome == BattleSim.Outcome.WON
	_result_label.text = "守鼎成功" if won else "铜鼎已破"
	_result_label.add_theme_color_override("font_color",BattleArt.JADE if won else BattleArt.RED)
	_result_details.text = "铜鼎 %d/%d　·　捕获 %d　·　战中贝币 %d" % [maxi(sim.ding_hp,0),sim.ding_max,sim.captured_beasts.size(),sim.shells_earned]
	if won and not sim.challenged.is_empty():
		_result_details.text += "\n其中引劫奖励 %d 贝币" % (sim.challenged.size() * BattleSim.TRIAL_REWARD)
	_result_panel.visible = true
	_pop_panel.call_deferred(_result_panel, 0.22)
	_select_slot(-1)
	Sfx.play("victory" if won else "defeat")
	Game.finish_battle(sim)


func _toggle_hero() -> void:
	_select_slot(-1)
	_set_aiming(false)
	view.hero_selected = not view.hero_selected
	view.hover_slot = -1


func _on_skill_pressed() -> void:
	view.hero_selected = false
	if view.guard_slot >= 0:
		_select_slot(-1)
	if _consume_long_press():
		return
	if sim.keeper.skill.op == &"smite_strongest":
		sim.queue_skill(Vector2.ZERO)
		return
	_set_aiming(not _skill_aiming)


func _on_call_pressed() -> void:
	sim.queue_call_wave()


func _on_upgrade_pressed() -> void:
	if _dialog != null or not sim.towers.has(selected_slot):
		return
	var tower: TowerUnit = sim.towers[selected_slot]
	if tower.level == 1:
		sim.queue_upgrade(selected_slot)
	elif tower.level == 2:
		var box := _choice_box("%s · 三级进化" % tower.def.display_name)
		_note(box, "消耗 %d 灵气　收回异兽后进化失效" % sim.upgrade_cost(selected_slot))
		for branch in tower.branch_options():
			_option(box, "%s　%s" % TowerUnit.BRANCHES[branch], _evolve.bind(selected_slot, branch))
		box.add_child(_button("暂不进化", _close_dialog))


func _on_recall_pressed() -> void:
	if selected_slot >= 0:
		sim.queue_recall(selected_slot)
		_select_slot(-1)


func _set_aiming(on: bool) -> void:
	_skill_aiming = on
	view.skill_aim = on
	view.aim_position = get_global_mouse_position()


func _toggle_pause() -> void:
	clock.paused = not clock.paused


func _toggle_speed() -> void:
	clock.speed = 2.0 if clock.speed < 2.0 else 1.0
	Game.profile.sim_speed = clock.speed


func _leave() -> void:
	Game.after_battle()


func _label(size: int, color: Color) -> Label:
	var l := Label.new()
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


func _button(text: String, callback: Callable) -> Button:
	var b := Button.new()
	BattleArt.button(b)
	b.text = text
	b.custom_minimum_size = Vector2(120, 56)
	b.pressed.connect(callback)
	return b


func _choice_box(heading: String) -> VBoxContainer:
	_hide_detail()
	_hud.hide()
	_dialog = CanvasLayer.new()
	_dialog.layer = 8
	add_child(_dialog)
	var shade := ColorRect.new()
	shade.color = Color("101d22bb")
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dialog.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.add_child(center)
	var panel := _chip(true)
	panel.theme = get_tree().root.theme
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)
	var title := _label(37, BattleArt.INK)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.text = heading
	box.add_child(title)
	return box


func _note(box: VBoxContainer, text: String) -> void:
	var label := _label(24, Color("254641"))
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.text = text
	box.add_child(label)


func _option(box: VBoxContainer, text: String, action: Callable) -> void:
	var choice := _button(text, action)
	BattleArt.button(choice,BattleArt.JADE,true)
	choice.custom_minimum_size = Vector2(820, 88)
	choice.add_theme_font_size_override("font_size", 25)
	box.add_child(choice)


func _evolve(slot: int, branch: StringName) -> void:
	sim.queue_upgrade(slot, branch)
	_close_dialog()


func _show_capture(enemy: EnemyUnit) -> void:
	var box := _choice_box("捕获 · " + enemy.def.display_name)
	_note(box, "消耗 1 张镇鼎符　两种选择都会记入图鉴")
	var keep := "战后加入阵容" if sim.roster.size() < Game.run.roster_cap else "阵容已满，仅本场可用"
	_option(box, "收服　可立即部署（%d 灵气），%s" % [enemy.def.deploy_cost, keep], _capture.bind(enemy.id, false))
	_option(box, "炼化　立即获得 %d 灵气，不加入阵容" % BattleSim.REFINE_SPIRIT, _capture.bind(enemy.id, true))
	box.add_child(_button("放弃捕获", _close_dialog))


func _capture(enemy_id: int, refine: bool) -> void:
	_select_slot(-1)
	sim.queue_capture(enemy_id, refine)
	_close_dialog()


func _show_trial() -> void:
	var box := _choice_box("第 %d 波 · 选一道鼎铭" % sim.current_wave_number())
	var warning := _label(25, Color("863d20"))
	warning.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var number := sim.current_wave_number()
	warning.text = sim.battle.waves[number - 1].description()
	if sim.paths.size() == 4:
		warning.text = ("东西两路　" if number == 3 else "四路齐攻　") + warning.text
	if number == 5 and Game.pending_node_id >= 0 and Game.run.map.nodes[Game.pending_node_id].phantom:
		warning.text += "　首领幻影来袭，漏过即败"
	if number < sim.wave_count():
		var upcoming := sim.battle.waves[number].description()
		if upcoming.is_empty() and sim.battle.kind == BattleDef.Kind.BOSS:
			upcoming = "首领登场，漏过即败"
		if not upcoming.is_empty():
			warning.text += "　下波 · " + upcoming
	box.add_child(warning)
	var risk := Button.new()
	BattleArt.button(risk,BattleArt.RED,true)
	risk.custom_minimum_size.y = 64
	risk.text = "引劫未开启　·　敌人生命 +60%%，守住多得 %d 贝币" % BattleSim.TRIAL_REWARD
	risk.toggle_mode = true
	risk.toggled.connect(func(on: bool):
		risk.text = ("引劫已开启" if on else "引劫未开启") + "　·　敌人生命 +60%%，守住多得 %d 贝币" % BattleSim.TRIAL_REWARD)
	box.add_child(risk)
	var hint := _label(22, BattleArt.INK)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.text = "点选下方鼎铭继续战斗，效果仅限本场。"
	if not sim.inscriptions.is_empty():
		hint.text += "　已选 · " + sim.inscription_data(sim.inscriptions[0])[0]
	box.add_child(hint)
	_note(box, "自身或习得五行匹配时，每 5 次命中触发。成阵、三级、专精各减 1 次。")
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",16)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	for id: StringName in sim.trial_offers():
		_trial_card(row,id,risk)


func _trial_card(row: HBoxContainer, id: StringName, risk: Button) -> void:
	var data := sim.inscription_data(id)
	var element := sim.inscriptions[0] if id == BattleSim.Styles.MASTERY else id
	var tint: Color = Elements.COLORS.get(element,BattleArt.JADE)
	if element == Elements.JIN:
		tint = Color("76623e")
	elif element == Elements.TU:
		tint = Color("926220")
	var card := _button("",_pick_trial.bind(id,risk))
	BattleArt.button(card,tint,true)
	card.add_theme_stylebox_override("pressed",card.get_theme_stylebox("hover"))
	card.custom_minimum_size = Vector2(322,284)
	card.accessibility_name = "%s · %s" % data
	row.add_child(card)
	var stack := VBoxContainer.new()
	stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT,Control.PRESET_MODE_MINSIZE,14)
	stack.add_theme_constant_override("separation",6)
	stack.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(stack)
	var badge := Control.new()
	badge.custom_minimum_size.y = 88
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var glyph: String = Elements.DISPLAY.get(element,String(data[0]).left(1))
	badge.draw.connect(BattleArt.badge.bind(badge,glyph,tint))
	stack.add_child(badge)
	var names := PackedStringArray()
	for inst in sim.roster:
		if BattleSim.Styles.STYLES.has(element) and sim.style_matches(inst,element):
			var beast_name := sim.beast_def(inst.beast_id).display_name
			if beast_name not in names:
				names.append(beast_name)
	var note := "全体异兽" if id != &"spirit" else "立即生效"
	if not names.is_empty():
		note = "适用 · " + "、".join(names.slice(0,3)) + ("等" if names.size()>3 else "")
	for i in 3:
		var line := _label([28,22,19][i],BattleArt.INK if i == 1 else tint)
		line.text = [data[0],data[1],note][i]
		line.mouse_filter = Control.MOUSE_FILTER_IGNORE
		line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		line.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		line.custom_minimum_size.y = 68 if i == 1 else 32
		stack.add_child(line)


func _pick_trial(id: StringName, risk: Button) -> void:
	if _dialog == null or not sim.choose_trial(id, risk.button_pressed):
		return
	_close_dialog()


func _close_dialog() -> void:
	_dialog.hide()
	_dialog.queue_free()
	_dialog = null
	_hud.show()
	_refresh_hud()
