extends TestCase


func _arena(element: StringName, boss := false) -> BattleSim:
	var ally := Fixtures.beast(&"ally", element)
	ally.attack_range = 1000
	ally.projectile_speed = 10000
	if element == Elements.TU:
		ally.guard_hp = 100
	var foe := Fixtures.beast(&"foe", element, 10000, 1)
	if boss:
		foe.rarity = BeastDef.Rarity.BOSS
	var battle := Fixtures.straight_battle(&"foe", 4, 1)
	battle.starting_spirit = 200
	battle.spirit_income_interval_ticks = 0
	var setup := Fixtures.setup([&"ally", &"ally"])
	var formation := FormationDef.new()
	formation.element = element
	formation.tiers = [FormationTier.new()]
	setup.formations = [formation]
	var sim := BattleSim.create(battle, Fixtures.library([ally, foe]), ElementChart.new(), setup)
	sim.inscriptions.append(element)
	sim.begin()
	sim.queue_deploy(1, 0)
	sim.step()
	return sim


func _next_style(sim: BattleSim) -> Dictionary:
	for i in 40:
		sim.step()
		for ev in sim.events:
			if ev.type == "style":
				return ev
	check(false, "没有触发流派")
	return {}


func test_fire_and_metal() -> void:
	var fire := _arena(Elements.HUO)
	while fire.tick < 21:
		fire.step()
	fire.enemies[1].burn_ticks = 5
	_next_style(fire)
	check_eq(fire.tick, 22, "第五次主弹命中")
	check_near(fire.enemies[1].hp, 9993.5)
	check_near(fire.enemies[2].hp, 9996.0)
	check_eq(fire.towers[0].style_hits[Elements.HUO], 0, "范围伤害不再计数")
	var metal := _arena(Elements.JIN)
	var ev := _next_style(metal)
	check_eq(ev.arcs.size(), 2)
	var struck := 0
	for e in metal.enemies:
		if is_equal_approx(e.hp, 9993.5):
			struck += 1
	check_eq(struck, 2, "引雷不重复命中同一只")


func test_water_earth_and_boss() -> void:
	var water := _arena(Elements.SHUI)
	_next_style(water)
	check_eq(water.enemies[0].slow_ticks, 20)
	check_eq(water.enemies[0].frozen_ticks, 0)
	water.enemies[0].slow_ticks = 30
	_next_style(water)
	check_eq(water.enemies[0].frozen_ticks, 10)
	var earth := _arena(Elements.TU)
	earth.towers[0].guard_hp = 50
	_next_style(earth)
	check_near(earth.towers[0].guard_hp, 58)
	check_eq(earth.enemies[0].frozen_ticks, 5)
	for id in [Elements.SHUI, Elements.TU]:
		var boss := _arena(id, true)
		boss.enemies[0].slow_ticks = 50
		_next_style(boss)
		check_eq(boss.enemies[0].frozen_ticks, 0)


func test_wood_evolution_formation_and_mastery() -> void:
	var sim := _arena(Elements.MU)
	var t: TowerUnit = sim.towers[0]
	var before := sim.spirit
	_next_style(sim)
	check_eq(sim.spirit, before + 2)
	check_eq(sim.style_interval(t, Elements.MU), 5)
	sim.queue_deploy(2, 1)
	sim.queue_upgrade(0)
	sim.step()
	check_eq(sim.style_interval(t, Elements.MU), 4)
	sim.queue_upgrade(0, &"burst")
	sim.step()
	check_eq(sim.style_interval(t, Elements.MU), 3)
	var base := sim.tower_damage(t)
	sim.inscriptions.append(&"mastery")
	check_near(sim.tower_damage(t), base * 1.2)
	check_eq(sim.style_interval(t, Elements.MU), 2)
	sim.queue_recall(1)
	sim.step()
	check_eq(sim.style_interval(t, Elements.MU), 3)


func test_learned_style_and_choices() -> void:
	var lib := ContentLibrary.load_from()
	var setup := Fixtures.setup([&"bifang"], 1000)
	setup.roster[0].learned = &"huashe"
	var sim := BattleSim.create(lib.battles[&"jizhou_b01"], lib.beasts, lib.chart, setup)
	sim.begin()
	while sim.tick < 1000 and sim.trial_offers().is_empty():
		sim.step()
	var offers := sim.trial_offers()
	check(Elements.HUO in offers and Elements.SHUI in offers, "本属与习得来源均可选")
	check(sim.choose_trial(Elements.SHUI, false), "选水")
	while sim.tick < 1500 and sim.trial_offers().is_empty():
		sim.step()
	check(&"mastery" in sim.trial_offers(), "可专精")
	check(Elements.HUO in sim.trial_offers(), "可兼修")
	check(sim.choose_trial(Elements.HUO, false), "兼修火")
	check(sim.style_matches(sim.roster[0], Elements.SHUI), "毕方借化蛇触发水系")


func test_solo_lightning_and_no_duplicate_hits() -> void:
	var sim := _arena(Elements.JIN, true)
	while sim.tick < 21:
		sim.step()
	for i in range(1, sim.enemies.size()):
		sim.enemies[i].distance = 600
	var hp := sim.enemies[0].hp
	var ev := _next_style(sim)
	check_eq(ev.arcs.size(), 0)
	check_near(hp - sim.enemies[0].hp, 16.5)
	check_eq(sim.towers[0].style_hits[Elements.JIN], 0)
