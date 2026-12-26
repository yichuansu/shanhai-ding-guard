extends TestCase

var lib := ContentLibrary.load_from()


func _run() -> RunState:
	return RunState.new_run(123, [&"jingwei", &"bifang"], &"zhudingjiang")


func test_routes_have_exits_and_landmarks() -> void:
	for i in 60:
		var m := RunMap.generate(RngStream.new(i))
		for row in 3:
			for layer in 5:
				var n := m.nodes[m.layers[layer][row]]
				check_eq(int(n.route), row + 1)
				check(n.next.has(m.layers[layer + 1][row]), "可直行")
			check(m.nodes[m.layers[5][row]].next.has(m.layers[6][0]), "路线汇合")
		check(m.nodes[m.layers[5][1]].phantom, "征伐终点")
		check_eq(m.nodes[m.layers[4][1]].next.size(), 3, "可绕行幻影")
		check(m.nodes[m.layers[1][2]].nest and m.nodes[m.layers[4][2]].nest, "两次兽巢")
		check_eq(m.nodes[m.layers[5][2]].type, MapNode.Type.FORGE)


func test_legacy_and_treasure_save() -> void:
	var run := _run()
	var old := run.to_dict()
	old.erase("use_routes")
	var legacy := RunState.from_dict(old)
	var expected := RunMap.legacy(legacy.map_rng())
	check(not legacy.use_routes, "旧存档保持原路线")
	for node in legacy.map.nodes:
		check_eq(node.next, expected.nodes[node.id].next)
		check_eq(node.type, expected.nodes[node.id].type)
	legacy.advance_act()
	check(legacy.use_routes, "下一州启用新图")
	var start := run.available_nodes()[0]
	check(run.enter_node(start), "进入寻宝")
	var restored := RunState.from_dict(run.to_dict())
	check(not restored.enter_node(start), "不能重复领取")
	check_eq(restored.shells, 6)
	check_eq(restored.available_nodes(), run.available_nodes())


func test_nest_and_temporary_seal() -> void:
	var run := _run()
	run.talismans = 0
	var id := run.map.layers[1][2]
	var sim := BattleSim.create(RunRules.battle_for_node(run, lib, id), lib.beasts, lib.chart, run.make_battle_setup(lib, id))
	sim.begin()
	check_eq(sim.talismans, 1)
	var e := EnemyUnit.new()
	e.def = lib.beasts[&"huashe"]
	e.max_hp = 100
	e.hp = 39
	check(sim.can_capture(e), "兽巢提高捕获线")
	sim.enemies.append(e)
	sim.queue_capture(e.id)
	sim.step()
	check_eq(sim.talismans_used, 1)
	check_eq(sim.run_talismans_spent(), 0)
	var reward := RunRules.roll_reward(run, lib, id, [])
	check(reward.options[0] in ["jingwei", "bifang"], "优先提供可合成异兽")


func test_phantom_isolated_from_elite_and_boss() -> void:
	var run := _run()
	for act in 2:
		var id := run.map.layers[5][1]
		var setup := run.make_battle_setup(lib, id)
		var battle := RunRules.battle_for_node(run, lib, id)
		var original := battle.waves[-1].spawns[0].beast_id
		check_near(setup.boss_hp_scale, run.boss_scale() * 0.30)
		check_near(setup.hp_scale, run.difficulty_scale(id) * 1.1)
		setup.ding_hp = 1000
		var sim := BattleSim.create(battle, lib.beasts, lib.chart, setup)
		sim.begin()
		while sim.is_running() and sim.tick < 3000:
			sim.step()
		check(sim.boss_leaked(), "幻影漏过判负")
		check(sim.encountered.has(setup.phantom_id), "本州幻影出现")
		check_eq(battle.waves[-1].spawns[0].beast_id, original)
		var loot := RunRules.roll_reward(run, lib, id, [])
		check("zhangu" in loot.options and "zhanyin" in loot.options, "幻影专属法宝")
		check(&"zhangu" not in RunRules.unowned_relics(run, lib), "普通奖励排除专属法宝")
		check_eq(run.make_battle_setup(lib, run.map.boss_id()).phantom_id, &"")
		if act == 0:
			run.advance_act()
