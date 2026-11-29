extends TestCase
## 异兽习得：击杀记账、达标习得、规则限制、存档、合成、战斗里生效。

var lib := ContentLibrary.load_from()


func _summary(kills: Dictionary) -> Dictionary:
	return {"won": true, "ding_hp": 10, "shells": 0, "talismans_spent": 0, "captured": [] as Array[StringName], "kills": kills}


func _run() -> RunState:
	return RunState.new_run(3, [&"jingwei", &"bifang"] as Array[StringName])


func test_kills_accumulate_then_learn() -> void:
	var run := _run()
	var jw := run.roster[0]
	var node := run.map.layers[0][0]
	run.enter_node(node)
	RunRules.apply_battle_result(run, lib, node, _summary({jw.uid: {&"dangkang": 1}}), [] as Array[StringName])
	check_eq(jw.learned, &"", "1/2 还没学会")
	check_eq(int(jw.kills[&"dangkang"]), 1)
	check(Learning.describe(lib, jw).contains("1/2"), "显示进度")
	run.pending_reward = {}
	var lines := RunRules.apply_battle_result(run, lib, node, _summary({jw.uid: {&"dangkang": 1}}), [] as Array[StringName])
	check_eq(jw.learned, &"dangkang", "跨场累计到 2 次学会")
	check(jw.kills.is_empty(), "学会后清空进度")
	check("".join(lines).contains("习得"), "结算里提示")
	check(Learning.describe(lib, jw).contains("当康"), "描述里有来源")
	check_eq(Learning.short_tag(lib, jw), "·悟当康")


func test_elite_needs_fewer_kills_and_one_slot_only() -> void:
	var run := _run()
	var jw := run.roster[0]
	Learning.apply_kills(run, lib, {jw.uid: {&"zhuyan": 1}})
	check_eq(jw.learned, &"zhuyan", "精英一次就学会")
	var lines := Learning.apply_kills(run, lib, {jw.uid: {&"dangkang": 20}})
	check_eq(jw.learned, &"zhuyan", "已习得时不会自动替换")
	check_eq(run.pending_learn.size(), 1, "生成一个待选项")
	check("".join(lines).contains("等你决定"), "结算提示待选")


func test_rules_exclude_untrainable_sources() -> void:
	var run := _run()
	var jw := run.roster[0]
	var bf := run.roster[1]
	Learning.apply_kills(run, lib, {jw.uid: {&"dingsha_tu": 50, &"xiangliu": 3, &"lili": 20, &"jingwei": 20}})
	check_eq(jw.learned, &"", "鼎煞、首领、无特性的、同种的都学不到")
	check(jw.kills.is_empty(), "也不记进度")
	# 毕方自带 on_hit/burn，絜钩的特性也是 burn：同类效果不学
	Learning.apply_kills(run, lib, {bf.uid: {&"jiegou": 20}})
	check_eq(bf.learned, &"", "不学自己已有的同类效果")


func test_tie_breaks_are_deterministic() -> void:
	var run := _run()
	var jw := run.roster[0]
	Learning.apply_kills(run, lib, {jw.uid: {&"wenyao": 2, &"dangkang": 2}})
	check_eq(jw.learned, &"dangkang", "同比例按 id 排序")
	var run2 := _run()
	Learning.apply_kills(run2, lib, {run2.roster[0].uid: {&"wenyao": 2, &"zhuyan": 3}})
	check_eq(run2.roster[0].learned, &"zhuyan", "超出门槛比例高的优先")


func test_save_round_trip_and_merge() -> void:
	var run := _run()
	var jw := run.roster[0]
	jw.kills[&"dangkang"] = 4
	var other := run.add_beast(&"jingwei")
	other.learned = &"zhuyan"
	var back := RunState.from_dict(JSON.parse_string(JSON.stringify(run.to_dict())))
	check_eq(back.roster[0].kills.get(&"dangkang"), 4, "进度存档")
	check_eq(back.roster[2].learned, &"zhuyan", "习得存档")
	var msg := RunRules.merge(back, lib, back.roster[0].uid, back.roster[2].uid)
	check(msg != "", "能合成")
	check_eq(back.roster[0].learned, &"zhuyan", "合成保留习得")
	check_eq(int(back.roster[0].kills.get(&"dangkang", 0)), 4, "合成保留改学进度")
	var old := BeastInstance.from_dict({"uid": 9, "beast_id": "bifang", "tier": 2})
	check_eq(old.learned, &"", "旧存档没有这两个字段也能读")


func test_sim_credits_killing_blow_and_applies_learned_trait() -> void:
	var foe := Fixtures.beast(&"foe", Elements.TU, 30, 60.0)
	var ally := Fixtures.beast(&"ally", Elements.MU)
	ally.damage = 50
	ally.attack_range = 2000.0
	var teacher := Fixtures.beast(&"teacher", Elements.TU)
	var slow := EffectDef.new()
	slow.trigger = &"on_hit"
	slow.op = &"slow"
	slow.amount = 0.5
	slow.duration_ticks = 30
	teacher.traits = [slow]
	var beasts := Fixtures.library([foe, ally, teacher])
	var setup := Fixtures.setup([&"ally"] as Array[StringName])
	var sim := BattleSim.create(Fixtures.straight_battle(&"foe", 4), beasts, ElementChart.new(), setup)
	sim.begin()
	var uid := sim.roster[0].uid
	sim.queue_deploy(uid, 0)
	while sim.is_running():
		sim.step()
	check_eq(sim.outcome, BattleSim.Outcome.WON)
	check_eq(int(sim.kill_log.get(uid, {}).get(&"foe", 0)), 4, "4 次致命一击都记在这只名下")
	# 习得的特性在部署时生效
	var setup2 := Fixtures.setup([&"ally"] as Array[StringName])
	setup2.roster[0].learned = &"teacher"
	var sim2 := BattleSim.create(Fixtures.straight_battle(&"foe", 1), beasts, ElementChart.new(), setup2)
	sim2.begin()
	sim2.queue_deploy(sim2.roster[0].uid, 0)
	sim2.step()
	var t: TowerUnit = sim2.towers[0]
	check(t.traits.has(slow), "部署后带上习得的减速")


func test_real_teachers_exist() -> void:
	var teachable := 0
	for id: StringName in lib.beasts:
		if Learning.teachable_trait(lib.beasts[id]) != null:
			teachable += 1
	check(teachable >= 12, "两州至少 12 种异兽可以教（实际 %d）" % teachable)


func _learned_run() -> RunState:
	var run := _run()
	run.roster[0].learned = &"zhuyan"
	Learning.apply_kills(run, lib, {run.roster[0].uid: {&"dangkang": 2}})
	return run


func test_offer_accept_replaces_trait() -> void:
	var run := _learned_run()
	var jw := run.roster[0]
	var offer := Learning.current_offer(run, lib)
	check_eq((offer["source"] as BeastDef).id, &"dangkang", "待选的是当康")
	check_eq((offer["old"] as BeastDef).id, &"zhuyan", "原来的是朱厌")
	var msg := Learning.resolve_offer(run, lib, true)
	check_eq(jw.learned, &"dangkang", "改学")
	check(jw.kills.is_empty(), "进度清空")
	check(run.pending_learn.is_empty(), "待选处理完")
	check(msg.contains("改学"), msg)


func test_offer_decline_keeps_trait_and_resets_that_progress() -> void:
	var run := _learned_run()
	var jw := run.roster[0]
	jw.kills[&"wenyao"] = 1
	var msg := Learning.resolve_offer(run, lib, false)
	check_eq(jw.learned, &"zhuyan", "保留")
	check(not jw.kills.has(&"dangkang"), "这一种进度清零")
	check_eq(int(jw.kills[&"wenyao"]), 1, "别的进度不动")
	check(msg.contains("保留"), msg)
	check_eq(Learning.resolve_offer(run, lib, true), "", "没有待选时什么都不做")


func test_offer_rules_save_and_cleanup() -> void:
	var run := _learned_run()
	var jw := run.roster[0]
	Learning.apply_kills(run, lib, {jw.uid: {&"wenyao": 5}})
	check_eq(run.pending_learn.size(), 1, "每只同时最多一个待选")
	Learning.apply_kills(run, lib, {jw.uid: {&"zhuyan": 5}})
	check(not jw.kills.has(&"zhuyan"), "不累计已经习得的那种")
	var back := RunState.from_dict(JSON.parse_string(JSON.stringify(run.to_dict())))
	check_eq(back.pending_learn.size(), 1, "待选存档")
	check_eq((Learning.current_offer(back, lib)["source"] as BeastDef).id, &"dangkang")
	back.remove_beast(back.roster[0].uid)
	check(Learning.current_offer(back, lib).is_empty(), "异兽不在阵容了就跳过")
	check(back.pending_learn.is_empty(), "并清掉")
	var lost := _learned_run()
	var node := lost.map.layers[0][0]
	lost.enter_node(node)
	RunRules.apply_battle_result(lost, lib, node, {"won": false, "ding_hp": 0, "shells": 0, "talismans_spent": 0, "captured": [] as Array[StringName]}, [] as Array[StringName])
	check(lost.pending_learn.is_empty(), "鼎破后不再弹待选")
