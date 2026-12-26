extends SceneTree
## 默认复测田野全部双塔站位。-- --maps 改用路线地图、随机镜像和三种波次。
func _initialize() -> void:
	var lib := ContentLibrary.load_from()
	var maps := OS.get_cmdline_user_args().has("--maps")
	for mode in ["旧版60秒", "新版60秒", "鼎铭60秒", "持续升级", "选择鼎铭", "两次引劫"]:
		if OS.get_cmdline_user_args().has("--extra") and mode not in ["鼎铭60秒", "两次引劫"]:
			continue
		var wins := 0
		var clean := 0
		var total := 0
		var hp := 0
		for kid in lib.keeper_ids():
			var k: KeeperDef = lib.keepers[kid]
			for n in 42:
				var seed_id := 1000 + n if maps else 1000
				var run := RunState.new_run(seed_id, k.starting_beasts, kid, k.starting_talismans)
				var node := run.available_nodes()[0]
				var b := RunRules.battle_for_node(run, lib, node) if maps else lib.battles[&"jizhou_b01"].duplicate() as BattleDef
				if mode == "旧版60秒":
					b.trial_enabled = false
					b.spirit_income_interval_ticks = 10
				var setup := run.make_battle_setup(lib, node)
				var sim := BattleSim.create(b, lib.beasts, lib.chart, setup)
				var i := (n / 6) % b.slots.size()
				var j := n % (b.slots.size() - 1)
				if j >= i:
					j += 1
				var ap := AutoPlayer.new()
				ap.trial_enabled = false
				ap.capture_enabled = false
				ap.call_enabled = false
				ap.skill_enabled = false
				sim.begin()
				while sim.is_running() and sim.tick < 30000:
					if mode in ["鼎铭60秒", "选择鼎铭", "两次引劫"]:
						var choices := sim.trial_offers()
						if not choices.is_empty():
							sim.choose_trial(choices[0], mode == "两次引劫")
					if sim.tick < 600 or not mode.ends_with("60秒"):
						if sim.towers.size() < 2:
							var t := sim.roster[sim.towers.size()]
							if sim.spirit >= sim.deploy_cost(t.uid):
								sim.queue_deploy(t.uid, i if sim.towers.is_empty() else j)
						else:
							ap.act(sim)
					sim.step()
				total += 1
				if sim.outcome == BattleSim.Outcome.WON:
					wins += 1
					hp += sim.ding_hp
					if sim.ding_hp == setup.ding_hp:
						clean += 1
		print("%s  胜 %d/%d  无伤 %d  平均剩余鼎 %.2f" % [mode, wins, total, clean, float(hp) / total])
	quit()
