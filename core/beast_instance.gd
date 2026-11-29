class_name BeastInstance
extends RefCounted
## 阵容里的一只异兽：引用 BeastDef，加上本局内的阶位与习得的特性（见 run/learning.gd）。

const MAX_TIER := 3

var uid := 0
var beast_id: StringName
var tier := 1
## 从哪种敌方异兽身上习得了特性，空表示还没习得。每只异兽只能习得一种。
var learned: StringName = &""
## 习得之前的击杀进度：敌方异兽 id -> 致命一击次数。习得后清空，不再累计。
var kills: Dictionary = {}


static func make(uid_in: int, beast_id_in: StringName, tier_in: int = 1) -> BeastInstance:
	var b := BeastInstance.new()
	b.uid = uid_in
	b.beast_id = beast_id_in
	b.tier = clampi(tier_in, 1, MAX_TIER)
	return b


func to_dict() -> Dictionary:
	var k := {}
	for id: StringName in kills:
		k[String(id)] = int(kills[id])
	return {"uid": uid, "beast_id": String(beast_id), "tier": tier, "learned": String(learned), "kills": k}


static func from_dict(d: Dictionary) -> BeastInstance:
	var b := make(int(d.get("uid", 0)), StringName(str(d.get("beast_id", ""))), int(d.get("tier", 1)))
	b.learned = StringName(str(d.get("learned", "")))
	var k: Dictionary = d.get("kills", {})
	for id: String in k:
		b.kills[StringName(id)] = int(k[id])
	return b
