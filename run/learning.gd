class_name Learning
extends RefCounted
## 异兽习得：我方异兽对同一种敌方异兽打出足够多次致命一击后，学会对方的"见则"特性（BeastDef.traits 的第一条）。
## 借鉴 Brogue 的盟友吸收能力：每只异兽的成长取决于它打过谁，同种异兽也会各不相同。
##
## 规则：
##   - 只有普通、精英异兽的特性可以习得（鼎煞、首领没有可学的特性）。
##   - 每只异兽只能习得一种，先达标的那种生效；习得后不再累计击杀。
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
	if inst.learned != &"" or source_id == inst.beast_id:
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


## 把一场战斗的击杀记录（uid -> {敌方 id: 次数}）记到阵容上，达标的当场习得。返回结算文字。
static func apply_kills(run: RunState, lib: ContentLibrary, kill_log: Dictionary) -> PackedStringArray:
	var lines := PackedStringArray()
	for inst in run.roster:
		var log: Dictionary = kill_log.get(inst.uid, {})
		if inst.learned != &"" or log.is_empty():
			continue
		var ids: Array = log.keys()
		ids.sort()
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
		inst.learned = ready[0]
		inst.kills.clear()
		var src: BeastDef = lib.beasts[inst.learned]
		lines.append("%s 屡败%s，习得「%s」" % [RunRules.beast_name(lib, inst.beast_id), src.display_name, teachable_trait(src).description])
	return lines


## 合成升阶：保留已有的习得；都没习得就合并击杀进度。
static func merge_into(a: BeastInstance, b: BeastInstance) -> void:
	if a.learned == &"" and b.learned != &"":
		a.learned = b.learned
	if a.learned != &"":
		a.kills.clear()
		return
	for id: StringName in b.kills:
		a.kills[id] = int(a.kills.get(id, 0)) + int(b.kills[id])


## 卡片 / 提示用：习得的特性，或离习得最近的进度。没有可显示的返回空串。
static func describe(lib: ContentLibrary, inst: BeastInstance) -> String:
	if inst.learned != &"":
		var src: BeastDef = lib.beasts.get(inst.learned)
		var eff := teachable_trait(src)
		return "" if eff == null else "习得（%s）：%s" % [src.display_name, eff.description]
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
