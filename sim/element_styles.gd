extends RefCounted
## 流派只响应主弹命中。溅射、连雷和灼烧不再次积累次数。
const STYLES := {
	&"mu": ["木·生息", "回复 2 灵气"],
	&"huo": ["火·燎原", "周围敌人受 40% 伤害，已灼烧者受 65%"],
	&"tu": ["土·山垒", "震停周围敌人 0.5 秒，修复受损镇守 8% 生命"],
	&"jin": ["金·引雷", "跳向两敌，各造成 65% 伤害；无目标则追击原敌"],
	&"shui": ["水·凝霜", "周围减速 35% 持续 2 秒，已减速者冻结 1 秒"],
}
const MASTERY := &"mastery"
const RADIUS := 145.0


static func matches(inst: BeastInstance, element: StringName, beasts: Dictionary) -> bool:
	var learned: BeastDef = beasts.get(inst.learned)
	return beasts[inst.beast_id].element == element or (learned != null and learned.element == element)


static func offers(roster: Array[BeastInstance], beasts: Dictionary, chosen: Array[StringName], neutral: Array, rng: RngStream, deployed: Dictionary) -> Array:
	var field := []
	var bench := []
	for element in Elements.ALL:
		if element in chosen:
			continue
		var available := false
		for inst in roster:
			if matches(inst, element, beasts):
				available = true
				break
		if not available:
			continue
		for t: TowerUnit in deployed.values():
			if matches(t.instance, element, beasts):
				field.append(element)
				break
		if element not in field:
			bench.append(element)
	for id in chosen:
		neutral.erase(id)
	rng.shuffle(field)
	rng.shuffle(bench)
	rng.shuffle(neutral)
	var options := []
	if not chosen.is_empty() and STYLES.has(chosen[0]):
		options.append(MASTERY)
	options.append_array(field)
	options.append_array(bench)
	options.resize(mini(2, options.size()))
	options.append_array(neutral)
	return options.slice(0, 3)


static func trigger(sim: BattleSim, element: StringName, target: EnemyUnit, p: Projectile) -> void:
	var pos := p.position
	var arcs := PackedVector2Array()
	match element:
		Elements.MU:
			sim.spirit += 2
		Elements.JIN:
			var seen := [target]
			var origin := pos
			for hop in 2:
				var nearest: EnemyUnit
				var best := 230.0
				for enemy in sim.enemies:
					if not enemy.alive or enemy in seen:
						continue
					var distance := sim.enemy_position(enemy).distance_to(origin)
					if distance <= best:
						best = distance
						nearest = enemy
				if nearest == null:
					break
				seen.append(nearest)
				origin = sim.enemy_position(nearest)
				arcs.append(origin)
				nearest.last_hit_uid = p.source.instance.uid
				sim._damage_enemy(nearest, p.damage * 0.65)
			if arcs.is_empty() and target.hp > 0:
				sim._damage_enemy(target, p.damage * 0.65)
		Elements.TU:
			for guard: TowerUnit in sim.towers.values():
				if guard.guard_ready() and guard.guard_hp > 0:
					guard.guard_hp = minf(guard.guard_hp_max, guard.guard_hp + guard.guard_hp_max * 0.08)
	if element in [Elements.HUO, Elements.TU, Elements.SHUI]:
		for enemy in sim.enemies:
			if not enemy.alive or enemy.hp <= 0 or sim.enemy_position(enemy).distance_to(pos) > RADIUS:
				continue
			match element:
				Elements.HUO:
					enemy.last_hit_uid = p.source.instance.uid
					sim._damage_enemy(enemy, p.damage * (0.65 if enemy.burn_ticks > 0 else 0.4))
				Elements.TU:
					if enemy.def.rarity != BeastDef.Rarity.BOSS:
						enemy.frozen_ticks = maxi(5, enemy.frozen_ticks)
				Elements.SHUI:
					if enemy.slow_ticks > 0 and enemy.def.rarity != BeastDef.Rarity.BOSS:
						enemy.frozen_ticks = maxi(10, enemy.frozen_ticks)
					enemy.slow_multiplier = minf(enemy.slow_multiplier, 0.65) if enemy.slow_ticks > 0 else 0.65
					enemy.slow_ticks = maxi(enemy.slow_ticks, 20)
	sim.events.append({"type": "style", "element": element, "position": pos, "arcs": arcs})
