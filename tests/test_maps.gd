extends TestCase
## 战场地图：每张都能玩（路线在图内、鼎位不压路也不离太远、互不挤），按种子抽图、镜像。

var lib := ContentLibrary.load_from()


func test_each_region_has_maps() -> void:
	for region in Regions.ORDER:
		check(lib.maps_for(region, false).size() >= 3, "%s 至少 3 张普通地图" % region)
		check(lib.maps_for(region, true).size() >= 1, "%s 有首领地图" % region)


func test_every_map_is_playable() -> void:
	for id: StringName in lib.maps:
		var m: BattleMapDef = lib.maps[id]
		check(m.title != "" and m.classic != "" and m.quote != "", "%s 有山名、篇目和摘句" % id)
		check(m.slots.size() >= 6, "%s 至少 6 个鼎位" % id)
		var raw := m.path_points
		var pts := PathCurve.smooth(raw)
		check_eq(pts[pts.size() - 1], raw[raw.size() - 1], "%s 终点（鼎）不动" % id)
		for p in raw:
			check(p.x >= 0 and p.x <= m.size.x and p.y >= 0 and p.y <= m.size.y, "%s 路径点 %s 在图内" % [id, p])
		var path := PathCurve.new(pts)
		for i in m.slots.size():
			var gap := path.closest(m.slots[i]).y
			check(gap >= 90.0 and gap <= 200.0, "%s 鼎位 %s 离路 %.0f（应在 90–200）" % [id, m.slots[i], gap])
			for j in range(i + 1, m.slots.size()):
				check(m.slots[i].distance_to(m.slots[j]) >= 200.0, "%s 鼎位 %d、%d 不挤在一起" % [id, i, j])


func test_battle_for_node_is_deterministic_and_mirrors() -> void:
	var run := RunState.new_run(123, [&"jingwei"] as Array[StringName])
	var seen := {}
	for n in run.map.nodes:
		if not (n.type in [MapNode.Type.BATTLE, MapNode.Type.ELITE, MapNode.Type.BOSS]):
			continue
		var a := RunRules.battle_for_node(run, lib, n.id)
		var b := RunRules.battle_for_node(run, lib, n.id)
		check(a.map_id != &"", "节点 %d 套上了地图" % n.id)
		check_eq(a.map_id, b.map_id, "同种子同节点抽到同一张图")
		check_eq(a.mirrored, b.mirrored)
		check_eq(a.path_points, b.path_points)
		var m: BattleMapDef = lib.maps[a.map_id]
		check_eq(m.region, run.region(), "地图属于本州")
		check_eq(m.boss, n.type == MapNode.Type.BOSS, "首领战用首领地图")
		var want := m.slots[0]
		if n.layout() != MapNode.Layout.SINGLE:
			var plain := RunRules.apply_map(lib.battles[a.id], m, false)
			RunRules._apply_routes(plain, n.layout())
			want = plain.slots[0]
			check_eq(a.branches, b.branches, "分路可复现")
			check(a.fords.is_empty(), "多路不继承旧河段")
		if a.mirrored:
			want.x = m.size.x - want.x
		check_eq(a.slots[0], want, "镜像时鼎位左右翻转")
		check_eq(a.waves, (lib.battles[a.id] as BattleDef).waves, "波次照旧")
		seen[a.mirrored] = true
		if n.type != MapNode.Type.BOSS:
			seen[a.map_id] = true
	check(seen.has(true) and seen.has(false), "有镜像也有不镜像的")
	check(seen.size() >= 4, "一州里抽到了好几张不同的图")


func test_adjacent_layers_use_different_maps() -> void:
	var run := RunState.new_run(321, [&"jingwei"] as Array[StringName])
	var n := lib.maps_for(run.region(), false).size()
	var by_layer := {}
	for node in run.map.nodes:
		if node.type in [MapNode.Type.BATTLE, MapNode.Type.ELITE]:
			by_layer[node.layer] = RunRules.battle_for_node(run, lib, node.id).map_id
	for layer: int in by_layer:
		for d in range(1, n):
			if by_layer.has(layer + d):
				check(by_layer[layer] != by_layer[layer + d], "第 %d 层和第 %d 层不是同一张图" % [layer, layer + d])
