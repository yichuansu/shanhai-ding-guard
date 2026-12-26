class_name BattleView
extends Node2D
## 战场绘制：只读 BattleSim，在两拍之间插值。不修改模拟状态。
## 三层：本节点 _draw 画地面（宣纸地图、青铜鼎、青石鼎位高亮、镇守古符连线、涉水波纹）；
## _units 放异兽精灵（BeastSprite，按 y 排序）；_overlay 画古籍配色血条、五行飞弹、水墨晕染、收服金符与跳字。
## 打击反馈靠 sim.events 驱动。

const PAPER := Color("efe9dc")
const PATH_COLOR := Color("cdbd96")
const SLOT_COLOR := Color("8a7f6a")
const DING_COLOR := Color("6d5a3a")
const CAPTURE_COLOR := Color("d49a1a")
const TEXT_DARK := Color("1c2421")
const CRIT_COLOR := Color("f5b027")
const SPIRIT_COLOR := Color("247864")
const HP_OK := Color("3b7a57")
const HP_LOW := Color("c44731")
const HP_CAPTURABLE := Color("d99b1e")
const FLASH_FRAMES := 6
const RECOIL_TICKS := 2.0
const FONT: Font = preload("res://assets/fonts/NotoSansSC-Subset.ttf")

var sim: BattleSim
var clock: SimClock
var selected_uid := -1
## 选中的已部署鼎位（显示射程和升级面板）。
var selected_slot := -1
## 鼠标悬停的鼎位（选了阵容异兽时预览射程）。
var hover_slot := -1
## 技能瞄准中：跟随鼠标画范围圈。
var hero_selected := false
var guard_slot := -1
var skill_aim := false
var aim_position := Vector2.ZERO

var _flashes: Dictionary = {}
## 飘字：{text, position, color, size, life, max_life, rise, drift_x}
var _popups: Array[Dictionary] = []
## 水墨击杀晕染：{position, color, life, max_life, radius, seed}
var _bursts: Array[Dictionary] = []
## 命中金石火花：{position, color, life, max_life, crit, seed}
var _sparks: Array[Dictionary] = []
## 技能扩散圈：{position, radius, life}
var _rings: Array[Dictionary] = []
## 收服金符流光：{from, ctrl, life, max_life, color}
var _captures: Array[Dictionary] = []
## 毒涎飞线：{from, to, life, max_life}
var _venoms: Array[Dictionary] = []
var _ding_flash := 0.0
var _time := 0.0

var _units := Node2D.new()
var _overlay := Node2D.new()
## enemy_id -> BeastSprite；slot -> BeastSprite
var _enemy_sprites: Dictionary = {}
var _tower_sprites: Dictionary = {}
var _pool: Array[BeastSprite] = []
var _killed: Dictionary = {}


func _ready() -> void:
	_units.y_sort_enabled = true
	add_child(_units)
	add_child(_overlay)
	_overlay.draw.connect(_draw_overlay)


func on_events(events: Array[Dictionary]) -> void:
	for ev in events:
		match ev["type"]:
			"hit":
				_flashes[ev["enemy_id"]] = FLASH_FRAMES
				var hs: BeastSprite = _enemy_sprites.get(ev["enemy_id"])
				if hs != null:
					hs.hit()
				var is_crit := bool(ev.get("crit", false))
				var hit_pos: Vector2 = ev["position"] + Vector2(0, -36)
				_sparks.append({
					"position": hit_pos,
					"color": CRIT_COLOR if is_crit else Color("f2ead8"),
					"life": 0.24 if is_crit else 0.16,
					"max_life": 0.24 if is_crit else 0.16,
					"crit": is_crit,
					"seed": randf() * TAU,
				})
				var dmg := int(round(float(ev["damage"])))
				if is_crit:
					_popup("%d!" % dmg, ev["position"] + Vector2(randf_range(-16, 16), -48), CRIT_COLOR, 38, 0.85, 68.0, randf_range(-18, 18))
				elif dmg >= 1:
					_popup(str(dmg), ev["position"] + Vector2(randf_range(-20, 20), -34), Color("faf4e6"), 24, 0.55, 46.0, randf_range(-14, 14))
			"style":
				var element: StringName = ev.element
				var color: Color = Elements.COLORS[element]
				var label: String = BattleSim.Styles.STYLES[element][0]
				if element == Elements.MU:
					label += " +2 灵"
				_popup(label, ev.position + Vector2(0, -78), color, 27, 0.85, 52.0)
				_rings.append({"position": ev.position, "radius": BattleSim.Styles.RADIUS if element in [Elements.HUO, Elements.SHUI, Elements.TU] else 50.0,
					"color": color, "life": 0.55, "arcs": ev.arcs})
			"fired":
				var fs: BeastSprite = _tower_sprites.get(ev["slot"])
				var ft: TowerUnit = sim.towers.get(ev["slot"])
				if fs != null and ft != null:
					for p in sim.projectiles:
						if p.id == ev["projectile_id"]:
							fs.attack(p.aim - ft.position)
			"killed":
				_killed[ev["enemy_id"]] = true
				var col: Color = Elements.COLORS.get(ev.get("element", &"none"), Color("4a5450"))
				var big := int(ev.get("rarity", 0)) >= BeastDef.Rarity.COMMON
				_bursts.append({
					"position": ev["position"] + Vector2(0, -28),
					"color": col,
					"life": 0.55 if big else 0.42,
					"max_life": 0.55 if big else 0.42,
					"radius": 76.0 if big else 48.0,
					"seed": randf() * TAU,
				})
				if int(ev.get("spirit", 0)) > 0:
					_popup("+%d 灵" % int(ev["spirit"]), ev["position"] + Vector2(randf_range(-26, 26), -6), SPIRIT_COLOR, 21, 0.75, 36.0, randf_range(-16, 16))
			"captured":
				var ding_pos := sim.path.points[sim.path.points.size() - 1]
				var from: Vector2 = ev["position"] + Vector2(0, -40)
				var mid := from.lerp(ding_pos, 0.5) + Vector2(0, -180.0)
				_captures.append({"from": from, "ctrl": mid, "life": 0.9, "max_life": 0.9, "color": CAPTURE_COLOR})
				var result := "炼化 +%d 灵气" % BattleSim.REFINE_SPIRIT if ev.get("refined", false) else "收服 · 可部署"
				_popup(result, ev["position"] + Vector2(0, -64), CAPTURE_COLOR, 42, 1.25, 62.0, 0.0)
			"leaked":
				_ding_flash = 0.55
				_popup("-%d" % int(ev["damage"]), ev["position"] + Vector2(0, -76), Color("c43b2b"), 46, 1.0, 52.0, 0.0)
			"skill":
				_rings.append({"position": ev["position"], "radius": maxf(float(ev["radius"]), 80.0), "life": 0.55})
			"upgraded":
				var t: TowerUnit = sim.towers.get(ev["slot"])
				if t != null:
					_rings.append({"position": t.position, "radius": 84.0, "life": 0.45})
					var level_text := "Lv.%d" % int(ev["level"])
					if t.branch != &"":
						level_text += " · " + TowerUnit.BRANCHES[t.branch][0]
					_popup(level_text, t.position + Vector2(0, -64), CAPTURE_COLOR, 34, 1.0, 50.0, 0.0)
			"wave_called":
				if int(ev["bonus"]) > 0:
					_popup("提前召唤 +%d 灵" % int(ev["bonus"]), sim.path.points[0] + Vector2(-60, 60), SPIRIT_COLOR, 28, 1.3, 40.0, 0.0)
			"towers_stunned":
				for slot: int in ev["slots"]:
					var st: TowerUnit = sim.towers.get(slot)
					if st != null:
						_venoms.append({"from": ev["position"] + Vector2(0, -60), "to": st.position + Vector2(0, -30), "life": 0.55, "max_life": 0.55})
						_popup("毒涎！", st.position + Vector2(0, -64), Color("7b2c8f"), 30, 1.0, 42.0, 0.0)
			"spirit_drained":
				if int(ev["amount"]) > 0:
					_popup("大疫！灵气 -%d" % int(ev["amount"]), ev["position"] + Vector2(0, -96), Color("7b2c8f"), 34, 1.2, 50.0, 0.0)
					_rings.append({"position": ev["position"], "radius": 200.0, "life": 0.55})
			"summoned":
				_popup("九首！召出 %d 只" % int(ev["count"]), ev["position"] + Vector2(0, -86), Color("c43b2b"), 38, 1.4, 52.0, 0.0)
				_bursts.append({"position": ev["position"] + Vector2(0, -40), "color": Color("6b267d"), "life": 0.65, "max_life": 0.65, "radius": 124.0, "seed": randf() * TAU})
			"guard_broken":
				var g: TowerUnit = sim.towers.get(ev["slot"])
				if g != null:
					_popup("溃！", g.position + Vector2(0, -64), Color("c43b2b"), 34, 1.0, 40.0, 0.0)


func _popup(text: String, pos: Vector2, color: Color, size: int, life: float, rise: float, drift_x: float = 0.0) -> void:
	_popups.append({"text": text, "position": pos, "color": color, "size": size, "life": life, "max_life": life, "rise": rise, "drift_x": drift_x})


func _process(delta: float) -> void:
	_time += delta
	for id: int in _flashes.keys():
		_flashes[id] -= 1
		if _flashes[id] <= 0:
			_flashes.erase(id)
	for list: Array in [_popups, _bursts, _sparks, _rings, _captures, _venoms]:
		for item: Dictionary in list:
			item["life"] -= delta
	_popups = _popups.filter(func(p: Dictionary) -> bool: return p["life"] > 0.0)
	_bursts = _bursts.filter(func(b: Dictionary) -> bool: return b["life"] > 0.0)
	_sparks = _sparks.filter(func(s: Dictionary) -> bool: return s["life"] > 0.0)
	_rings = _rings.filter(func(r: Dictionary) -> bool: return r["life"] > 0.0)
	_captures = _captures.filter(func(c: Dictionary) -> bool: return c["life"] > 0.0)
	_venoms = _venoms.filter(func(v: Dictionary) -> bool: return v["life"] > 0.0)
	_ding_flash = maxf(_ding_flash - delta, 0.0)
	if sim != null:
		_sync_sprites(clock.alpha() if clock != null else 1.0)
	queue_redraw()
	_overlay.queue_redraw()


func _sync_sprites(a: float) -> void:
	var seen := {}
	for e in sim.enemies:
		if not e.alive:
			continue
		var tex := BeastArt.beast_texture(e.def.id)
		if tex == null:
			continue
		var s: BeastSprite = _enemy_sprites.get(e.id)
		if s == null:
			s = _take_sprite()
			s.setup(tex, BeastArt.display_height(e.def))
			_enemy_sprites[e.id] = s
		var pos := sim.paths[e.lane].position_at(lerpf(e.prev_distance, e.distance, a))
		var dx := pos.x - s.position.x
		if absf(dx) > 0.3 and s.position != Vector2.ZERO:
			s.facing = signf(dx)
		s.position = pos
		s.moving = e.frozen_ticks <= 0 and e.blocked_by < 0
		s.set_tint(BeastSprite.TINT_FROZEN if e.frozen_ticks > 0 else Color(1, 1, 1, 0))
		seen[e.id] = true
	for id: int in _enemy_sprites.keys():
		if seen.has(id):
			continue
		var s: BeastSprite = _enemy_sprites[id]
		_enemy_sprites.erase(id)
		if _killed.has(id):
			s.die()
			s.finished_dying.connect(_release.bind(s), CONNECT_ONE_SHOT)
		else:
			_release(s)
		_killed.erase(id)
	var slots := {}
	for t: TowerUnit in sim.towers.values():
		var tex := BeastArt.beast_texture(t.def.id)
		if tex == null:
			continue
		var s: BeastSprite = _tower_sprites.get(t.slot)
		if s == null or s.get_meta("uid", -1) != t.instance.uid:
			if s != null:
				_release(s)
			s = _take_sprite()
			s.setup(tex, BeastArt.HEIGHT_BY_RARITY[BeastDef.Rarity.COMMON])
			s.set_meta("uid", t.instance.uid)
			_tower_sprites[t.slot] = s
		s.position = t.position + Vector2(0, 30)
		s.set_level(t.level)
		s.set_tint(BeastSprite.TINT_STUNNED if t.stunned_ticks > 0 else Color(1, 1, 1, 0))
		var nearest := _nearest_enemy(t.position)
		if nearest != Vector2.INF and absf(nearest.x - t.position.x) > 8.0:
			s.facing = signf(nearest.x - t.position.x)
		slots[t.slot] = true
	for slot: int in _tower_sprites.keys():
		if not slots.has(slot):
			_release(_tower_sprites[slot])
			_tower_sprites.erase(slot)


func _nearest_enemy(from: Vector2) -> Vector2:
	var best := Vector2.INF
	var best_d := INF
	for e in sim.enemies:
		if not e.alive:
			continue
		var p := sim.enemy_position(e)
		var d := p.distance_squared_to(from)
		if d < best_d:
			best_d = d
			best = p
	return best


func _take_sprite() -> BeastSprite:
	var s: BeastSprite = _pool.pop_back() if not _pool.is_empty() else null
	if s == null:
		s = BeastSprite.new()
		_units.add_child(s)
	s.reset()
	return s


func _release(s: BeastSprite) -> void:
	s.visible = false
	s.position = Vector2.ZERO
	s.remove_meta("uid") if s.has_meta("uid") else null
	_pool.append(s)


func _draw() -> void:
	if sim == null:
		return
	var a := clock.alpha() if clock != null else 1.0
	var now := float(sim.tick) + a
	var bg := BeastArt.map_background(sim.battle.map_id)
	draw_rect(Rect2(Vector2(-1200, -800), Vector2(4800, 2700)), PAPER)
	if sim.paths.size() > 1:
		_draw_routes()
	elif bg != null:
		var rect := BeastArt.map_background_rect(bg)
		if sim.battle.mirrored:
			draw_set_transform(Vector2(rect.size.x - 2.0 * BeastArt.MAP_BLEED.x, 0), 0.0, Vector2(-1, 1))
		draw_texture_rect(bg, rect, false)
		draw_set_transform(Vector2.ZERO)
	else:
		draw_polyline(sim.path.points, PATH_COLOR, 56.0, true)
	_draw_ding()
	_draw_slots()
	_draw_hero_order()
	_draw_guard_links()
	_draw_tower_bodies(now)
	_draw_enemy_bodies(a)


## 叠在单位精灵上面的一层：塔的等级与状态、敌人血条与圈、五行飞弹、水墨特效、跳字。
func _draw_overlay() -> void:
	if sim == null:
		return
	var a := clock.alpha() if clock != null else 1.0
	_draw_tower_marks()
	_draw_enemy_marks(a)
	_draw_projectiles(a)
	_draw_hero(a)
	_draw_effects()


func _draw_projectiles(a: float) -> void:
	var o := _overlay
	for p in sim.projectiles:
		var col: Color = Elements.COLORS.get(p.element, Color("5a6460"))
		var pos := p.prev_position.lerp(p.position, a)
		var dir := (p.position - p.prev_position)
		var fwd := dir.normalized() if dir.length() > 0.1 else Vector2.RIGHT
		var perp := Vector2(-fwd.y, fwd.x)
		var scale := 1.35 if p.crit else 1.0
		var main_col := CRIT_COLOR if p.crit else col

		# 柔和墨色/五行拖尾
		var tail_len := 28.0 * scale
		o.draw_line(pos - fwd * tail_len, pos, Color(main_col, 0.25), 7.5 * scale, true)
		o.draw_line(pos - fwd * (tail_len * 0.65), pos, Color(main_col, 0.65), 4.0 * scale, true)

		# 按五行差异化绘形：火流焰、水墨滴、木青叶、金锐矢、土方印
		match p.element:
			&"huo":
				var pts := PackedVector2Array([
					pos + fwd * (11.0 * scale),
					pos - fwd * (4.0 * scale) + perp * (6.5 * scale),
					pos - fwd * (12.0 * scale),
					pos - fwd * (4.0 * scale) - perp * (6.5 * scale),
				])
				o.draw_colored_polygon(pts, main_col)
				o.draw_circle(pos + fwd * (2.0 * scale), 4.2 * scale, Color("fff3cc"))
			&"mu":
				var pts := PackedVector2Array([
					pos + fwd * (12.0 * scale),
					pos + perp * (5.5 * scale),
					pos - fwd * (10.0 * scale),
					pos - perp * (5.5 * scale),
				])
				o.draw_colored_polygon(pts, main_col)
				o.draw_polyline(pts, Color("1c2421", 0.7), 1.8, true)
			&"jin":
				var pts := PackedVector2Array([
					pos + fwd * (14.0 * scale),
					pos - fwd * (5.0 * scale) + perp * (4.5 * scale),
					pos - fwd * (2.0 * scale),
					pos - fwd * (5.0 * scale) - perp * (4.5 * scale),
				])
				o.draw_colored_polygon(pts, Color("f4f1e6") if not p.crit else CRIT_COLOR)
				o.draw_polyline(pts, Color("1c2421", 0.85), 2.0, true)
			&"tu":
				var r := 7.0 * scale
				var pts := PackedVector2Array([
					pos + fwd * r + perp * r * 0.75,
					pos - fwd * r + perp * r * 0.75,
					pos - fwd * r - perp * r * 0.75,
					pos + fwd * r - perp * r * 0.75,
				])
				o.draw_colored_polygon(pts, main_col)
				o.draw_polyline(pts, Color("1c2421", 0.8), 2.0, true)
			_:
				# 水属或无属：墨青水滴
				o.draw_circle(pos, 7.2 * scale, Color("1c2421", 0.85))
				o.draw_circle(pos, 5.6 * scale, main_col.lightened(0.18))
				o.draw_circle(pos + fwd * (1.5 * scale) - perp * (1.2 * scale), 2.2 * scale, Color("e8f2f5", 0.85))


func _draw_ding() -> void:
	var ding_pos := sim.path.points[sim.path.points.size() - 1]
	var tex := BeastArt.prop_texture("ding")
	var hp_ratio := clampf(float(sim.ding_hp) / maxf(float(sim.ding_max), 1.0), 0.0, 1.0)
	# 铜鼎底座淡青铜护印光晕（低血量转为朱砂警示脉冲）
	var aura_col := Color("9c6a27") if hp_ratio > 0.35 else Color("c43b2b")
	var pulse := 0.5 + 0.5 * sin(_time * (2.2 if hp_ratio > 0.35 else 6.0))
	draw_set_transform(ding_pos + Vector2(0, 44), 0.0, Vector2(1.0, 0.38))
	draw_circle(Vector2.ZERO, 86.0, Color(aura_col, 0.12 + 0.06 * pulse))
	draw_arc(Vector2.ZERO, 76.0, 0.0, TAU, 48, Color(aura_col, 0.35 + 0.2 * pulse), 3.0)
	draw_set_transform(Vector2.ZERO)

	if tex != null:
		var h := 162.0 * (1.0 + _ding_flash * 0.22)
		var w := h * tex.get_width() / tex.get_height()
		var tint := Color.WHITE.lerp(Color(1.0, 0.42, 0.36), _ding_flash * 1.5)
		draw_texture_rect(tex, Rect2(ding_pos - Vector2(w / 2.0, h * 0.65), Vector2(w, h)), false, tint)
		# 古籍青铜底牌显示鼎耐久
		var tag := "鼎 %d" % maxi(sim.ding_hp, 0)
		var plate := Rect2(ding_pos + Vector2(-48, 62), Vector2(96, 32))
		draw_rect(plate, Color(0.11, 0.14, 0.13, 0.86), true)
		draw_rect(plate, Color("c9a25a"), false, 2.0)
		draw_string(FONT, ding_pos + Vector2(-48, 86), tag, HORIZONTAL_ALIGNMENT_CENTER, 96, 22, Color("f6e9cc") if hp_ratio > 0.35 else Color("ff9e8a"))
		return
	var col := DING_COLOR.lerp(Color("e53935"), _ding_flash * 1.6)
	var r := 50.0 + _ding_flash * 20.0
	draw_circle(ding_pos, r, col)
	draw_string(FONT, ding_pos + Vector2(-60, 12), "鼎 %d" % maxi(sim.ding_hp, 0), HORIZONTAL_ALIGNMENT_CENTER, 120, 30, Color.WHITE)


func _draw_slots() -> void:
	var has_bg := sim.paths.size() == 1 and BeastArt.map_background(sim.battle.map_id) != null
	for i in sim.battle.slots.size():
		var pos := sim.battle.slots[i]
		var free := not sim.towers.has(i)
		if not has_bg:
			draw_set_transform(pos+Vector2(0,17),0,Vector2(1,0.55))
			draw_circle(Vector2(0,13),54,Color("766853"))
			draw_circle(Vector2.ZERO,54,Color("e0d2b5"))
			for r in [39,53]:
				draw_arc(Vector2.ZERO,r,0,TAU,48,SLOT_COLOR,3,true)
			draw_set_transform(Vector2.ZERO)
		if free:
			var ink := Color("31534b",0.88) if i != hover_slot else Color("a05720")
			var mark := pos + Vector2(0,17)
			draw_circle(mark,17,Color("faf3e1",0.92))
			draw_arc(mark,17,0,TAU,36,ink,2.0,true)
			for axis in [Vector2.UP,Vector2.RIGHT]:
				draw_line(mark-axis*9,mark+axis*9,ink,3.4,true)
		if i == selected_slot and free:
			var pulse := 0.5 + 0.5 * sin(_time * 6.0)
			draw_set_transform(pos + Vector2(0, 22), 0.0, Vector2(1.0, 0.52))
			draw_arc(Vector2.ZERO, 56.0 + pulse * 4.0, 0.0, TAU, 48, Color(CAPTURE_COLOR, 0.55 + 0.45 * pulse), 4.0)
			draw_set_transform(Vector2.ZERO)
		elif i == hover_slot and free:
			draw_set_transform(pos + Vector2(0, 22), 0.0, Vector2(1.0, 0.52))
			draw_arc(Vector2.ZERO, 54.0, 0.0, TAU, 48, Color("c9a25a", 0.55), 3.0)
			draw_set_transform(Vector2.ZERO)
	if selected_uid >= 0 and hover_slot >= 0 and not sim.towers.has(hover_slot):
		var inst := sim.instance_by_uid(selected_uid)
		if inst != null:
			var def := sim.beast_def(inst.beast_id)
			_draw_range(sim.battle.slots[hover_slot], def.attack_range, Elements.COLORS.get(def.element, Color.GRAY))
	if selected_slot >= 0 and sim.towers.has(selected_slot):
		var t: TowerUnit = sim.towers[selected_slot]
		_draw_range(t.position, sim.tower_range(t), Elements.COLORS.get(t.def.element, Color.GRAY))


func _draw_range(center: Vector2, radius: float, col: Color) -> void:
	draw_circle(center, radius, Color(col, 0.09))
	draw_arc(center, radius, 0.0, TAU, 72, Color(col, 0.62), 3.0, true)


func _draw_guard_links() -> void:
	var guard: TowerUnit = sim.towers.get(guard_slot)
	if guard != null:
		_draw_range(guard.position, guard.def.guard_reach, SPIRIT_COLOR)
		for segment in guard.guard_segments:
			var start := Vector2(segment.x, segment.y)
			var end := Vector2(segment.z, segment.w)
			draw_line(start, end, SPIRIT_COLOR, 19, true)
			draw_line(start, end, Color("f5d489"), 6, true)
		var point := sim.guard_snap(guard, aim_position)
		if point.is_finite():
			draw_dashed_line(guard.position, point, SPIRIT_COLOR, 4, 12)
			draw_circle(point, 23, SPIRIT_COLOR)
			draw_circle(point, 18, PAPER, false, 3, true)
			draw_circle(point, 7, Color("f5d489"))
	for t: TowerUnit in sim.towers.values():
		if t.is_guard and t.guard_active:
			var marked := PackedVector2Array()
			for lane: int in t.lane_blocks:
				var block_pos := sim.paths[lane].position_at(t.lane_blocks[lane])
				if not marked.is_empty() and marked[-1].distance_to(block_pos) < 2:
					continue
				marked.append(block_pos)
				var ready := t.guard_ready()
				var col := Color("9c6a27", 0.85) if ready else Color(0.45, 0.43, 0.39, 0.45)
				var fill := Color("c9a25a", 0.22) if ready else Color(0.45, 0.43, 0.39, 0.12)
				draw_dashed_line(t.position + Vector2(0, 18), block_pos, col, 2.5, 9.0)
				# 古籍青铜镇石菱形符印（替代旧版灰方块）
				var r := 16.0
				var diamond := PackedVector2Array([
					block_pos + Vector2(0, -r),
					block_pos + Vector2(r, 0),
					block_pos + Vector2(0, r),
					block_pos + Vector2(-r, 0),
					block_pos + Vector2(0, -r),
				])
				draw_colored_polygon(diamond.slice(0, 4), fill)
				draw_polyline(diamond, col, 2.6, true)
				draw_circle(block_pos, 4.5, col)


## 地面层：没有美术的塔画色块（有美术的由 BeastSprite 画）。
func _draw_tower_bodies(now: float) -> void:
	for t: TowerUnit in sim.towers.values():
		if BeastArt.has_art(t.def.id):
			continue
		var col: Color = Elements.COLORS.get(t.def.element, Color.GRAY)
		if t.is_guard and not t.guard_ready() and t.guard_active:
			col = col.darkened(0.5)
		if t.stunned_ticks > 0:
			col = col.lerp(Color("6a1b9a"), 0.6)
		var since := now - float(t.last_fire_tick)
		var recoil := 1.0 + 0.18 * clampf(1.0 - since / RECOIL_TICKS, 0.0, 1.0)
		var half := 34.0 * recoil
		draw_rect(Rect2(t.position - Vector2(half, half), Vector2(half * 2, half * 2)), col)
		draw_string(FONT, t.position + Vector2(-34, 12), t.def.display_name.left(1), HORIZONTAL_ALIGNMENT_CENTER, 68, int(34 * recoil), Color.WHITE)


## 特效层：选中框、等级金珠、阶位、镇守血条、定身圈。
func _draw_tower_marks() -> void:
	var o := _overlay
	for t: TowerUnit in sim.towers.values():
		var top := -46.0 if not BeastArt.has_art(t.def.id) else -BeastArt.HEIGHT_BY_RARITY[BeastDef.Rarity.COMMON] * (1.0 + 0.07 * (t.level - 1)) + 16.0
		if t.slot == selected_slot:
			o.draw_arc(t.position, 52.0, 0.0, TAU, 48, CAPTURE_COLOR, 3.5, true)
		var row := 0
		for element in sim.inscriptions:
			if not BattleSim.Styles.STYLES.has(element) or not sim.style_matches(t.instance, element):
				continue
			var needed := sim.style_interval(t, element)
			var hits: int = t.style_hits.get(element, 0)
			for i in needed:
				var mark := t.position + Vector2((i - (needed - 1) * 0.5) * 14, top - 16 - row * 13)
				o.draw_circle(mark, 5.8, Color("192924"))
				o.draw_circle(mark, 4.3, Elements.COLORS[element])
				if i >= hits:
					o.draw_circle(mark, 2.8, Color("f5f1e8"))
			row += 1
		var start_x := -float(t.level - 1) * 9.0
		for i in t.level:
			var p := t.position + Vector2(start_x + i * 18.0, top)
			o.draw_circle(p, 6.5, Color("1c2421", 0.85))
			o.draw_circle(p, 4.8, CAPTURE_COLOR)
		if t.stunned_ticks > 0:
			o.draw_arc(t.position, 46.0, 0.0, TAU, 36, Color("7b2c8f"), 4.5, true)
		if t.instance.tier > 1:
			o.draw_string_outline(FONT, t.position + Vector2(22, top + 8), "★%d" % t.instance.tier, HORIZONTAL_ALIGNMENT_LEFT, 60, 20, 4, Color("f5f1e8", 0.9))
			o.draw_string(FONT, t.position + Vector2(22, top + 8), "★%d" % t.instance.tier, HORIZONTAL_ALIGNMENT_LEFT, 60, 20, Color("9c6a27"))
		if t.is_guard and t.guard_active:
			var gbar := Rect2(t.position + Vector2(-36, 40), Vector2(72, 8))
			o.draw_rect(gbar.grow(1.5), Color("1c2421", 0.72))
			o.draw_rect(gbar, Color("3b352c", 0.65))
			var ratio := 0.0 if t.guard_hp_max <= 0.0 else clampf(t.guard_hp / t.guard_hp_max, 0.0, 1.0)
			o.draw_rect(Rect2(gbar.position, Vector2(gbar.size.x * ratio, gbar.size.y)), Color("b8892e"))


func _enemy_radius(e: EnemyUnit) -> float:
	return 44.0 if e.def.rarity == BeastDef.Rarity.BOSS else (30.0 if e.def.rarity == BeastDef.Rarity.ELITE else (26.0 if e.def.rarity == BeastDef.Rarity.COMMON else 18.0))


## 地面层：涉水涟漪、首领光环、无美术灰盒兜底。
func _draw_enemy_bodies(a: float) -> void:
	for e in sim.enemies:
		if not e.alive:
			continue
		var pos := sim.paths[e.lane].position_at(lerpf(e.prev_distance, e.distance, a))
		if e.wading:
			var ph := fmod(_time * 1.6 + float(e.id) * 0.37, 1.0)
			draw_set_transform(pos + Vector2(0, 6), 0.0, Vector2(1.0, 0.38))
			draw_arc(Vector2.ZERO, 30.0, 0.0, TAU, 36, Color(0.22, 0.38, 0.44, 0.72), 3.5)
			draw_arc(Vector2.ZERO, 30.0 + 32.0 * ph, 0.0, TAU, 36, Color(0.22, 0.38, 0.44, 0.55 * (1.0 - ph)), 2.5)
			draw_set_transform(Vector2.ZERO)
		for ab in e.def.abilities:
			if ab.trigger == &"aura" and ab.radius > 0.0:
				var pulse := 0.5 + 0.5 * sin(_time * 3.0)
				draw_circle(pos, ab.radius, Color(0.48, 0.17, 0.56, 0.06 + 0.04 * pulse))
				draw_arc(pos, ab.radius, 0.0, TAU, 64, Color(0.48, 0.17, 0.56, 0.48), 3.0, true)
		if BeastArt.has_art(e.def.id):
			continue
		var radius := _enemy_radius(e)
		var col: Color = Elements.COLORS.get(e.def.element, Color.GRAY)
		if _flashes.has(e.id):
			col = col.lerp(Color.WHITE, 0.7)
			pos += Vector2(randf_range(-3, 3), randf_range(-3, 3))
		draw_circle(pos, radius, col)
		if e.def.rarity != BeastDef.Rarity.MINION:
			draw_string(FONT, pos + Vector2(-radius, 9), e.def.display_name.left(1), HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, 24, Color.WHITE)


## 特效层：古籍配色血条、灼烧/减速/定身状态、金色可收符环。
func _draw_enemy_marks(a: float) -> void:
	var o := _overlay
	for e in sim.enemies:
		if not e.alive:
			continue
		var pos := sim.paths[e.lane].position_at(lerpf(e.prev_distance, e.distance, a))
		var radius := _enemy_radius(e)
		var center := pos
		var top := pos.y - radius
		if BeastArt.has_art(e.def.id):
			var h := BeastArt.display_height(e.def)
			center = pos + Vector2(0, -h * 0.45)
			top = pos.y - h
			radius = h * 0.42
		if e.burn_ticks > 0:
			var flicker := 0.7 + 0.3 * sin(_time * 16.0 + float(e.id))
			o.draw_arc(center, radius + 3.0, 0.0, TAU, 32, Color("d4502a", 0.75 * flicker), 3.0, true)
		if e.slow_ticks > 0:
			o.draw_arc(center, radius + 7.0, 0.0, TAU, 32, Color("4d88a8", 0.75), 2.5, true)
		var hp_ratio := clampf(e.hp / maxf(e.max_hp, 1.0), 0.0, 1.0)
		var capturable := sim.can_capture(e) and sim.talismans > 0
		var bar_w := maxf(radius * 1.9, 44.0)
		var bar_h := 8.0 if e.def.rarity >= BeastDef.Rarity.ELITE else 6.0
		var bar := Rect2(Vector2(pos.x - bar_w / 2.0, top - 15.0), Vector2(bar_w, bar_h))
		o.draw_rect(bar.grow(1.5), Color("1c2421", 0.72))
		o.draw_rect(bar, Color("2e2a24", 0.55))
		var hp_col := HP_CAPTURABLE if capturable else (HP_LOW if hp_ratio < 0.35 else HP_OK)
		o.draw_rect(Rect2(bar.position, Vector2(bar.size.x * hp_ratio, bar.size.y)), hp_col)
		if e.frozen_ticks > 0:
			o.draw_arc(center, radius + 4.0, 0.0, TAU, 40, Color("7cb0cf", 0.88), 4.5, true)
		if capturable:
			var pulse := 0.5 + 0.5 * sin(_time * 7.5)
			var cr := radius + 10.0 + pulse * 4.0
			o.draw_arc(center, cr, 0.0, TAU, 48, Color(CAPTURE_COLOR, 0.92), 4.2, true)
			o.draw_arc(center, cr + 5.0, 0.0, TAU, 48, Color(CAPTURE_COLOR, 0.35 * (1.0 - pulse)), 2.0, true)
			o.draw_string_outline(FONT, Vector2(pos.x - 42, top - 23), "可收", HORIZONTAL_ALIGNMENT_CENTER, 84, 22, 5, Color("1c2421", 0.85))
			o.draw_string(FONT, Vector2(pos.x - 42, top - 23), "可收", HORIZONTAL_ALIGNMENT_CENTER, 84, 22, Color("ffe082"))


func _draw_effects() -> void:
	var o := _overlay
	var ding_pos := sim.path.points[sim.path.points.size() - 1]

	# 1. 命中火花（短促金石锐刺，暴击带十字星芒）
	for sp in _sparks:
		var k: float = 1.0 - sp["life"] / sp["max_life"]
		var alpha := (1.0 - k) * (1.0 - k)
		var pos: Vector2 = sp["position"]
		var col: Color = sp["color"]
		var rays := 6 if bool(sp["crit"]) else 4
		var base_len := 24.0 if bool(sp["crit"]) else 13.0
		var s0: float = sp["seed"]
		for i in rays:
			var ang := s0 + TAU * float(i) / float(rays)
			var p0 := pos + Vector2.from_angle(ang) * (base_len * 0.25 * k)
			var p1 := pos + Vector2.from_angle(ang) * (base_len * (0.45 + 0.8 * k))
			o.draw_line(p0, p1, Color(col, alpha), 3.2 if bool(sp["crit"]) else 2.2, true)

	# 2. 水墨击杀晕染：柔和墨团扩散 + 不规则墨点与五行彩屑飞散（彻底替代生硬单色空心圆环）
	for b in _bursts:
		var k: float = 1.0 - b["life"] / b["max_life"]
		var fade := pow(1.0 - k, 1.4)
		var r: float = b["radius"] * (0.32 + 0.72 * sqrt(k))
		var pos: Vector2 = b["position"]
		var col: Color = b["color"]
		var sd: float = b["seed"]
		# 中心淡墨晕染
		o.draw_circle(pos, r * 0.58, Color(col.darkened(0.35), 0.20 * fade))
		o.draw_circle(pos, r * 0.34, Color("1c2421", 0.24 * fade))
		# 飞散墨点与五行彩瓣
		for i in 8:
			var ang := sd + TAU * float(i) / 8.0 + sin(float(i) * 2.1) * 0.25
			var dist := r * (0.55 + 0.45 * fmod(float(i) * 0.37 + 0.2, 1.0))
			var pt := pos + Vector2.from_angle(ang) * dist
			var sz := (6.5 if i % 2 == 0 else 4.2) * (1.0 - k * 0.65)
			o.draw_circle(pt, sz, Color(col if i % 2 == 0 else Color("1c2421"), 0.78 * fade))

	# 3. 收服特效：原地镇鼎金符旋转扩散 + 抛物线墨金流光飞入铜鼎
	for c in _captures:
		var k: float = 1.0 - c["life"] / c["max_life"]
		var from: Vector2 = c["from"]
		var ctrl: Vector2 = c["ctrl"]
		# 初始 0.4 秒原地显镇鼎方印金符
		if k < 0.55:
			var sk := k / 0.55
			var sr := 26.0 + sk * 42.0
			var sa := 1.0 - sk
			var rot := sk * 0.7
			var poly := PackedVector2Array()
			for i in 5:
				var a := rot + float(i % 4) * PI * 0.5 + PI * 0.25
				poly.append(from + Vector2.from_angle(a) * sr)
			o.draw_polyline(poly, Color(CAPTURE_COLOR, sa * 0.9), 3.6, true)
		# 二次贝塞尔弧线飞入铜鼎
		var t := k * k * (3.0 - 2.0 * k)
		var pos := _quad_bezier(from, ctrl, ding_pos, t)
		for i in 7:
			var tt := maxf(t - float(i) * 0.045, 0.0)
			var trail := _quad_bezier(from, ctrl, ding_pos, tt)
			var tr := maxf(13.0 - float(i) * 1.6, 2.5)
			o.draw_circle(trail, tr, Color("1c2421" if i % 2 == 1 else CAPTURE_COLOR, (0.72 - float(i) * 0.09) * (1.0 - k * 0.35)))
		o.draw_circle(pos, 15.0, Color("ffe8a3", 1.0 - k * 0.4))
		o.draw_circle(pos, 9.0, Color(CAPTURE_COLOR, 1.0 - k * 0.3))

	# 4. 毒涎飞线
	for v in _venoms:
		var k: float = 1.0 - v["life"] / v["max_life"]
		var tip: Vector2 = (v["from"] as Vector2).lerp(v["to"], minf(k * 2.0, 1.0))
		o.draw_line(v["from"], tip, Color(0.48, 0.17, 0.56, 1.0 - k), 7.0 * (1.0 - k) + 2.0, true)
		o.draw_circle(tip, 11.0, Color(0.48, 0.17, 0.56, 1.0 - k))

	# 5. 技能 / 升级金石震荡环
	for r in _rings:
		var k: float = 1.0 - r["life"] / 0.55
		var rad: float = r["radius"] * (0.45 + 0.65 * k)
		var alpha := clampf(1.0 - k, 0.0, 1.0)
		var tint: Color = r.get("color", Color("d99b1e"))
		o.draw_arc(r["position"], rad, 0.0, TAU, 56, Color(tint, alpha * 0.85), 8.0 * alpha + 2.0, true)
		if r.has("arcs"):
			var start: Vector2 = r.position
			for end: Vector2 in r.arcs:
				var bend := (end - start).orthogonal().normalized() * 13
				var bolt := PackedVector2Array([start, start.lerp(end, 0.4) + bend, start.lerp(end, 0.6) - bend, end])
				o.draw_polyline(bolt, Color("e2ac37", alpha), 8.0, true)
				o.draw_polyline(bolt, Color("fffbd7", alpha), 3.0, true)
				start = end
		o.draw_arc(r["position"], rad * 0.84, 0.0, TAU, 48, Color("1c2421", alpha * 0.45), 2.5, true)

	# 6. 技能瞄准范围圈
	if skill_aim and sim.keeper != null and sim.keeper.skill != null and sim.keeper.skill.radius > 0.0:
		o.draw_circle(aim_position, sim.keeper.skill.radius, Color("d99b1e", 0.14))
		o.draw_arc(aim_position, sim.keeper.skill.radius, 0.0, TAU, 56, Color("d99b1e", 0.85), 3.2, true)

	# 7. 飘字
	for p in _popups:
		var k: float = 1.0 - p["life"] / p["max_life"]
		var scale_in := 1.0 + 0.5 * clampf(1.0 - k * 6.0, 0.0, 1.0)
		var pos: Vector2 = p["position"] + Vector2(float(p.get("drift_x", 0.0)) * k, -float(p["rise"]) * k)
		var size := int(p["size"] * scale_in)
		var alpha := clampf(p["life"] / (p["max_life"] * 0.42), 0.0, 1.0)
		o.draw_string_outline(FONT, pos + Vector2(-120, 0), p["text"], HORIZONTAL_ALIGNMENT_CENTER, 240, size, 6, Color(0.08, 0.1, 0.09, 0.72 * alpha))
		o.draw_string(FONT, pos + Vector2(-120, 0), p["text"], HORIZONTAL_ALIGNMENT_CENTER, 240, size, Color(p["color"], alpha))


func _quad_bezier(p0: Vector2, p1: Vector2, p2: Vector2, t: float) -> Vector2:
	var u := 1.0 - t
	return p0 * (u * u) + p1 * (2.0 * u * t) + p2 * (t * t)


## 多路地形直接沿模拟曲线铺路。先画所有路肩，再画路面，交汇处不留分界。
func _draw_routes() -> void:
	var paper := BeastArt.paper_texture()
	if paper != null:
		draw_texture_rect(paper,Rect2(-500,-400,3200,1900),false)
	var merge := sim.paths.size() == 2
	var hills := [Vector2(310,620),Vector2(1180,205),Vector2(2100,1020)] if merge else [Vector2(160,930),Vector2(2010,400),Vector2(950,120)]
	for p: Vector2 in hills:
		if sim.battle.mirrored:
			p.x = 2200-p.x
		for i in 4:
			var foot := p+Vector2((i-2)*84, sin(i*2.0)*38)
			var peak := foot+Vector2(-25,-115-45*sin(i*4.0))
			var ridge := PackedVector2Array([foot+Vector2(-130,0),peak.lerp(foot,0.4)+Vector2(-42,0),peak,peak.lerp(foot,0.5)+Vector2(75,0),foot+Vector2(130,0)])
			draw_colored_polygon(ridge,Color("47645118"))
			draw_polyline(ridge,Color("344d4240"),2,true)
			draw_line(peak,foot+Vector2(12,-20),Color("344d4230"),2,true)
	for width in [74,67,57]:
		var ink := Color("c9b58b") if width == 74 else (Color("e2cda5") if width == 67 else Color("edd9b5"))
		for road in sim.paths:
			draw_polyline(road.points,ink,width,true)
	var open := sim.battle.entrance_ids(sim.current_wave_number()-1)
	for i in sim.paths.size():
		var road := sim.paths[i]
		var origin := road.points[0]
		var lit := i in open
		var color := Color("a63d2d") if lit else Color("817965")
		for d in range(130,int(road.length)-100,185):
			if merge and i == 1 and road.position_at(d).distance_to(sim.path.position_at(d)) < 50:
				break
			var point := road.position_at(d)
			var dir := (road.position_at(d+5)-point).normalized()
			var cross := dir.orthogonal()*10
			draw_polyline(PackedVector2Array([point-dir*8+cross,point+dir*5,point-dir*8-cross]),Color("99734588"),4,true)
		if lit:
			draw_arc(origin,42+5*sin(_time*4),0,TAU,48,Color(color,0.5),3,true)
		draw_circle(origin,34,color)
		draw_arc(origin,29,0,TAU,48,Color("f8e4b8"),2,true)
		draw_string(FONT,origin+Vector2(-30,11),sim.battle.entrance_name(i),HORIZONTAL_ALIGNMENT_CENTER,60,30,Color.WHITE)


func hero_center() -> Vector2:
	var a := clock.alpha() if clock != null else 1.0
	return sim.hero_prev.lerp(sim.hero_pos, a) + Vector2(0, -38)


func _draw_hero_order() -> void:
	if sim.keeper == null:
		return
	var goal := sim.hero_goal
	if hero_selected:
		goal = aim_position.clamp(sim.hero_bounds.position, sim.hero_bounds.end)
		_draw_range(sim.hero_pos, sim.keeper.attack_range, SPIRIT_COLOR)
		_draw_range(goal, sim.keeper.attack_range, CAPTURE_COLOR)
	elif sim.hero_pos == goal:
		return
	draw_dashed_line(sim.hero_pos, goal, SPIRIT_COLOR, 4, 16, true)
	draw_circle(goal, 16, SPIRIT_COLOR, false, 4, true)
	draw_circle(goal, 6, CAPTURE_COLOR)


func _draw_hero(a: float) -> void:
	if sim.keeper == null:
		return
	var o := _overlay
	var id := sim.keeper.id
	var robe := Color("993f28")
	if id == &"wuzhu":
		robe = Color("286f65")
	elif id == &"yiyi":
		robe = Color("375477")
	var gold := Color("f4cb79")
	var foot := hero_center() + Vector2(0, 38)
	var walking := sim.hero_pos != sim.hero_prev
	var stride := sin((sim.tick + a) * 1.25) * 10 if walking else 0.0
	var age := sim.keeper.attack_ticks - sim.hero_cooldown + a
	var strike := maxf(0, 1 - age / 2.5) if not walking else 0.0
	var facing := sim.hero_goal if walking else sim.hero_hit
	var flip := -1.0 if facing.x < foot.x else 1.0
	o.draw_set_transform(foot, 0, Vector2(1, 0.42))
	o.draw_circle(Vector2.ZERO, 46, Color(TEXT_DARK, 0.55))
	o.draw_circle(Vector2.ZERO, 44, gold if hero_selected else PAPER, false, 4, true)
	o.draw_set_transform(foot + Vector2(0, -absf(stride)*0.4), 0, Vector2(flip, 1))
	for side in [-1, 1]:
		o.draw_line(Vector2(0,-23), Vector2(side*(11+stride),0), TEXT_DARK, 10, true)
	# 交领长袍、束发与腰封
	var cloak := PackedVector2Array([Vector2(-15,-51),Vector2(14,-51),Vector2(26,-10),Vector2(-31,-8)])
	o.draw_colored_polygon(cloak, robe)
	cloak.append(cloak[0])
	o.draw_polyline(cloak, TEXT_DARK, 4, true)
	o.draw_polyline(PackedVector2Array([Vector2(12,-49),Vector2(-8,-29),Vector2(-17,-49)]), PAPER, 4, true)
	o.draw_line(Vector2(-18,-28), Vector2(18,-28), gold, 5)
	o.draw_circle(Vector2(-6,-82), 10, TEXT_DARK)
	o.draw_circle(Vector2(0,-63), 22, TEXT_DARK)
	o.draw_circle(Vector2(5,-59), 15, Color("efc090"))
	o.draw_line(Vector2(-20,-70),Vector2(21,-70),gold,5)
	o.draw_circle(Vector2(12,-60), 3, TEXT_DARK)
	var hand := Vector2(29 + strike*14,-35)
	o.draw_line(Vector2(10,-44), hand, robe, 13, true)
	if id == &"yiyi":
		o.draw_arc(hand, 33, -1.55, 1.55, 18, TEXT_DARK, 6, true)
		o.draw_line(hand+Vector2.UP*33,hand+Vector2.DOWN*33,gold,3)
	else:
		var tip := hand + Vector2(6+strike*17,-36+strike*22)
		o.draw_line(hand+Vector2(-4,25),tip,TEXT_DARK,7,true)
		if id == &"wuzhu":
			o.draw_circle(tip,12,gold)
			o.draw_circle(tip,8,robe)
		else:
			o.draw_rect(Rect2(tip-Vector2(19,12),Vector2(38,24)),TEXT_DARK)
			o.draw_rect(Rect2(tip-Vector2(15,8),Vector2(30,16)),gold,false,3)
	o.draw_circle(hand,6,Color("efc090"))
	o.draw_set_transform(Vector2.ZERO)
	if strike > 0:
		var start := foot + Vector2(hand.x * flip, hand.y)
		var end := sim.hero_hit + Vector2(0,-34)
		o.draw_line(start,end,Color(robe,strike),10,true)
		o.draw_line(start,end,Color(gold,strike),4,true)
	var label := foot + Vector2(-70,-100)
	o.draw_string_outline(FONT,label,sim.keeper.display_name,HORIZONTAL_ALIGNMENT_CENTER,140,24,7,TEXT_DARK)
	o.draw_string(FONT,label,sim.keeper.display_name,HORIZONTAL_ALIGNMENT_CENTER,140,24,gold if hero_selected else PAPER)
