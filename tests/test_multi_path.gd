extends TestCase

var lib := ContentLibrary.load_from()


func _sim(four: bool) -> BattleSim:
	var run := RunState.new_run(1000, [&"lili", &"jingwei"], &"zhudingjiang")
	var id := run.map.layers[3 if four else 0][1]
	var setup := run.make_battle_setup(lib,id)
	setup.ding_hp = 500
	setup.ding_max = 500
	var battle := RunRules.battle_for_node(run,lib,id)
	var sim := BattleSim.create(battle,lib.beasts,lib.chart,setup)
	sim.begin()
	return sim


func test_lanes_and_shared_ding() -> void:
	for four in [false,true]:
		var sim := _sim(four)
		check_eq(sim.paths.size(), 4 if four else 2)
		var counts := {}
		var expected := 0
		var damage := 0
		for road in sim.paths:
			check_eq(road.points[-1],sim.path.points[-1])
		for w in sim.battle.waves:
			for entry in w.spawns:
				expected += entry.count
				damage += entry.count * lib.beasts[entry.beast_id].leak_damage
		while sim.is_running() and sim.tick < 5000:
			sim.step()
			for ev in sim.events:
				if ev.type == "spawned":
					var e := sim.enemy_by_id(ev.enemy_id)
					var key := Vector2i(e.wave_index,e.lane)
					counts[key] = counts.get(key,0) + 1
					expected -= 1
		check_eq(expected,0,"不复制怪物")
		check_eq(sim.ding_hp,500-damage,"各路漏怪只扣一次")
		check_eq(sim.outcome,BattleSim.Outcome.WON)
		var pattern := [[0],[1],[0,1],[2,3],[0,1,2,3]] if four else [[0,1],[0,1],[0,1],[0,1],[0,1]]
		for w in pattern.size():
			for lane in sim.paths.size():
				check_eq(counts.has(Vector2i(w,lane)),lane in pattern[w],"出怪方向")


func test_guard_shared_capacity_and_branch_isolation() -> void:
	var sim := _sim(false)
	sim.queue_deploy(1,0)
	sim.step()
	var guard: TowerUnit = sim.towers[0]
	check_eq(guard.lane_blocks.size(),2)
	check(sim.paths[0].position_at(guard.lane_blocks[0]).distance_to(sim.paths[1].position_at(guard.lane_blocks[1])) < 1, "合流后同一处拦截")
	var shared := sim.path.position_at(guard.lane_blocks[0] + 12)
	check(sim.queue_guard(0, shared), "手动指定合流路段")
	sim.step()
	check_eq(guard.lane_blocks.size(), 2, "合流驻守仍拦截两路")
	check_near(guard.block_distance, guard.auto_blocks[0] + 12, 0.1)
	for i in guard.block_capacity()+1:
		var lane := i % 2
		var enemy := EnemyUnit.new()
		enemy.def = lib.beasts[&"dingsha_tu"]
		enemy.id = 700+i
		enemy.lane = lane
		enemy.distance = guard.lane_blocks[lane]-0.1
		sim.enemies.append(enemy)
	sim.step()
	check_eq(guard.blocked.size(),guard.block_capacity())
	check_eq(sim.enemies[1].blocked_by,0,"第二路也能被拦截")
	check_eq(sim.enemies[-1].blocked_by,-1,"两路共用容量")
	sim.queue_recall(0)
	sim.queue_deploy(1,2)
	sim.step()
	check_eq(sim.towers[2].lane_blocks.size(),1,"分支上的守卫只守近路")
	check_eq(sim.enemies[0].blocked_by,-1)


func test_target_uses_remaining_distance() -> void:
	var sim := _sim(true)
	sim.queue_deploy(2,0)
	sim.step()
	var t: TowerUnit = sim.towers[0]
	for lane in [0,2]:
		var enemy := EnemyUnit.new()
		enemy.def = lib.beasts[&"dingsha_tu"]
		enemy.lane = lane
		enemy.distance = sim.paths[lane].length - (125 if lane == 0 else 45)
		sim.enemies.append(enemy)
	check(sim.enemies[0].distance > sim.enemies[1].distance, "长路已走更远")
	check_eq(sim._pick_target(t),sim.enemies[1],"优先处理离鼎更近的敌人")
