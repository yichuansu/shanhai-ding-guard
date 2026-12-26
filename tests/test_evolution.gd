extends TestCase


func _battle(guard := false) -> BattleSim:
	var ally := Fixtures.beast(&"ally", Elements.HUO)
	ally.attack_range = 1000
	if guard:
		ally.guard_hp = 100
		ally.block_count = 1
	var foe := Fixtures.beast(&"foe", Elements.TU, 10000, 1)
	var b := Fixtures.straight_battle(&"foe", 5, 1)
	b.starting_spirit = 100
	b.spirit_income_interval_ticks = 0
	var setup := Fixtures.setup([&"ally"])
	setup.next_uid = 9
	var sim := BattleSim.create(b, Fixtures.library([ally, foe]), ElementChart.new(), setup)
	sim.begin()
	sim.queue_deploy(1, 0)
	sim.step()
	sim.queue_upgrade(0)
	sim.queue_upgrade(0)
	sim.step()
	check_eq(sim.spirit, 85)
	return sim


func test_burst_and_recall() -> void:
	var sim := _battle()
	sim.queue_upgrade(0, &"hold")
	sim.step()
	check_eq(sim.spirit, 85)
	sim.queue_upgrade(0, &"burst")
	sim.step()
	var t: TowerUnit = sim.towers[0]
	check_eq(t.branch, &"burst")
	check_eq(sim.spirit, 67)
	for i in 15:
		sim.step()
	check(sim.enemies[1].hp < sim.enemies[1].max_hp, "震荡命中相邻敌人")
	sim.queue_recall(0)
	sim.queue_deploy(1, 0)
	sim.step()
	check_eq(sim.towers[0].branch, &"")
	check_eq(sim.towers[0].traits.size(), 0)
	check_eq(sim.spirit, 78)


func test_guard_and_strike() -> void:
	var sim := _battle(true)
	sim.queue_upgrade(0, &"hold")
	sim.step()
	var t: TowerUnit = sim.towers[0]
	check_eq(t.block_capacity(), 2)
	check_near(t.guard_hp_max, 297.0)
	var other := _battle()
	other.queue_upgrade(0, &"strike")
	other.step()
	check_near(other.tower_damage(other.towers[0]), 27.6)


func test_capture_immediate_and_refine() -> void:
	var sim := _battle()
	var e := sim.enemies[0]
	e.hp = 500
	sim.queue_capture(e.id)
	sim.queue_capture(e.id, true)
	sim.step()
	check_eq(sim.talismans_used, 1)
	check_eq(sim.roster[1].uid, 9)
	check_eq(sim.spirit, 85)
	sim.queue_deploy(9, 1)
	var next := sim.enemies[0]
	next.hp = 500
	sim.queue_capture(next.id, true)
	sim.step()
	check_eq(sim.towers[1].instance.uid, 9)
	check_eq(sim.spirit, 92)
	check_eq(sim.recruited.size(), 1)
	check_eq(sim.captured_beasts.size(), 2)
	check_eq(sim.talismans_used, 2)


func test_recruit_settlement() -> void:
	var lib := ContentLibrary.load_from()
	for full in [false, true]:
		var run := RunState.new_run(1000, [&"jingwei"], lib.keeper_ids()[0])
		var node := run.available_nodes()[0]
		run.enter_node(node)
		if full:
			run.roster_cap = 1
		var uid := run.make_battle_setup(lib, node).next_uid
		var summary := {"won": true, "captured": [&"bifang", &"lili"], "recruited": [&"bifang"],
			"kills": {uid: {&"huashe": 1}}, "talismans_spent": 2}
		RunRules.apply_battle_result(run, lib, node, summary, [&"jingwei"])
		check_eq(run.stats.captures, 2)
		check_eq(run.roster.size(), 1 if full else 2)
		if not full:
			check_eq(run.roster[1].uid, uid)
			check_eq(run.roster[1].beast_id, &"bifang")
			check_eq(run.roster[1].kills.get(&"huashe", 0), 1)
