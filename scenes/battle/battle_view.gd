class_name BattleView
extends Node2D
## 战场绘制：只读 BattleSim，在两拍之间插值。不修改模拟状态。
## 三层：本节点 _draw 画地面（宣纸地图、青铜鼎、青石鼎位、相生/成阵连线、镇守古符、涉水涟漪、可收金符底环）；
## _units 放异兽精灵（BeastSprite，按 y 排序，支持悬浮/蛇行/步走、部署落座、收服飞入铜鼎）；
## _overlay 画古籍配色血条、弧线与丝带飞弹、近战墨弧、守鼎人三技能、溅射/引燃/蒸干/克制特效与防重叠跳字。

const PAPER := Color("efe9dc")
const PATH_COLOR := Color("cdbd96")
const SLOT_COLOR := Color("8a7f6a")
const DING_COLOR := Color("6d5a3a")
const CAPTURE_COLOR := Color("d49a1a")
const TEXT_DARK := Color("1c2421")
const CRIT_COLOR := Color("f5b027")
const ADV_COLOR := Color("ffd466")
const DISADV_COLOR := Color("b8bab5")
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
## 鼠标悬停的鼎位（选了阵容异兽时预览射程与相邻相生连线）。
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
## 发射口灵火：{position, dir, color, life, max_life}
var _muzzles: Array[Dictionary] = []
## 近战墨弧挥击：{position, dir, color, life, max_life, radius}
var _slashes: Array[Dictionary] = []
## 溅射范围冲击波：{position, radius, color, life, max_life}
var _splashes: Array[Dictionary] = []
## 引燃火链：{from, to, life, max_life}
var _ignites: Array[Dictionary] = []
## 蒸干水汽：{position, life, max_life, seed}
var _steams: Array[Dictionary] = []
## 守鼎人三技能特效：{op, position, radius, life, max_life}
var _rings: Array[Dictionary] = []
var _skills: Array[Dictionary] = []
## 部署/升级/收回阵环：{kind, position, color, life, max_life}
var _ground_fx: Array[Dictionary] = []
## 成阵连线：{points, color, life, max_life}
var _formation_links: Array[Dictionary] = []
## 收服金符残影：{from, ctrl, life, max_life, color}
var _captures: Array[Dictionary] = []
## 毒涎飞线：{from, to, life, max_life}
var _venoms: Array[Dictionary] = []

## 飞弹视觉历史拖尾：projectile_id -> Array[Vector2]（含抛物线弧高）
var _proj_trails: Dictionary = {}
var _prev_formations: Dictionary = {}
var _ding_flash := 0.0
var _ding_capture_flash := 0.0
var _time := 0.0
var _popup_seq := 0

var _units := Node2D.new()
var _overlay := Node2D.new()
## enemy_id -> BeastSprite；slot -> BeastSprite
var _enemy_sprites: Dictionary = {}
var _tower_sprites: Dictionary = {}
var _pool: Array[BeastSprite] = []
var _killed: Dictionary = {}
var _captured_ids: Dictionary = {}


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
				var is_dry := bool(ev.get("dry", false))
				var adv := float(ev.get("advantage", 1.0))
				var el_col: Color = Elements.COLORS.get(ev.get("element", &"none"), Color("f2ead8"))
				var hit_pos: Vector2 = ev["position"] + Vector2(0, -36)
				_sparks.append({
					"position": hit_pos,
					"color": CRIT_COLOR if is_crit else el_col.lightened(0.35),
					"life": 0.26 if is_crit else 0.16,
					"max_life": 0.26 if is_crit else 0.16,
					"crit": is_crit,
					"seed": randf() * TAU,
				})
				var dmg := int(round(float(ev["damage"])))
				if is_dry:
					_steams.append({"position": hit_pos, "life": 0.65, "max_life": 0.65, "seed": randf() * TAU})
					_popup("蒸干 %d!" % dmg, ev["position"] + Vector2(0, -60), Color("ff9e5e"), 36, 0.95, 72.0, 0.0)
				elif is_crit:
					var prefix := "克 " if adv > 1.05 else ""
					_popup("%s%d!" % [prefix, dmg], ev["position"] + Vector2(_next_jitter(24.0), -48), CRIT_COLOR, 36, 0.82, 66.0, randf_range(-16, 16))
				elif dmg >= 1:
					var jx := _next_jitter(28.0)
					if adv > 1.05:
						_popup("克%d" % dmg, ev["position"] + Vector2(jx, -38), ADV_COLOR, 25, 0.62, 50.0, jx * 0.45)
					elif adv < 0.95:
						_popup(str(dmg), ev["position"] + Vector2(jx, -30), DISADV_COLOR, 19, 0.48, 38.0, jx * 0.35)
					else:
						_popup(str(dmg), ev["position"] + Vector2(jx, -34), Color("faf4e6"), 22, 0.52, 44.0, jx * 0.4)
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
				var slot_id := int(ev["slot"])
				var fs: BeastSprite = _tower_sprites.get(slot_id)
				var ft: TowerUnit = sim.towers.get(slot_id)
				var origin: Vector2 = ev.get("position", ft.position + BattleSim.PROJECTILE_ORIGIN_OFFSET if ft != null else Vector2.ZERO)
				var aim: Vector2 = ev.get("aim", origin + Vector2.RIGHT)
				var dir := (aim - origin).normalized() if aim.distance_to(origin) > 1.0 else Vector2.RIGHT
				var el_col: Color = Elements.COLORS.get(ev.get("element", &"none"), Color("c9a25a"))
				if fs != null:
					fs.attack(dir)
				_muzzles.append({"position": origin + dir * 18.0, "dir": dir, "color": el_col, "life": 0.16, "max_life": 0.16})
				if int(ev.get("role", 0)) == BeastDef.Role.GUARD and origin.distance_to(aim) <= 175.0:
					_slashes.append({"position": origin.lerp(aim, 0.65), "dir": dir, "color": el_col, "life": 0.24, "max_life": 0.24, "radius": 52.0})
			"splash":
				var scol: Color = Elements.COLORS.get(ev.get("element", &"none"), Color("3b5d7a"))
				_splashes.append({"position": ev["position"], "radius": float(ev["radius"]), "color": scol, "life": 0.36, "max_life": 0.36})
			"ignite_chain":
				_ignites.append({"from": ev["from"] + Vector2(0, -34), "to": ev["to"] + Vector2(0, -34), "life": 0.32, "max_life": 0.32})
			"guard_hit":
				var es: BeastSprite = _enemy_sprites.get(ev["enemy_id"])
				var ts: BeastSprite = _tower_sprites.get(ev["slot"])
				if ts != null:
					ts.hit()
				if es != null and ts != null:
					es.play_clash(ts.position - es.position)
			"deployed":
				var dt: TowerUnit = sim.towers.get(ev["slot"])
				if dt != null:
					var dcol: Color = Elements.COLORS.get(dt.def.element, Color("9c6a27"))
					_ground_fx.append({"kind": "deploy", "position": dt.position + Vector2(0, 22), "color": dcol, "life": 0.42, "max_life": 0.42})
			"recalled":
				var rslot := int(ev["slot"])
				if rslot >= 0 and rslot < sim.battle.slots.size():
					_ground_fx.append({"kind": "recall", "position": sim.battle.slots[rslot] + Vector2(0, 12), "color": Color("3b4540"), "life": 0.38, "max_life": 0.38})
			"killed":
				_killed[ev["enemy_id"]] = true
				var col: Color = Elements.COLORS.get(ev.get("element", &"none"), Color("4a5450"))
				var big := int(ev.get("rarity", 0)) >= BeastDef.Rarity.COMMON
				_bursts.append({
					"position": ev["position"] + Vector2(0, -28),
					"color": col,
					"life": 0.56 if big else 0.42,
					"max_life": 0.56 if big else 0.42,
					"radius": 82.0 if big else 50.0,
					"seed": randf() * TAU,
				})
				if int(ev.get("spirit", 0)) > 0:
					_popup("+%d 灵" % int(ev["spirit"]), ev["position"] + Vector2(_next_jitter(30.0), -6), SPIRIT_COLOR, 20, 0.72, 34.0, randf_range(-14, 14))
			"captured":
				_captured_ids[ev["enemy_id"]] = true
				var ding_pos := sim.path.points[sim.path.points.size() - 1]
				var from: Vector2 = ev["position"] + Vector2(0, -40)
				var mid := from.lerp(ding_pos, 0.5) + Vector2(0, -190.0)
				_captures.append({"from": from, "ctrl": mid, "life": 0.85, "max_life": 0.85, "color": CAPTURE_COLOR})
				var result := "炼化 +%d 灵气" % BattleSim.REFINE_SPIRIT if ev.get("refined", false) else "收服 · 可部署"
				_popup(result, ev["position"] + Vector2(0, -64), CAPTURE_COLOR, 42, 1.25, 62.0, 0.0)
			"leaked":
				_ding_flash = 0.55
				_popup("-%d" % int(ev["damage"]), ev["position"] + Vector2(0, -76), Color("c43b2b"), 46, 1.0, 52.0, 0.0)
			"skill":
				var op: StringName = ev.get("op", &"damage_area")
				_skills.append({
					"op": op,
					"position": ev["position"],
					"radius": maxf(float(ev["radius"]), 90.0),
					"life": 0.75 if op == &"freeze_area" else 0.62,
					"max_life": 0.75 if op == &"freeze_area" else 0.62,
				})
			"upgraded":
				var t: TowerUnit = sim.towers.get(ev["slot"])
				var us: BeastSprite = _tower_sprites.get(ev["slot"])
				if us != null:
					us.play_upgrade()
				if t != null:
					_ground_fx.append({"kind": "upgrade", "position": t.position + Vector2(0, 18), "color": CAPTURE_COLOR, "life": 0.52, "max_life": 0.52})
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
					_splashes.append({"position": ev["position"], "radius": 210.0, "color": Color("7b2c8f"), "life": 0.55, "max_life": 0.55})
			"summoned":
				_popup("九首！召出 %d 只" % int(ev["count"]), ev["position"] + Vector2(0, -86), Color("c43b2b"), 38, 1.4, 52.0, 0.0)
				_bursts.append({"position": ev["position"] + Vector2(0, -40), "color": Color("6b267d"), "life": 0.65, "max_life": 0.65, "radius": 124.0, "seed": randf() * TAU})
			"guard_broken":
				var g: TowerUnit = sim.towers.get(ev["slot"])
				if g != null:
					_popup("溃！", g.position + Vector2(0, -64), Color("c43b2b"), 34, 1.0, 40.0, 0.0)
			"guard_recovered":
				var gr: TowerUnit = sim.towers.get(ev["slot"])
				if gr != null:
					_ground_fx.append({"kind": "deploy", "position": gr.position + Vector2(0, 22), "color": Color("b8892e"), "life": 0.4, "max_life": 0.4})
	_check_formation_changes()


func _next_jitter(spread: float) -> float:
	_popup_seq = (_popup_seq + 1) % 5
	return (float(_popup_seq) - 2.0) * (spread * 0.45) + randf_range(-4.0, 4.0)


func _check_formation_changes() -> void:
	if sim == null:
		return
	for el: StringName in sim.active_formations:
		var count := int(sim.active_formations[el])
		if count > int(_prev_formations.get(el, 0)):
			var pts: PackedVector2Array = []
			for t: TowerUnit in sim.towers.values():
				if t.def.element == el:
					pts.append(t.position + Vector2(0, 18))
			if pts.size() >= 2:
				_formation_links.append({
					"points": pts,
					"color": Elements.COLORS.get(el, CAPTURE_COLOR),
					"life": 1.1,
					"max_life": 1.1,
				})
	_prev_formations = sim.active_formations.duplicate()


func _popup(text: String, pos: Vector2, color: Color, size: int, life: float, rise: float, drift_x: float = 0.0) -> void:
	_popups.append({"text": text, "position": pos, "color": color, "size": size, "life": life, "max_life": life, "rise": rise, "drift_x": drift_x})


func _process(delta: float) -> void:
	_time += delta
	for id: int in _flashes.keys():
		_flashes[id] -= 1
		if _flashes[id] <= 0:
			_flashes.erase(id)
	for list: Array in [_popups, _bursts, _sparks, _muzzles, _slashes, _splashes, _ignites, _steams, _rings, _skills, _ground_fx, _formation_links, _captures, _venoms]:
		for item: Dictionary in list:
			item["life"] -= delta
	_popups = _popups.filter(func(p: Dictionary) -> bool: return p["life"] > 0.0)
	_bursts = _bursts.filter(func(b: Dictionary) -> bool: return b["life"] > 0.0)
	_sparks = _sparks.filter(func(s: Dictionary) -> bool: return s["life"] > 0.0)
	_muzzles = _muzzles.filter(func(m: Dictionary) -> bool: return m["life"] > 0.0)
	_slashes = _slashes.filter(func(s: Dictionary) -> bool: return s["life"] > 0.0)
	_splashes = _splashes.filter(func(s: Dictionary) -> bool: return s["life"] > 0.0)
	_ignites = _ignites.filter(func(i: Dictionary) -> bool: return i["life"] > 0.0)
	_steams = _steams.filter(func(s: Dictionary) -> bool: return s["life"] > 0.0)
	_rings = _rings.filter(func(r: Dictionary) -> bool: return r.life > 0.0)
	_skills = _skills.filter(func(s: Dictionary) -> bool: return s["life"] > 0.0)
	_ground_fx = _ground_fx.filter(func(g: Dictionary) -> bool: return g["life"] > 0.0)
	_formation_links = _formation_links.filter(func(f: Dictionary) -> bool: return f["life"] > 0.0)
	_captures = _captures.filter(func(c: Dictionary) -> bool: return c["life"] > 0.0)
	_venoms = _venoms.filter(func(v: Dictionary) -> bool: return v["life"] > 0.0)
	_ding_flash = maxf(_ding_flash - delta, 0.0)
	_ding_capture_flash = maxf(_ding_capture_flash - delta, 0.0)
	if sim != null:
		var a := clock.alpha() if clock != null else 1.0
		_sync_sprites(a)
		_update_projectile_trails(a)
	queue_redraw()
	_overlay.queue_redraw()


func _projectile_visual_pos(p: Projectile, a: float) -> Dictionary:
	var ground := p.prev_position.lerp(p.position, a)
	var arc := 0.0
	var use_arc := (p.role == BeastDef.Role.AREA or p.element == &"tu") and p.role != BeastDef.Role.GUARD
	if use_arc:
		var total := maxf(p.origin.distance_to(p.aim), 1.0)
		var progress := clampf(p.origin.distance_to(ground) / total, 0.0, 1.0)
		var peak := clampf(total * 0.20, 22.0, 92.0)
		arc = sin(progress * PI) * peak
	return {"ground": ground, "pos": ground - Vector2(0, arc), "arc": arc}


func _update_projectile_trails(a: float) -> void:
	var active := {}
	for p in sim.projectiles:
		active[p.id] = true
		var vis := _projectile_visual_pos(p, a)
		var pos: Vector2 = vis["pos"]
		var trail: Array = _proj_trails.get(p.id, [])
		if trail.is_empty() or (trail[trail.size() - 1] as Vector2).distance_to(pos) > 3.0:
			trail.append(pos)
			var max_pts := 8 if p.is_heavy else 6
			while trail.size() > max_pts:
				trail.pop_front()
		_proj_trails[p.id] = trail
	for pid: int in _proj_trails.keys():
		if not active.has(pid):
			_proj_trails.erase(pid)


func _sync_sprites(a: float) -> void:
	var ding_pos := sim.path.points[sim.path.points.size() - 1]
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
			s.setup(tex, BeastArt.display_height(e.def), BeastArt.move_style(e.def.id))
			s.play_spawn()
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
		if _captured_ids.has(id):
			s.capture_to(ding_pos + Vector2(0, -34))
			s.finished_capture.connect(_on_sprite_captured.bind(s), CONNECT_ONE_SHOT)
		elif _killed.has(id):
			s.die()
			s.finished_dying.connect(_release.bind(s), CONNECT_ONE_SHOT)
		else:
			_release(s)
		_killed.erase(id)
		_captured_ids.erase(id)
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
			s.setup(tex, BeastArt.HEIGHT_BY_RARITY[BeastDef.Rarity.COMMON], BeastArt.move_style(t.def.id))
			s.set_meta("uid", t.instance.uid)
			s.play_deploy()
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


func _on_sprite_captured(s: BeastSprite) -> void:
	_ding_capture_flash = 0.55
	_release(s)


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


func _current_map_bg() -> Texture2D:
	if sim == null:
		return null
	if sim.paths.size() > 1:
		var m: BattleMapDef = Content.lib.maps.get(sim.battle.map_id)
		var region := m.region if m != null else &"jizhou"
		return BeastArt.multi_route_background(sim.paths.size(), region)
	return BeastArt.map_background(sim.battle.map_id)


func _draw() -> void:
	if sim == null:
		return
	var a := clock.alpha() if clock != null else 1.0
	var now := float(sim.tick) + a
	var bg := _current_map_bg()
	draw_rect(Rect2(Vector2(-1200, -800), Vector2(4800, 2700)), PAPER)
	if bg != null:
		var rect := BeastArt.map_background_rect(bg)
		if sim.battle.mirrored:
			draw_set_transform(Vector2(rect.size.x - 2.0 * BeastArt.MAP_BLEED.x, 0), 0.0, Vector2(-1, 1))
		draw_texture_rect(bg, rect, false)
		draw_set_transform(Vector2.ZERO)
		if sim.paths.size() > 1:
			_draw_route_markers()
	elif sim.paths.size() > 1:
		_draw_routes_fallback()
		_draw_route_markers()
	else:
		draw_polyline(sim.path.points, PATH_COLOR, 56.0, true)
	_draw_formation_links()
	_draw_ground_fx()
	_draw_ding()
	_draw_slots()
	_draw_hero_order()
	_draw_guard_links()
	_draw_tower_bodies(now)
	_draw_enemy_bodies(a)


## 叠在单位精灵上面的一层：塔的等级与状态、敌人血条与微粒、弧线丝带飞弹、水墨特效、跳字。
func _draw_overlay() -> void:
	if sim == null:
		return
	var a := clock.alpha() if clock != null else 1.0
	_draw_tower_marks()
	_draw_enemy_marks(a)
	_draw_projectiles(a)
	_draw_hero(a)
	_draw_effects()


func _draw_formation_links() -> void:
	for fl in _formation_links:
		var k: float = 1.0 - fl["life"] / fl["max_life"]
		var alpha := sin(clampf(k, 0.0, 1.0) * PI) * 0.72
		var col: Color = fl["color"]
		var pts: PackedVector2Array = fl["points"]
		for i in pts.size():
			for j in range(i + 1, pts.size()):
				draw_line(pts[i], pts[j], Color(col, alpha), 3.0, true)
				draw_line(pts[i], pts[j], Color(CAPTURE_COLOR, alpha * 0.55), 1.4, true)


func _draw_ground_fx() -> void:
	for g in _ground_fx:
		var k: float = 1.0 - g["life"] / g["max_life"]
		var alpha := pow(1.0 - k, 1.3)
		var pos: Vector2 = g["position"]
		var col: Color = g["color"]
		match g["kind"]:
			"deploy":
				draw_set_transform(pos, 0.0, Vector2(1.0, 0.45))
				draw_arc(Vector2.ZERO, 34.0 + 42.0 * k, 0.0, TAU, 40, Color(col, 0.65 * alpha), 4.0 * alpha + 1.0, true)
				draw_arc(Vector2.ZERO, 24.0 + 28.0 * k, 0.0, TAU, 32, Color("1c2421", 0.35 * alpha), 2.0, true)
				draw_set_transform(Vector2.ZERO)
			"upgrade":
				draw_set_transform(pos, 0.0, Vector2(1.0, 0.46))
				draw_arc(Vector2.ZERO, 40.0 + 48.0 * k, 0.0, TAU, 44, Color(CAPTURE_COLOR, 0.85 * alpha), 4.5 * alpha + 1.5, true)
				draw_set_transform(Vector2.ZERO)
				# 鎏金升阶微光柱
				var w := 42.0 * (1.0 - k * 0.5)
				var h := 135.0 * (0.4 + 0.6 * k)
				draw_rect(Rect2(pos + Vector2(-w / 2.0, -h), Vector2(w, h)), Color(CAPTURE_COLOR, 0.16 * alpha))
			"recall":
				draw_set_transform(pos, 0.0, Vector2(1.0, 0.5))
				draw_arc(Vector2.ZERO, 44.0 * (1.0 - k * 0.6), 0.0, TAU, 32, Color(col, 0.55 * alpha), 3.0, true)
				draw_set_transform(Vector2.ZERO)


func _draw_projectiles(a: float) -> void:
	var o := _overlay
	for p in sim.projectiles:
		var col: Color = Elements.COLORS.get(p.element, Color("5a6460"))
		var vis := _projectile_visual_pos(p, a)
		var pos: Vector2 = vis["pos"]
		var ground: Vector2 = vis["ground"]
		var arc: float = vis["arc"]
		var raw_dir := p.position - p.prev_position
		if raw_dir.length() < 0.1:
			raw_dir = p.aim - p.position
		var fwd := raw_dir.normalized() if raw_dir.length() > 0.1 else Vector2.RIGHT
		var perp := Vector2(-fwd.y, fwd.x)
		var is_melee := p.role == BeastDef.Role.GUARD and p.origin.distance_to(p.aim) <= 175.0
		var scale := (1.42 if p.crit else 1.0) * (1.18 if p.is_heavy else (0.72 if is_melee else 1.0))
		var main_col := CRIT_COLOR if p.crit else col

		# 抛物线飞弹的地面伴随淡影
		if arc > 4.0:
			var sr := clampf(9.0 - arc * 0.04, 4.0, 9.0)
			o.draw_circle(ground, sr, Color(0.11, 0.13, 0.12, 0.18))

		# 多节点水墨丝带拖尾（基于真实视觉轨迹，流畅不僵硬）
		var trail: Array = _proj_trails.get(p.id, [])
		if trail.size() >= 2:
			var n := trail.size()
			for i in n - 1:
				var frac := float(i + 1) / float(n)
				var p0: Vector2 = trail[i]
				var p1: Vector2 = trail[i + 1]
				o.draw_line(p0, p1, Color(main_col, 0.52 * frac), (1.8 + 5.2 * frac) * scale, true)
				if p.is_heavy or p.crit:
					o.draw_line(p0, p1, Color("1c2421", 0.28 * frac), (1.0 + 2.0 * frac) * scale, true)
		else:
			o.draw_line(pos - fwd * (24.0 * scale), pos, Color(main_col, 0.48), 4.2 * scale, true)

		# 按五行差异化绘形：火流焰、水墨滴、木青叶、金锐矢、土方印
		match p.element:
			&"huo":
				var pts := PackedVector2Array([
					pos + fwd * (12.0 * scale),
					pos - fwd * (3.5 * scale) + perp * (6.8 * scale),
					pos - fwd * (13.0 * scale),
					pos - fwd * (3.5 * scale) - perp * (6.8 * scale),
				])
				o.draw_colored_polygon(pts, main_col)
				o.draw_circle(pos + fwd * (2.5 * scale), 4.2 * scale, Color("fff3cc"))
			&"mu":
				var pts := PackedVector2Array([
					pos + fwd * (13.0 * scale),
					pos + perp * (5.2 * scale),
					pos - fwd * (11.0 * scale),
					pos - perp * (5.2 * scale),
				])
				o.draw_colored_polygon(pts, main_col)
				o.draw_polyline(pts, Color("1c2421", 0.72), 1.8, true)
			&"jin":
				var len_f := (19.0 if p.is_heavy else 14.0) * scale
				var pts := PackedVector2Array([
					pos + fwd * len_f,
					pos - fwd * (5.0 * scale) + perp * (4.8 * scale),
					pos - fwd * (2.0 * scale),
					pos - fwd * (5.0 * scale) - perp * (4.8 * scale),
				])
				o.draw_colored_polygon(pts, Color("f6f2e8") if not p.crit else CRIT_COLOR)
				o.draw_polyline(pts, Color("1c2421", 0.88), 2.0, true)
			&"tu":
				var r := 7.6 * scale
				var pts := PackedVector2Array([
					pos + fwd * r + perp * r * 0.78,
					pos - fwd * r + perp * r * 0.78,
					pos - fwd * r - perp * r * 0.78,
					pos + fwd * r - perp * r * 0.78,
				])
				o.draw_colored_polygon(pts, main_col)
				o.draw_polyline(pts, Color("1c2421", 0.82), 2.0, true)
			_:
				o.draw_circle(pos, 7.6 * scale, Color("1c2421", 0.85))
				o.draw_circle(pos, 5.8 * scale, main_col.lightened(0.18))
				o.draw_circle(pos + fwd * (1.8 * scale) - perp * (1.2 * scale), 2.3 * scale, Color("e8f2f5", 0.88))


func _draw_ding() -> void:
	var ding_pos := sim.path.points[sim.path.points.size() - 1]
	var tex := BeastArt.prop_texture("ding")
	var hp_ratio := clampf(float(sim.ding_hp) / maxf(float(sim.ding_max), 1.0), 0.0, 1.0)
	var aura_col := Color("9c6a27") if hp_ratio > 0.35 else Color("c43b2b")
	var pulse := 0.5 + 0.5 * sin(_time * (2.2 if hp_ratio > 0.35 else 6.0))
	draw_set_transform(ding_pos + Vector2(0, 44), 0.0, Vector2(1.0, 0.38))
	draw_circle(Vector2.ZERO, 86.0, Color(aura_col, 0.12 + 0.06 * pulse))
	draw_arc(Vector2.ZERO, 76.0, 0.0, TAU, 48, Color(aura_col, 0.35 + 0.2 * pulse), 3.0)
	if _ding_capture_flash > 0.0:
		var ck := 1.0 - _ding_capture_flash / 0.55
		draw_arc(Vector2.ZERO, 76.0 + 70.0 * ck, 0.0, TAU, 48, Color(CAPTURE_COLOR, (1.0 - ck) * 0.9), 5.0 * (1.0 - ck) + 1.5)
	draw_set_transform(Vector2.ZERO)

	if tex != null:
		var cap_bump := sin((1.0 - _ding_capture_flash / 0.55) * PI) * 0.12 if _ding_capture_flash > 0.0 else 0.0
		var h := 162.0 * (1.0 + _ding_flash * 0.22 + cap_bump)
		var w := h * tex.get_width() / tex.get_height()
		var tint := Color.WHITE.lerp(Color(1.0, 0.42, 0.36), _ding_flash * 1.5)
		if _ding_capture_flash > 0.0:
			tint = tint.lerp(Color(1.0, 0.92, 0.65), _ding_capture_flash)
		draw_texture_rect(tex, Rect2(ding_pos - Vector2(w / 2.0, h * 0.65), Vector2(w, h)), false, tint)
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
	var has_bg := _current_map_bg() != null
	for i in sim.battle.slots.size():
		var pos := sim.battle.slots[i]
		var free := not sim.towers.has(i)
		if not has_bg:
			draw_arc(pos, 42.0, 0.0, TAU, 40, SLOT_COLOR, 4.0)
		if i == selected_slot and free:
			var pulse := 0.5 + 0.5 * sin(_time * 6.0)
			draw_set_transform(pos + Vector2(0, 22), 0.0, Vector2(1.0, 0.52))
			draw_arc(Vector2.ZERO, 56.0 + pulse * 4.0, 0.0, TAU, 48, Color(CAPTURE_COLOR, 0.55 + 0.45 * pulse), 4.0)
			draw_set_transform(Vector2.ZERO)
		elif i == hover_slot and free:
			draw_set_transform(pos + Vector2(0, 22), 0.0, Vector2(1.0, 0.52))
			draw_arc(Vector2.ZERO, 54.0, 0.0, TAU, 48, Color("c9a25a", 0.55), 3.0)
			draw_set_transform(Vector2.ZERO)
	# 悬停预览射程 + 相邻五行相生连线
	if selected_uid >= 0 and hover_slot >= 0 and not sim.towers.has(hover_slot):
		var inst := sim.instance_by_uid(selected_uid)
		if inst != null:
			var def := sim.beast_def(inst.beast_id)
			var spos := sim.battle.slots[hover_slot]
			_draw_range(spos, def.attack_range, Elements.COLORS.get(def.element, Color.GRAY))
			_draw_synergy_preview(spos, def.element)
	if selected_slot >= 0 and sim.towers.has(selected_slot):
		var t: TowerUnit = sim.towers[selected_slot]
		_draw_range(t.position, sim.tower_range(t), Elements.COLORS.get(t.def.element, Color.GRAY))
		_draw_synergy_preview(t.position, t.def.element, t.slot)


## 高亮可触发「五行相生」的相邻已部署异兽，让站位策略一目了然。
func _draw_synergy_preview(origin: Vector2, el: StringName, skip_slot: int = -1) -> void:
	for other: TowerUnit in sim.towers.values():
		if other.slot == skip_slot or origin.distance_to(other.position) > sim.battle.adjacency_radius:
			continue
		if Elements.generates(el, other.def.element) or Elements.generates(other.def.element, el):
			draw_dashed_line(origin + Vector2(0, 16), other.position + Vector2(0, 16), Color(CAPTURE_COLOR, 0.82), 3.0, 10.0)
			var mid := origin.lerp(other.position, 0.5)
			draw_circle(mid + Vector2(0, 16), 5.5, CAPTURE_COLOR)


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
			# 相柳毒涎紫墨烟环
			var sw := _time * 3.0 + float(t.slot)
			o.draw_arc(t.position, 46.0, sw, sw + PI * 1.4, 28, Color("7b2c8f", 0.85), 4.5, true)
			for i in 3:
				var ang := sw + float(i) * TAU / 3.0
				o.draw_circle(t.position + Vector2.from_angle(ang) * 44.0, 4.5, Color("9c4ab0", 0.72))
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


func _draw_enemy_bodies(a: float) -> void:
	for e in sim.enemies:
		if not e.alive:
			continue
		var pos := sim.paths[e.lane].position_at(lerpf(e.prev_distance, e.distance, a))
		# 可捕获敌人脚底旋转青铜镇鼎金符底环（手机小屏一眼锁定点按）
		if sim.can_capture(e) and sim.talismans > 0:
			var rot := _time * 2.2
			draw_set_transform(pos + Vector2(0, 6), 0.0, Vector2(1.0, 0.42))
			draw_arc(Vector2.ZERO, 44.0, rot, rot + PI * 1.6, 36, Color(CAPTURE_COLOR, 0.85), 4.0)
			draw_arc(Vector2.ZERO, 34.0, -rot, -rot + PI * 1.4, 28, Color("ffe082", 0.7), 2.5)
			draw_set_transform(Vector2.ZERO)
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

		# 灼烧：上升朱砂火星微粒
		if e.burn_ticks > 0:
			for i in 3:
				var ph := fmod(_time * 2.4 + float(e.id) * 0.31 + float(i) * 0.33, 1.0)
				var fx := center.x + sin((_time * 5.0 + float(i) * 2.1)) * (radius * 0.65)
				var fy := pos.y - ph * (radius * 1.9)
				var fr := (4.8 - ph * 3.0)
				o.draw_circle(Vector2(fx, fy), maxf(fr, 1.5), Color("e0532c", (1.0 - ph) * 0.9))
				o.draw_circle(Vector2(fx, fy), maxf(fr * 0.5, 1.0), Color("ffe082", (1.0 - ph) * 0.85))

		# 减速：淡青水雾霜弧
		if e.slow_ticks > 0:
			var rot := _time * 1.8 + float(e.id)
			o.draw_arc(center, radius + 6.0, rot, rot + PI * 0.85, 20, Color("5699b8", 0.78), 2.8, true)
			o.draw_arc(center, radius + 6.0, rot + PI, rot + PI * 1.85, 20, Color("5699b8", 0.78), 2.8, true)

		# 木属涉水回血：向上漂浮的生机翠点
		if e.wading and e.def.element == Elements.MU:
			for i in 2:
				var ph := fmod(_time * 1.6 + float(e.id) * 0.4 + float(i) * 0.5, 1.0)
				var gx := center.x + (14.0 if i == 0 else -14.0)
				var gy := pos.y - 8.0 - ph * (radius * 1.5)
				o.draw_circle(Vector2(gx, gy), 3.5 * (1.0 - ph * 0.5), Color("4caf7a", (1.0 - ph) * 0.88))

		# 定身：冰青符印菱环
		if e.frozen_ticks > 0:
			o.draw_arc(center, radius + 4.0, 0.0, TAU, 40, Color("7cb0cf", 0.88), 4.2, true)
			var sr := radius * 0.58
			var box := PackedVector2Array([
				center + Vector2(0, -sr), center + Vector2(sr, 0),
				center + Vector2(0, sr), center + Vector2(-sr, 0), center + Vector2(0, -sr),
			])
			o.draw_polyline(box, Color("c4e4f5", 0.75), 2.2, true)

		var hp_ratio := clampf(e.hp / maxf(e.max_hp, 1.0), 0.0, 1.0)
		var capturable := sim.can_capture(e) and sim.talismans > 0
		var bar_w := maxf(radius * 1.9, 44.0)
		var bar_h := 8.0 if e.def.rarity >= BeastDef.Rarity.ELITE else 6.0
		var bar := Rect2(Vector2(pos.x - bar_w / 2.0, top - 15.0), Vector2(bar_w, bar_h))
		o.draw_rect(bar.grow(1.5), Color("1c2421", 0.72))
		o.draw_rect(bar, Color("2e2a24", 0.55))
		var hp_col := HP_CAPTURABLE if capturable else (HP_LOW if hp_ratio < 0.35 else HP_OK)
		o.draw_rect(Rect2(bar.position, Vector2(bar.size.x * hp_ratio, bar.size.y)), hp_col)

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

	# 1. 发射口灵火
	for m in _muzzles:
		var k: float = 1.0 - m["life"] / m["max_life"]
		var alpha := (1.0 - k) * (1.0 - k)
		var pos: Vector2 = m["position"]
		var dir: Vector2 = m["dir"]
		var col: Color = m["color"]
		o.draw_circle(pos, (10.0 - k * 5.0), Color(col.lightened(0.3), alpha * 0.72))
		for s in [-0.45, 0.0, 0.45]:
			var ray := dir.rotated(s)
			o.draw_line(pos, pos + ray * (14.0 + 12.0 * k), Color(col.lightened(0.45), alpha * 0.85), 2.4 * (1.0 - k) + 0.8, true)

	# 2. 近战镇守挥击墨弧
	for sl in _slashes:
		var k: float = 1.0 - sl["life"] / sl["max_life"]
		var alpha := pow(1.0 - k, 1.2)
		var pos: Vector2 = sl["position"]
		var dir: Vector2 = sl["dir"]
		var ang := dir.angle()
		var r: float = sl["radius"] * (0.75 + 0.35 * k)
		var col: Color = sl["color"]
		o.draw_arc(pos, r, ang - 0.95, ang + 0.95, 20, Color("1c2421", alpha * 0.75), 9.0 * alpha + 2.0, true)
		o.draw_arc(pos, r - 4.0, ang - 0.85, ang + 0.85, 18, Color(col.lightened(0.25), alpha * 0.88), 4.5 * alpha + 1.0, true)

	# 3. 溅射水墨波纹（忠实呈现实际溅射半径）
	for sp in _splashes:
		var k: float = 1.0 - sp["life"] / sp["max_life"]
		var alpha := pow(1.0 - k, 1.35)
		var r: float = sp["radius"] * (0.28 + 0.72 * sqrt(k))
		var pos: Vector2 = sp["position"]
		var col: Color = sp["color"]
		o.draw_circle(pos, r, Color(col, 0.10 * alpha))
		o.draw_arc(pos, r, 0.0, TAU, 48, Color(col, 0.72 * alpha), 5.0 * alpha + 1.5, true)
		o.draw_arc(pos, r * 0.76, 0.0, TAU, 36, Color("1c2421", 0.38 * alpha), 2.0, true)

	# 4. 引燃传递火弧
	for ig in _ignites:
		var k: float = 1.0 - ig["life"] / ig["max_life"]
		var alpha := 1.0 - k
		var p0: Vector2 = ig["from"]
		var p2: Vector2 = ig["to"]
		var ctrl := p0.lerp(p2, 0.5) + Vector2(0, -56.0)
		var pts := PackedVector2Array()
		var head_t := minf(k * 1.8, 1.0)
		for i in 11:
			var t := head_t * float(i) / 10.0
			pts.append(_quad_bezier(p0, ctrl, p2, t))
		if pts.size() >= 2:
			o.draw_polyline(pts, Color("d44626", alpha * 0.9), 4.0 * alpha + 1.5, true)
			o.draw_circle(pts[pts.size() - 1], 7.0 * alpha + 2.0, Color("ffe082", alpha))

	# 5. 蒸干水汽爆发
	for st in _steams:
		var k: float = 1.0 - st["life"] / st["max_life"]
		var alpha := pow(1.0 - k, 1.2)
		var pos: Vector2 = st["position"]
		var sd: float = st["seed"]
		for i in 6:
			var ang := sd + TAU * float(i) / 6.0
			var p := pos + Vector2(cos(ang) * (16.0 + 34.0 * k), -k * 58.0 + sin(ang) * 14.0)
			o.draw_circle(p, (10.0 + 12.0 * k) * (1.0 - k * 0.3), Color("f5f1e8", 0.58 * alpha))

	# 6. 命中金石火花
	for sp in _sparks:
		var k: float = 1.0 - sp["life"] / sp["max_life"]
		var alpha := (1.0 - k) * (1.0 - k)
		var pos: Vector2 = sp["position"]
		var col: Color = sp["color"]
		var rays := 6 if bool(sp["crit"]) else 4
		var base_len := 25.0 if bool(sp["crit"]) else 13.0
		var s0: float = sp["seed"]
		for i in rays:
			var ang := s0 + TAU * float(i) / float(rays)
			var p0 := pos + Vector2.from_angle(ang) * (base_len * 0.25 * k)
			var p1 := pos + Vector2.from_angle(ang) * (base_len * (0.45 + 0.8 * k))
			o.draw_line(p0, p1, Color(col, alpha), 3.2 if bool(sp["crit"]) else 2.2, true)

	# 7. 水墨击杀晕染与彩屑飞散
	for b in _bursts:
		var k: float = 1.0 - b["life"] / b["max_life"]
		var fade := pow(1.0 - k, 1.4)
		var r: float = b["radius"] * (0.32 + 0.72 * sqrt(k))
		var pos: Vector2 = b["position"]
		var col: Color = b["color"]
		var sd: float = b["seed"]
		o.draw_circle(pos, r * 0.58, Color(col.darkened(0.35), 0.20 * fade))
		o.draw_circle(pos, r * 0.34, Color("1c2421", 0.24 * fade))
		for i in 8:
			var ang := sd + TAU * float(i) / 8.0 + sin(float(i) * 2.1) * 0.25
			var dist := r * (0.55 + 0.45 * fmod(float(i) * 0.37 + 0.2, 1.0))
			var pt := pos + Vector2.from_angle(ang) * dist
			var sz := (6.5 if i % 2 == 0 else 4.2) * (1.0 - k * 0.65)
			o.draw_circle(pt, sz, Color(col if i % 2 == 0 else Color("1c2421"), 0.78 * fade))

	# 8. 收服镇鼎金符 + 流光丝带
	for c in _captures:
		var k: float = 1.0 - c["life"] / c["max_life"]
		var from: Vector2 = c["from"]
		var ctrl: Vector2 = c["ctrl"]
		if k < 0.55:
			var sk := k / 0.55
			var sr := 26.0 + sk * 46.0
			var sa := 1.0 - sk
			var rot := sk * 0.8
			var poly := PackedVector2Array()
			for i in 5:
				var a := rot + float(i % 4) * PI * 0.5 + PI * 0.25
				poly.append(from + Vector2.from_angle(a) * sr)
			o.draw_polyline(poly, Color(CAPTURE_COLOR, sa * 0.92), 3.6, true)
		var t := k * k * (3.0 - 2.0 * k)
		var pos := _quad_bezier(from, ctrl, ding_pos + Vector2(0, -34), t)
		for i in 7:
			var tt := maxf(t - float(i) * 0.042, 0.0)
			var trail := _quad_bezier(from, ctrl, ding_pos + Vector2(0, -34), tt)
			var tr := maxf(11.0 - float(i) * 1.4, 2.0)
			o.draw_circle(trail, tr, Color("1c2421" if i % 2 == 1 else CAPTURE_COLOR, (0.65 - float(i) * 0.08) * (1.0 - k * 0.35)))
		o.draw_circle(pos, 11.0, Color("ffe8a3", 1.0 - k * 0.4))

	# 9. 毒涎飞线
	for v in _venoms:
		var k: float = 1.0 - v["life"] / v["max_life"]
		var tip: Vector2 = (v["from"] as Vector2).lerp(v["to"], minf(k * 2.0, 1.0))
		o.draw_line(v["from"], tip, Color(0.48, 0.17, 0.56, 1.0 - k), 7.0 * (1.0 - k) + 2.0, true)
		o.draw_circle(tip, 11.0, Color(0.48, 0.17, 0.56, 1.0 - k))

	# 五行流派触发特效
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
	# 10. 守鼎人三技能专属特效
	for sk in _skills:
		_draw_skill_fx(sk)

	# 11. 技能瞄准范围圈
	if skill_aim and sim.keeper != null and sim.keeper.skill != null and sim.keeper.skill.radius > 0.0:
		o.draw_circle(aim_position, sim.keeper.skill.radius, Color("d99b1e", 0.14))
		o.draw_arc(aim_position, sim.keeper.skill.radius, 0.0, TAU, 56, Color("d99b1e", 0.85), 3.2, true)

	# 12. 飘字
	for p in _popups:
		var k: float = 1.0 - p["life"] / p["max_life"]
		var scale_in := 1.0 + 0.45 * clampf(1.0 - k * 6.5, 0.0, 1.0)
		var pos: Vector2 = p["position"] + Vector2(float(p.get("drift_x", 0.0)) * k, -float(p["rise"]) * k)
		var size := int(p["size"] * scale_in)
		var alpha := clampf(p["life"] / (p["max_life"] * 0.42), 0.0, 1.0)
		o.draw_string_outline(FONT, pos + Vector2(-120, 0), p["text"], HORIZONTAL_ALIGNMENT_CENTER, 240, size, 6, Color(0.08, 0.1, 0.09, 0.72 * alpha))
		o.draw_string(FONT, pos + Vector2(-120, 0), p["text"], HORIZONTAL_ALIGNMENT_CENTER, 240, size, Color(p["color"], alpha))


func _draw_skill_fx(sk: Dictionary) -> void:
	var o := _overlay
	var k: float = 1.0 - sk["life"] / sk["max_life"]
	var alpha := pow(1.0 - k, 1.25)
	var pos: Vector2 = sk["position"]
	var rad: float = sk["radius"]
	match sk["op"]:
		&"smite_strongest":
			# 羿裔·射日：从天际斜贯而下的鎏金朱砂神箭 + 烈日爆芒
			var sky_from := pos + Vector2(360.0, -780.0)
			var impact_k := minf(k / 0.22, 1.0)
			var tip := sky_from.lerp(pos, impact_k)
			o.draw_line(sky_from, tip, Color("b9402c", alpha * 0.55), 26.0 * alpha + 4.0, true)
			o.draw_line(sky_from, tip, Color("ffe082", alpha * 0.95), 10.0 * alpha + 2.0, true)
			if k >= 0.18:
				var bk := (k - 0.18) / 0.82
				var ba := pow(1.0 - bk, 1.3)
				var br := 35.0 + 130.0 * sqrt(bk)
				o.draw_circle(pos, br * 0.55, Color("f5b027", 0.25 * ba))
				o.draw_arc(pos, br, 0.0, TAU, 48, Color("b9402c", 0.88 * ba), 7.0 * ba + 1.5, true)
				for i in 12:
					var ang := TAU * float(i) / 12.0 + bk * 0.4
					o.draw_line(pos + Vector2.from_angle(ang) * (br * 0.35), pos + Vector2.from_angle(ang) * (br * 1.25), Color("ffe082", ba * 0.9), 3.5 * ba + 1.0, true)
		&"freeze_area":
			# 巫祝·定身符：旋转朱砂金符镇印 + 冰青封镇阵环
			var cur_r := rad * (0.45 + 0.55 * sqrt(k))
			o.draw_circle(pos, cur_r, Color("5699b8", 0.12 * alpha))
			o.draw_arc(pos, cur_r, 0.0, TAU, 56, Color("7cb0cf", 0.85 * alpha), 5.0 * alpha + 1.5, true)
			var rot := k * 0.9
			for scale_f: float in [0.72, 0.45]:
				var poly := PackedVector2Array()
				var sr := cur_r * scale_f
				for i in 5:
					var ang := rot * (1.0 if scale_f > 0.5 else -1.5) + float(i % 4) * PI * 0.5 + PI * 0.25
					poly.append(pos + Vector2.from_angle(ang) * sr)
				o.draw_polyline(poly, Color("d49a1a" if scale_f > 0.5 else "b9402c", 0.88 * alpha), 3.5 * alpha + 1.2, true)
		_:
			# 铸鼎匠·鼎鸣：三层青铜金石震荡波 + 放射墨刺
			for idx in 3:
				var delay := float(idx) * 0.12
				if k < delay:
					continue
				var rk := clampf((k - delay) / (1.0 - delay), 0.0, 1.0)
				var ra := pow(1.0 - rk, 1.3)
				var r := rad * (0.25 + 0.85 * sqrt(rk))
				var col := Color("c9a25a") if idx == 0 else (Color("9c6a27") if idx == 1 else Color("1c2421"))
				o.draw_arc(pos, r, 0.0, TAU, 56, Color(col, ra * 0.85), (9.0 - float(idx) * 2.5) * ra + 1.5, true)
			for i in 8:
				var ang := TAU * float(i) / 8.0
				o.draw_line(pos + Vector2.from_angle(ang) * (rad * 0.35 * k), pos + Vector2.from_angle(ang) * (rad * (0.5 + 0.55 * k)), Color("c9a25a", alpha * 0.72), 3.0 * alpha + 1.0, true)


func _quad_bezier(p0: Vector2, p1: Vector2, p2: Vector2, t: float) -> Vector2:
	var u := 1.0 - t
	return p0 * (u * u) + p1 * (2.0 * u * t) + p2 * (t * t)


## 多路古籍舆图缺图时的灰盒兜底绘制。
func _draw_routes_fallback() -> void:
	for road in sim.paths:
		draw_polyline(road.points, PATH_COLOR, 56.0, true)


## 多路入口动态注记：克制的古舆图行军箭翎 + 活跃朱砂关防印 / 休眠淡墨石拓界印。
func _draw_route_markers() -> void:
	var merge := sim.paths.size() == 2
	var open := sim.battle.entrance_ids(sim.current_wave_number() - 1)
	for i in sim.paths.size():
		var road := sim.paths[i]
		var origin := road.points[0]
		var lit := i in open
		# 1. 古舆图路面行军箭翎（双羽燕尾 + 淡流向呼吸，不破坏路面肌理）
		var idx := 0
		for d in range(140, int(road.length) - 110, 210):
			if merge and i == 1 and road.position_at(d).distance_to(sim.path.position_at(d)) < 50.0:
				break
			var pt := road.position_at(d)
			var dir := (road.position_at(d + 6.0) - pt).normalized()
			var cross := dir.orthogonal()
			var wave_pulse := 0.5 + 0.5 * sin(_time * 3.2 - float(idx) * 0.75)
			var col := Color("9e452f", 0.34 + 0.24 * wave_pulse) if lit else Color("786649", 0.22)
			# 细箭头锋 + 后掠双羽
			draw_polyline(PackedVector2Array([pt - dir * 8.0 + cross * 9.0, pt + dir * 7.0, pt - dir * 8.0 - cross * 9.0]), col, 2.4, true)
			draw_line(pt - dir * 13.0, pt + dir * 5.0, Color(col, col.a * 0.8), 1.8, true)
			idx += 1

		# 2. 古籍关防入口方印：活跃朱砂印（带外扩金朱方环呼吸）/ 休眠淡墨石拓阴刻方印
		var half := 26.0
		var box := Rect2(origin - Vector2(half, half), Vector2(half * 2.0, half * 2.0))
		if lit:
			var pulse := fmod(_time * 0.85, 1.0)
			var grow := 4.0 + pulse * 14.0
			var pa := (1.0 - pulse) * 0.58
			draw_rect(box.grow(grow), Color("a63829", pa), false, 2.5)
			# 柔和印底落影
			draw_rect(Rect2(box.position + Vector2(2, 3), box.size), Color("2b1e16", 0.28), true)
			# 深朱砂印身 + 宣纸外框 + 鎏金内框 + 四角古刻金钉
			draw_rect(box, Color("a63829", 0.94), true)
			draw_rect(box, Color("3c1c16", 0.85), false, 2.2)
			draw_rect(box.grow(-4.0), Color("f6e6c2", 0.78), false, 1.5)
			for cx: float in [box.position.x + 7.0, box.end.x - 7.0]:
				for cy: float in [box.position.y + 7.0, box.end.y - 7.0]:
					draw_circle(Vector2(cx, cy), 1.6, Color("f6e6c2", 0.8))
			draw_string(FONT, origin + Vector2(-26, 10), sim.battle.entrance_name(i), HORIZONTAL_ALIGNMENT_CENTER, 52, 28, Color("fbf3df"))
		else:
			draw_rect(Rect2(box.position + Vector2(1.5, 2.5), box.size), Color("2b261e", 0.16), true)
			draw_rect(box, Color(0.92, 0.88, 0.80, 0.88), true)
			draw_rect(box, Color("5a5448", 0.82), false, 2.0)
			draw_rect(box.grow(-4.0), Color("7a7160", 0.52), false, 1.2)
			draw_string(FONT, origin + Vector2(-26, 10), sim.battle.entrance_name(i), HORIZONTAL_ALIGNMENT_CENTER, 52, 28, Color("4a453b"))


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
