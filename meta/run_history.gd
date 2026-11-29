class_name RunHistory
extends RefCounted
## 战绩：每局结束（通关、鼎破或放弃）记一条，战绩界面列出来，并据死因给下一局的建议。
## 借鉴 Shattered Pixel Dungeon 的排行与死因记录：让玩家看清"死在哪、被谁打穿"，下一局换个打法。
##
## 一条记录（存进档案，只用基本类型）：
##   time, seed, keeper, ascension, daily(String，非每日挑战为空), result("won" / "lost" / "abandoned"),
##   act, region, layer（1 起）, roster: [{id, tier, learned}], relics: [id], stats: RunState.stats,
##   defeat: RunState.defeat（败局才有）

const MAX_ENTRIES := 30


static func entry(run: RunState, abandoned: bool = false, daily: String = "") -> Dictionary:
	var roster: Array = []
	for b in run.roster:
		roster.append({"id": String(b.beast_id), "tier": b.tier, "learned": String(b.learned)})
	var layer := 0
	if run.current_node >= 0:
		layer = run.map.nodes[run.current_node].layer + 1
	return {
		"time": int(Time.get_unix_time_from_system()),
		"seed": run.seed_value,
		"keeper": String(run.keeper_id),
		"ascension": run.ascension,
		"daily": daily,
		"result": "abandoned" if abandoned else ("won" if run.won else "lost"),
		"act": run.act,
		"region": String(run.region()),
		"layer": layer,
		"roster": roster,
		"relics": run.relic_ids.map(func(id: StringName) -> String: return String(id)),
		"stats": run.stats.duplicate(),
		"defeat": run.defeat.duplicate(true),
	}


## 鼎耐久损失最多的敌方异兽 id，没有漏怪返回空。
static func top_leaker(e: Dictionary) -> String:
	var leaks: Dictionary = (e.get("defeat", {}) as Dictionary).get("leaks", {})
	var best := ""
	for id: String in leaks:
		if best == "" or int(leaks[id]) > int(leaks[best]) or (int(leaks[id]) == int(leaks[best]) and id < best):
			best = id
	return best


static func headline(lib: ContentLibrary, e: Dictionary) -> String:
	var keeper: KeeperDef = lib.keepers.get(StringName(str(e.get("keeper", ""))))
	var result: String = {"won": "通关", "lost": "鼎破", "abandoned": "放弃"}.get(str(e.get("result", "")), "？")
	var parts := PackedStringArray([result, keeper.display_name if keeper != null else "无守鼎人", "鼎劫 %d" % int(e.get("ascension", 0))])
	if str(e.get("daily", "")) != "":
		parts.append("每日挑战 %s" % e["daily"])
	parts.append(Time.get_datetime_string_from_unix_time(int(e.get("time", 0)) + _tz_offset_seconds(), true).substr(0, 16))
	return " · ".join(parts)


static func where_text(lib: ContentLibrary, e: Dictionary) -> String:
	var region := Regions.display(StringName(str(e.get("region", "jizhou"))))
	match str(e.get("result", "")):
		"won":
			return "九州之鼎已修复 %d 座" % Regions.ORDER.size()
		"abandoned":
			return "止步于%s第 %d 层（放弃）" % [region, int(e.get("layer", 0))]
	var d: Dictionary = e.get("defeat", {})
	var node_name: String = MapNode.DISPLAY.get(int(d.get("node_type", 0)), "战斗")
	var battle: BattleDef = lib.battles.get(StringName(str(d.get("battle", ""))))
	var text := "止步于%s第 %d 层 · %s" % [region, int(e.get("layer", 0)), node_name]
	if battle != null and battle.display_name != "":
		text += "「%s」" % battle.display_name
	return text


static func cause_text(lib: ContentLibrary, e: Dictionary) -> String:
	if str(e.get("result", "")) != "lost":
		return ""
	var d: Dictionary = e.get("defeat", {})
	var leaks: Dictionary = d.get("leaks", {})
	if bool(d.get("boss_leaked", false)):
		for id: String in leaks:
			var def: BeastDef = lib.beasts.get(StringName(id))
			if def != null and def.rarity == BeastDef.Rarity.BOSS:
				return "%s漏到鼎前，鼎当场破裂" % def.display_name
		return "首领漏到鼎前，鼎当场破裂"
	var top := top_leaker(e)
	if top == "":
		return "铜鼎耐久耗尽"
	var total := 0
	for id: String in leaks:
		total += int(leaks[id])
	return "铜鼎被打穿：本场漏怪共损耗 %d 点，其中%s %d 点" % [total, RunRules.beast_name(lib, StringName(top)), int(leaks[top])]


## 按死因给下一局的建议，最多两条。
static func tips(lib: ContentLibrary, e: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if str(e.get("result", "")) != "lost":
		return out
	var d: Dictionary = e.get("defeat", {})
	var top: BeastDef = lib.beasts.get(StringName(top_leaker(e)))
	if bool(d.get("boss_leaked", false)):
		out.append("首领不会被镇守异兽拦下：路线末段多放高伤害的远击异兽，守鼎人技能留到首领进入射程再放。")
	elif top != null and top.rarity == BeastDef.Rarity.MINION:
		out.append("成群的鼎煞漏了过去：范围型异兽（化蛇、獙獙）和溅射、灼烧特性更划算，镇守异兽放在路口拦人。")
	elif top != null and top.move_speed >= 120.0:
		out.append("%s跑得快：用夫诸、軨軨的减速，或把镇守异兽放在它必经的弯道。" % top.display_name)
	if int(d.get("node_type", -1)) == MapNode.Type.ELITE:
		out.append("精英战前先去祭祀修鼎，或在集市补一只主力。")
	var roster: Array = e.get("roster", [])
	if out.size() < 2 and roster.size() < 4:
		out.append("阵容只有 %d 只：多用镇鼎符捕获，奖励尽量不跳过。" % roster.size())
	var learned := roster.filter(func(b: Variant) -> bool: return str((b as Dictionary).get("learned", "")) != "").size()
	if out.size() < 2 and learned == 0:
		out.append("没有异兽习得特性：让同一只异兽反复击败同种敌人，就能学会对方的本事。")
	return out.slice(0, 2)


## 战绩总览：{runs, won, best_layer_by_region..., keeper_wins: {id: n}, top_killer: id, top_killer_count}
static func overview(history: Array) -> Dictionary:
	var won := 0
	var killers := {}
	var keeper_wins := {}
	for e: Dictionary in history:
		if str(e.get("result", "")) == "won":
			won += 1
			var k := str(e.get("keeper", ""))
			keeper_wins[k] = int(keeper_wins.get(k, 0)) + 1
		elif str(e.get("result", "")) == "lost":
			var top := top_leaker(e)
			if top != "":
				killers[top] = int(killers.get(top, 0)) + 1
	var top_killer := ""
	for id: String in killers:
		if top_killer == "" or int(killers[id]) > int(killers[top_killer]) or (int(killers[id]) == int(killers[top_killer]) and id < top_killer):
			top_killer = id
	return {"runs": history.size(), "won": won, "keeper_wins": keeper_wins, "top_killer": top_killer,
		"top_killer_count": int(killers.get(top_killer, 0))}


static func _tz_offset_seconds() -> int:
	return int(Time.get_time_zone_from_system().get("bias", 0)) * 60
