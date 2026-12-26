extends SceneTree
## 整局模拟：自动玩家从开局一路打到首领（或鼎破），检验流程和整局难度曲线。
##   godot --headless --path . --script res://tools/simulate_runs.gd
##   godot --headless --path . --script res://tools/simulate_runs.gd -- --matrix
## --matrix：守鼎人 × 开局阵容交叉对照，用来分辨强弱来自守鼎人本身还是开局阵容。
##
## 策略（偏保守的普通玩家）：路线上优先战斗和精英以外的节点各走一点；战斗用 AutoPlayer；
## 奖励选第一个；集市先买异兽再买法宝；炼鼎能融合就融合、否则升阶；奇遇选第一个；祭祀残血修鼎、否则加固。

## --route=1/2/3 分别直走寻宝、征伐、御兽。--quick 每名守鼎人只跑三个种子。
var _route := 0
var _seeds := 20

## 诊断：进各州首领战时的铜鼎耐久、首领本体是否漏到鼎前。
var _boss_entry: Dictionary = {}
var _boss_leaks: Dictionary = {}
## 各地图：[场数, 掉鼎合计, 输的场数]，看哪张图偏难偏易
var _map_stats: Dictionary = {}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg == "--quick":
			_seeds = 3
		if arg.begins_with("--route="):
			_route = int(arg.trim_prefix("--route="))
	if _route in [1, 2, 3]:
		print(MapNode.TITLES[_route])
	var lib := ContentLibrary.load_from()
	if OS.get_cmdline_user_args().has("--matrix"):
		_matrix(lib)
		quit()
		return
	print("守鼎人\t通关\t平均到达层\t平均最终阵容\t平均剩余鼎\t死在")
	for kid in lib.keeper_ids():
		var wins := 0
		var layers := 0
		var roster := 0
		var ding := 0
		var deaths := {}
		var learned := 0
		for s in _seeds:
			var result := _play(lib, kid, 1000 + s)
			learned += int(result["learned"])
			if result["won"]:
				wins += 1
				ding += int(result["ding"])
			else:
				var where: String = result["died_at"]
				deaths[where] = int(deaths.get(where, 0)) + 1
			layers += int(result["layer"])
			roster += int(result["roster"])
		var diag := PackedStringArray()
		for region: String in _boss_entry:
			var entries: Array = _boss_entry[region]
			var total := 0
			for v: int in entries:
				total += v
			diag.append("进%s首领 %d 次、平均鼎 %.1f、首领漏到鼎前 %d 次" % [region, entries.size(), float(total) / maxi(entries.size(), 1), int(_boss_leaks.get(region, 0))])
		diag.append("局末平均习得 %.1f 只" % (float(learned) / _seeds))
		_boss_entry.clear()
		_boss_leaks.clear()
		print("%s\t%d/%d\t%.1f\t%.1f\t%.1f\t%s\n    %s" % [(lib.keepers[kid] as KeeperDef).display_name, wins, _seeds,
			float(layers) / _seeds, float(roster) / _seeds, float(ding) / maxi(wins, 1), str(deaths), "；".join(diag)])
	var ids := _map_stats.keys()
	ids.sort()
	var parts := PackedStringArray()
	for id: String in ids:
		var st: Array = _map_stats[id]
		parts.append("%s %d 场掉鼎 %.2f 输 %d" % [id, st[0], float(st[1]) / st[0], st[2]])
	print("各地图（全部守鼎人）：" + "；".join(parts))
	quit()


func _matrix(lib: ContentLibrary) -> void:
	var ids := lib.keeper_ids()
	var header := "守鼎人＼开局阵容"
	for rid in ids:
		header += "\t%s的阵容" % (lib.keepers[rid] as KeeperDef).display_name
	print(header)
	for kid in ids:
		var line := (lib.keepers[kid] as KeeperDef).display_name
		for rid in ids:
			var wins := 0
			for s in _seeds:
				if _play(lib, kid, 1000 + s, (lib.keepers[rid] as KeeperDef).starting_beasts)["won"]:
					wins += 1
			line += "\t%d/%d" % [wins, _seeds]
		print(line)


func _play(lib: ContentLibrary, keeper_id: StringName, seed_value: int, roster_override: Array[StringName] = []) -> Dictionary:
	var keeper: KeeperDef = lib.keepers[keeper_id]
	var start: Array[StringName] = roster_override if not roster_override.is_empty() else keeper.starting_beasts
	var run := RunState.new_run(seed_value, start, keeper_id, keeper.starting_talismans)
	var unlocked: Array[StringName] = start.duplicate()
	var rng := RngStream.new(seed_value).derive("route")
	var layer := 0
	while not run.finished:
		var options := run.available_nodes()
		if options.is_empty():
			break
		var node_id := options[rng.next_int(0, options.size() - 1)]
		if _route != 0:
			for candidate in options:
				if run.map.nodes[candidate].route == _route:
					node_id = candidate
					break
		run.enter_node(node_id)
		var node := run.map.nodes[node_id]
		layer = node.layer + run.act * (run.map.layers.size() - 1)
		match node.type:
			MapNode.Type.BATTLE, MapNode.Type.ELITE, MapNode.Type.BOSS:
				var summary := _battle(lib, run, node_id)
				for id: StringName in summary["captured"]:
					if not unlocked.has(id):
						unlocked.append(id)
				RunRules.apply_battle_result(run, lib, node_id, summary, unlocked)
				while not run.pending_learn.is_empty():
					Learning.resolve_offer(run, lib, false)
				if not run.pending_reward.is_empty():
					RunRules.pick_reward(run, lib, 0, run.roster[0].uid if run.is_roster_full() else -1)
				if run.finished and not run.won:
					return {"won": false, "layer": layer, "roster": run.roster.size(), "died_at": "%s%s" % [Regions.display(Regions.for_act(run.act)), MapNode.DISPLAY[node.type]], "ding": 0, "learned": _learned(run)}
			MapNode.Type.SHOP:
				var offers := RunRules.shop_offers(run, lib, node_id, unlocked)
				for i in offers.size():
					if offers[i]["kind"] in ["beast", "relic"] and run.shells >= int(offers[i]["price"]) and not run.is_roster_full():
						RunRules.buy(run, lib, node_id, i, unlocked)
				if run.ding_hp < run.ding_max - 2:
					RunRules.buy(run, lib, node_id, offers.size() - 1, unlocked)
			MapNode.Type.FORGE:
				var fusions := RunRules.fusion_candidates(run, lib)
				if not fusions.is_empty():
					RunRules.fuse(run, lib, (fusions[0]["recipe"] as FusionRecipe).id)
				else:
					var merges := RunRules.merge_candidates(run)
					if not merges.is_empty():
						RunRules.merge(run, lib, merges[0][0], merges[0][1])
			MapNode.Type.EVENT:
				RunRules.resolve_event(run, lib, node_id, 0)
			MapNode.Type.REST:
				if run.ding_hp <= run.ding_max - RunRules.REST_HEAL:
					RunRules.rest_heal(run)
				else:
					RunRules.rest_fortify(run)
	return {"won": run.won, "layer": layer, "roster": run.roster.size(), "died_at": "", "ding": run.ding_hp, "learned": _learned(run)}


func _learned(run: RunState) -> int:
	return run.roster.filter(func(b: BeastInstance) -> bool: return b.learned != &"").size()


func _battle(lib: ContentLibrary, run: RunState, node_id: int) -> Dictionary:
	var battle := RunRules.battle_for_node(run, lib, node_id)
	var kind := battle.kind
	var setup := run.make_battle_setup(lib, node_id)
	var sim := BattleSim.create(battle, lib.beasts, lib.chart, setup)
	var region := Regions.display(run.region())
	if kind == BattleDef.Kind.BOSS:
		if not _boss_entry.has(region):
			_boss_entry[region] = []
		_boss_entry[region].append(run.ding_hp)
	sim.begin()
	var ap := AutoPlayer.new()
	while sim.is_running() and sim.tick < 30000:
		ap.act(sim)
		sim.step()
		if kind == BattleDef.Kind.BOSS:
			for ev in sim.events:
				if ev["type"] == "leaked" and bool(ev["boss"]):
					_boss_leaks[region] = int(_boss_leaks.get(region, 0)) + 1
	var key := "%s%s" % [battle.map_id, "（首领）" if kind == BattleDef.Kind.BOSS else ""]
	var st: Array = _map_stats.get(key, [0, 0, 0])
	st[0] += 1
	st[1] += setup.ding_hp - maxi(sim.ding_hp, 0)
	st[2] += 0 if sim.outcome == BattleSim.Outcome.WON else 1
	_map_stats[key] = st
	return {"won": sim.outcome == BattleSim.Outcome.WON, "ding_hp": sim.ding_hp, "shells": sim.shells_earned,
		"talismans_spent": sim.run_talismans_spent(), "captured": sim.captured_beasts, "recruited": sim.recruited, "kills": sim.kill_log,
		"leaks": sim.leak_log, "boss_leaked": sim.boss_leaked(), "battle": String(battle.id)}
