class_name Learning
extends RefCounted
## 异兽习得：我方异兽对同一种敌方异兽打出足够多次致命一击后，学会对方的"见则"特性（BeastDef.traits 的第一条）。
## 借鉴 Brogue 的盟友吸收能力：每只异兽的成长取决于它打过谁，同种异兽也会各不相同。
##
## 规则：
##   - 只有普通、精英异兽的特性可以习得（鼎煞、首领没有可学的特性）。
##   - 每只异兽同时只带一种习得特性。还没习得时，先达标的那种自动生效；
##     已经习得后仍会继续累计别的种类，达标时生成一个待选项（RunState.pending_learn），由玩家决定换不换。
##     选"换"：改学新的，进度清空；选"不换"：保留原来的，只清掉这一种的进度（以后可以重新攒）。
##   - 不能向同种异兽学，也不能学自己已有的同类效果（op 相同），避免叠成同一种东西。
##   - 合成升阶时保留两只里已有的习得，炼鼎融合出的新异兽从零开始。

const KILLS_TO_LEARN := {BeastDef.Rarity.COMMON: 2, BeastDef.Rarity.ELITE: 1}


## 这种敌方异兽能被学到的特性，没有返回 null。
static func teachable_trait(def: BeastDef) -> EffectDef:
	if def == null or not KILLS_TO_LEARN.has(def.rarity) or def.traits.is_empty():
		return null
	return def.traits[0]


static func kills_needed(def: BeastDef) -> int:
	return int(KILLS_TO_LEARN.get(def.rarity, 0)) if def != null else 0


static func can_learn_from(beasts: Dictionary, inst: BeastInstance, source_id: StringName) -> bool:
	if source_id == inst.beast_id or source_id == inst.learned:
		return false
	var eff := teachable_trait(beasts.get(source_id))
	var own: BeastDef = beasts.get(inst.beast_id)
	if eff == null or own == null:
		return false
	for t in own.traits:
		if t.op == eff.op:
			return false
	return true


## 战斗里这只异兽实际生效的特性：自身特性 + 习得的那一条。
static func effective_traits(beasts: Dictionary, inst: BeastInstance) -> Array[EffectDef]:
	var own: BeastDef = beasts.get(inst.beast_id)
	var out: Array[EffectDef] = []
	if own != null:
		out.append_array(own.traits)
	if inst.learned != &"":
		var eff := teachable_trait(beasts.get(inst.learned))
		if eff != null:
			out.append(eff)
	return out


## 把一场战斗的击杀记录（uid -> {敌方 id: 次数}）记到阵容上。还没习得的达标即习得；
## 已经习得的达标时加入 run.pending_learn 等玩家选择（每只每场最多一个）。返回结算文字。
static func apply_kills(run: RunState, lib: ContentLibrary, kill_log: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	for inst in run.roster:
		var log: Dictionary = kill_log.get(inst.uid, {})
		if log.is_empty() or has_offer(run, inst.uid):
			continue
		var ids: Array = log.keys()
		ids.sort_custom(func(x: StringName, y: StringName) -> bool: return String(x) < String(y))
		for id: StringName in ids:
			if can_learn_from(lib.beasts, inst, id):
				inst.kills[id] = int(inst.kills.get(id, 0)) + int(log[id])
		var ready: Array[StringName] = []
		for id: StringName in inst.kills:
			if int(inst.kills[id]) >= kills_needed(lib.beasts.get(id)):
				ready.append(id)
		if ready.is_empty():
			continue
		# 同场多种达标时，取超出门槛比例最高的，再按 id 定序，保证可复现。
		ready.sort_custom(func(a: StringName, b: StringName) -> bool:
			var ra := float(inst.kills[a]) / kills_needed(lib.beasts[a])
			var rb := float(inst.kills[b]) / kills_needed(lib.beasts[b])
			return ra > rb or (ra == rb and String(a) < String(b)))
		var src: BeastDef = lib.beasts[ready[0]]
		if inst.learned == &"":
			inst.learned = ready[0]
			inst.kills.clear()
			lines.append("%s 屡败%s，习得「%s」" % [RunRules.beast_name(lib, inst.beast_id), src.display_name, teachable_trait(src).description])
		else:
			run.pending_learn.append({"uid": inst.uid, "source": String(ready[0])})
			lines.append("%s 屡败%s，可以改学「%s」，等你决定" % [RunRules.beast_name(lib, inst.beast_id), src.display_name, teachable_trait(src).description])
	return lines


static func has_offer(run: RunState, uid: int) -> bool:
	for o: Dictionary in run.pending_learn:
		if int(o.get("uid", -1)) == uid:
			return true
	return false


## 当前待选的那一项：{inst, source: BeastDef, old: BeastDef}，没有（或异兽已不在阵容）返回空字典。
static func current_offer(run: RunState, lib: ContentLibrary) -> Dictionary:
	while not run.pending_learn.is_empty():
		var o: Dictionary = run.pending_learn[0]
		var inst := run.instance_by_uid(int(o.get("uid", -1)))
		var src: BeastDef = lib.beasts.get(StringName(str(o.get("source", ""))))
		if inst != null and src != null and teachable_trait(src) != null:
			return {"inst": inst, "source": src, "old": lib.beasts.get(inst.learned)}
		run.pending_learn.pop_front()
	return {}


## 处理当前待选项。accept = true 改学新的。返回结算文字。
static func resolve_offer(run: RunState, lib: ContentLibrary, accept: bool) -> String:
	var offer := current_offer(run, lib)
	if offer.is_empty():
		return ""
	run.pending_learn.pop_front()
	var inst: BeastInstance = offer["inst"]
	var src: BeastDef = offer["source"]
	var old: BeastDef = offer["old"]
	var name := RunRules.beast_name(lib, inst.beast_id)
	var old_text := teachable_trait(old).description if old != null and teachable_trait(old) != null else ""
	if accept:
		inst.learned = src.id
		inst.kills.clear()
		return "%s 忘掉「%s」，改学「%s」" % [name, old_text, teachable_trait(src).description]
	inst.kills.erase(src.id)
	return "%s 保留「%s」" % [name, old_text]


## 合成升阶：保留已有的习得（两只都有时保留留下的那只的），击杀进度合并。
static func merge_into(a: BeastInstance, b: BeastInstance) -> void:
	if a.learned == &"" and b.learned != &"":
		a.learned = b.learned
	for id: StringName in b.kills:
		a.kills[id] = int(a.kills.get(id, 0)) + int(b.kills[id])
	a.kills.erase(a.learned)


## 卡片 / 提示用：习得的特性，以及离下一次习得最近的进度。没有可显示的返回空串。
static func describe(lib: ContentLibrary, inst: BeastInstance) -> String:
	var lines := PackedStringArray()
	if inst.learned != &"":
		var src: BeastDef = lib.beasts.get(inst.learned)
		var eff := teachable_trait(src)
		if eff != null:
			lines.append("习得（%s）：%s" % [src.display_name, eff.description])
	var progress := _progress_text(lib, inst)
	if progress != "":
		lines.append(progress if inst.learned == &"" else progress.replace("习得进度", "改学进度"))
	return "\n".join(lines)


static func _progress_text(lib: ContentLibrary, inst: BeastInstance) -> String:
	var best: StringName = &""
	var best_ratio := 0.0
	for id: StringName in inst.kills:
		var need := kills_needed(lib.beasts.get(id))
		if need <= 0:
			continue
		var ratio := float(inst.kills[id]) / need
		if ratio > best_ratio or (ratio == best_ratio and best != &"" and String(id) < String(best)):
			best = id
			best_ratio = ratio
	if best == &"":
		return ""
	return "习得进度：击败%s %d/%d" % [lib.beasts[best].display_name, int(inst.kills[best]), kills_needed(lib.beasts[best])]


## 名字后面的短标记，例如"·悟当康"；没习得返回空串。
static func short_tag(lib: ContentLibrary, inst: BeastInstance) -> String:
	if inst.learned == &"":
		return ""
	var src: BeastDef = lib.beasts.get(inst.learned)
	return "·悟" + (src.display_name if src != null else String(inst.learned))
