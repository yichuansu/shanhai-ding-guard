extends TestCase


func test_trial_scope() -> void:
	var lib := ContentLibrary.load_from()
	for b: BattleDef in lib.battles.values():
		check(b.trial_enabled, b.display_name)
		var boss := b.kind == BattleDef.Kind.BOSS
		check_eq(b.waves.size(), 6 if boss else 5)
		check(b.spirit_income_interval_ticks > 10, b.display_name)
		for i in b.waves.size():
			var wave := b.waves[i]
			check_eq(not wave.description().is_empty(), i in [2, 3, 4], b.display_name)
			if i in [2, 3, 4]:
				check(wave.bonus_percent > 0, b.display_name)


func test_new_trial_windows_and_boss_health() -> void:
	var lib := ContentLibrary.load_from()
	for b: BattleDef in lib.battles.values():
		var setup := Fixtures.setup([] as Array[StringName], 1000)
		var sim := BattleSim.create(b, lib.beasts, lib.chart, setup)
		sim.begin()
		var boss_seen := false
		while sim.is_running() and sim.tick < 3000:
			var offers := sim.trial_offers()
			if not offers.is_empty():
				check_eq(offers.size(), 3)
				check(sim.choose_trial(offers[0], true), b.display_name)
			sim.step()
			for event in sim.events:
				if event.type != "spawned":
					continue
				var e := sim.enemy_by_id(event.enemy_id)
				if e != null and e.def.rarity == BeastDef.Rarity.BOSS:
					check_eq(e.max_hp, e.def.max_hp, b.display_name)
					boss_seen = true
		check_eq(sim.challenged, [3, 5], b.display_name)
		check_eq(boss_seen, b.kind == BattleDef.Kind.BOSS, b.display_name)


func test_speed_changes_at_half_hp() -> void:
	var wave := WaveDef.new()
	wave.bonus_percent = 40
	wave.trait_id = WaveDef.Trait.CHARGE
	check_near(wave.speed_factor(true), 1.4)
	check_near(wave.speed_factor(false), 1.0)
	wave.trait_id = WaveDef.Trait.RUSH
	check_near(wave.speed_factor(true), 1.0)
	check_near(wave.speed_factor(false), 1.4)


func test_trial_choices_and_rewards() -> void:
	var lib := ContentLibrary.load_from()
	var b: BattleDef = lib.battles[&"jizhou_b01"]
	var setup := Fixtures.setup([&"bifang", &"lili"])
	setup.ding_hp = 1000
	setup.ding_max = 1000
	var sim := BattleSim.create(b, lib.beasts, lib.chart, setup)
	sim.begin()
	var rewards := 0
	var previous: StringName
	while sim.is_running() and sim.tick < 5000:
		var offers := sim.trial_offers()
		if not offers.is_empty():
			check_eq(offers.size(), 3)
			check_eq(offers, sim.trial_offers())
			check(previous not in offers, "不重复已选鼎铭")
			check(not sim.choose_trial(&"invalid", true), "拒绝非法选择")
			previous = offers[0]
			check(sim.choose_trial(previous, true), "允许引劫")
			check(not sim.choose_trial(previous, true), "每波只能选一次")
			sim.queue_call_wave()
		sim.step()
		for event in sim.events:
			if event.type == "trial_reward":
				rewards += event.amount
	check_eq(sim.challenged, [3, 5])
	check_eq(rewards, 16)
	check_eq(sim.shells_earned, 16, "未部署时只有引劫奖励")
