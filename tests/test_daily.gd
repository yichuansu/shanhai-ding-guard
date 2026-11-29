extends TestCase
## 每日挑战：按日期确定配置、同一局人人相同、得分、连续天数、存档。

var lib := ContentLibrary.load_from()


func test_config_is_deterministic_per_date() -> void:
	var a := DailyChallenge.config(lib, "2026-11-29")
	var b := DailyChallenge.config(lib, "2026-11-29")
	check_eq(a, b, "同一天配置相同")
	check(int(a["seed"]) >= 0, "种子非负")
	check(lib.keepers.has(a["keeper"]), "守鼎人存在")
	var seeds := {}
	var keepers := {}
	for d in 30:
		var cfg := DailyChallenge.config(lib, Time.get_date_string_from_unix_time(1790000000 + d * 86400))
		seeds[cfg["seed"]] = true
		keepers[cfg["keeper"]] = true
		check(int(cfg["ascension"]) >= DailyChallenge.MIN_ASCENSION and int(cfg["ascension"]) <= DailyChallenge.MAX_ASCENSION, "鼎劫在范围内")
	check_eq(seeds.size(), 30, "每天种子不同")
	check_eq(keepers.size(), lib.keeper_ids().size(), "一个月内三位守鼎人都会轮到")


func test_same_daily_run_for_everyone() -> void:
	var cfg := DailyChallenge.config(lib, "2026-12-01")
	var keeper: KeeperDef = lib.keepers[cfg["keeper"]]
	var a := RunState.new_run(int(cfg["seed"]), keeper.starting_beasts, keeper.id, keeper.starting_talismans, int(cfg["ascension"]))
	var b := RunState.new_run(int(cfg["seed"]), keeper.starting_beasts, keeper.id, keeper.starting_talismans, int(cfg["ascension"]))
	check_eq(a.map.nodes.size(), b.map.nodes.size(), "路线图相同")
	for i in a.map.nodes.size():
		check_eq(a.map.nodes[i].type, b.map.nodes[i].type, "节点 %d 类型相同" % i)
	var node := a.map.layers[0][0]
	# 每日挑战的奖励池固定为全部普通异兽：两个图鉴进度不同的玩家拿到同样的选项
	var pool := lib.common_beast_ids()
	check_eq(RunRules.roll_reward(a, lib, node, pool), RunRules.roll_reward(b, lib, node, pool), "奖励相同")


func test_score_rewards_progress_and_wins() -> void:
	var run := RunState.new_run(1, [&"jingwei"] as Array[StringName])
	var start := DailyChallenge.score(run)
	run.current_node = run.map.layers[3][0]
	var mid := DailyChallenge.score(run)
	check(mid > start, "走得越远得分越高")
	run.act = 1
	check(DailyChallenge.score(run) > mid, "进下一州更高")
	run.won = true
	run.ding_hp = 5
	var won5 := DailyChallenge.score(run)
	run.ding_hp = 8
	check(DailyChallenge.score(run) > won5, "通关时剩余铜鼎越多越高")
	check(won5 >= 3000, "通关有大额奖励")


func test_profile_daily_streak_best_and_round_trip() -> void:
	var p := Profile.new()
	p.daily["2026-11-27"] = {"result": "lost", "score": 900}
	p.daily["2026-11-28"] = {"result": "won", "score": 5200}
	check_eq(p.daily_streak("2026-11-29"), 2, "今天还没打：从昨天往前数")
	p.daily["2026-11-29"] = {"result": "started", "score": 0}
	check_eq(p.daily_streak("2026-11-29"), 3, "今天打了算上今天")
	p.daily.erase("2026-11-28")
	check_eq(p.daily_streak("2026-11-29"), 1, "断了重新算")
	check_eq(p.best_daily_score(), 900)
	check(p.has_played_daily("2026-11-29"), "今天已挑战")
	var back := Profile.from_dict(JSON.parse_string(JSON.stringify(p.to_dict())))
	check_eq(back.daily.size(), 2, "存档")
	check_eq(DailyChallenge.result_text(back.daily["2026-11-27"]), "鼎破 · 得分 900")


func test_run_daily_field_round_trip_and_history() -> void:
	var run := RunState.new_run(1, [&"jingwei"] as Array[StringName])
	run.daily = "2026-11-29"
	var back := RunState.from_dict(JSON.parse_string(JSON.stringify(run.to_dict())))
	check_eq(back.daily, "2026-11-29")
	var e := RunHistory.entry(back, true)
	check_eq(e["daily"], "2026-11-29", "战绩标明每日挑战")
	check(RunHistory.headline(lib, e).contains("每日挑战"), "标题显示")
	check(DailyChallenge.today().length() == 10, "日期格式 YYYY-MM-DD")
