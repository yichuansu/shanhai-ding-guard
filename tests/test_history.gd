extends TestCase
## 战绩：本局统计、败局现场、死因与建议、档案存取。

var lib := ContentLibrary.load_from()


func _run() -> RunState:
	return RunState.new_run(11, [&"jingwei", &"bifang"] as Array[StringName], &"zhudingjiang")


func _lose(run: RunState, leaks: Dictionary, boss_leaked: bool = false, battle: String = "jizhou_b01") -> void:
	var node := run.map.layers[0][0]
	run.enter_node(node)
	RunRules.apply_battle_result(run, lib, node, {"won": false, "ding_hp": 0, "shells": 4, "talismans_spent": 0,
		"captured": [&"dangkang"] as Array[StringName], "kills": {run.roster[0].uid: {&"dingsha_tu": 7}},
		"leaks": leaks, "boss_leaked": boss_leaked, "battle": battle}, [] as Array[StringName])


func test_stats_and_defeat_are_recorded() -> void:
	var run := _run()
	_lose(run, {&"dingsha_tu": 6, &"dangkang": 2})
	check(run.finished and not run.won, "败局")
	check_eq(int(run.stats["kills"]), 7)
	check_eq(int(run.stats["captures"]), 1)
	check_eq(int(run.stats["shells"]), 4)
	check_eq(int(run.stats["battles"]), 0, "输的那场不算打赢")
	check_eq(int(run.defeat["node_type"]), int(MapNode.Type.BATTLE))
	check_eq(run.defeat["battle"], "jizhou_b01")
	var back := RunState.from_dict(JSON.parse_string(JSON.stringify(run.to_dict())))
	check_eq(int(back.stats["kills"]), 7, "统计存档")
	check_eq(int((back.defeat["leaks"] as Dictionary)["dingsha_tu"]), 6, "败局现场存档")


func test_entry_cause_and_tips_for_minion_leak() -> void:
	var run := _run()
	_lose(run, {&"dingsha_tu": 6, &"dangkang": 2})
	var e := RunHistory.entry(run)
	check_eq(e["result"], "lost")
	check_eq(int(e["layer"]), 1, "第 1 层")
	check_eq(RunHistory.top_leaker(e), "dingsha_tu")
	check(RunHistory.where_text(lib, e).contains("冀州第 1 层"), RunHistory.where_text(lib, e))
	var cause := RunHistory.cause_text(lib, e)
	check(cause.contains("共损耗 8 点") and cause.contains("鼎煞（土） 6 点"), cause)
	var tips := RunHistory.tips(lib, e)
	check(tips.size() >= 1 and tips.size() <= 2, "一到两条建议")
	check(tips[0].contains("范围型"), "鼎煞成群 → 推荐范围型")
	check(RunHistory.headline(lib, e).contains("铸鼎匠"), "标题有守鼎人")


func test_boss_leak_cause() -> void:
	var run := _run()
	_lose(run, {&"xiangliu": 10}, true, "jizhou_boss")
	var e := RunHistory.entry(run)
	check(RunHistory.cause_text(lib, e).contains("相柳漏到鼎前"), RunHistory.cause_text(lib, e))
	check(RunHistory.tips(lib, e)[0].contains("首领"), "首领漏怪的建议")


func test_won_and_abandoned_entries_have_no_cause() -> void:
	var run := _run()
	run.won = true
	run.finished = true
	var e := RunHistory.entry(run)
	check_eq(RunHistory.cause_text(lib, e), "")
	check(RunHistory.tips(lib, e).is_empty(), "通关不给建议")
	var a := RunHistory.entry(_run(), true)
	check_eq(a["result"], "abandoned")
	check(RunHistory.where_text(lib, a).contains("放弃"), "放弃标明")


func test_profile_history_round_trip_and_cap() -> void:
	var p := Profile.new()
	for i in RunHistory.MAX_ENTRIES + 5:
		var run := _run()
		run.seed_value = i
		p.record_run(RunHistory.entry(run, true))
	check_eq(p.history.size(), RunHistory.MAX_ENTRIES, "只留最近若干局")
	check_eq(int(p.history[0]["seed"]), RunHistory.MAX_ENTRIES + 4, "新的在前")
	var back := Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))
	check_eq(back.history.size(), RunHistory.MAX_ENTRIES, "档案存取")
	check(Profile.from_dict({"schema": 1}).history.is_empty(), "旧档没有战绩也能读")


func test_overview_counts() -> void:
	var lost1 := _run()
	_lose(lost1, {&"dingsha_tu": 6})
	var lost2 := _run()
	_lose(lost2, {&"dingsha_tu": 3, &"huashe": 1})
	var won := _run()
	won.won = true
	won.finished = true
	var o := RunHistory.overview([RunHistory.entry(won), RunHistory.entry(lost1), RunHistory.entry(lost2)])
	check_eq(int(o["runs"]), 3)
	check_eq(int(o["won"]), 1)
	check_eq(o["top_killer"], "dingsha_tu")
	check_eq(int(o["top_killer_count"]), 2)
	check_eq(int((o["keeper_wins"] as Dictionary)["zhudingjiang"]), 1)
