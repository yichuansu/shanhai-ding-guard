class_name WaveDef
extends Resource
## 一波。gap_ticks_before：第一波是开战到第一只的等待；之后是上一波最后一只到本波第一只的间隔。

@export var gap_ticks_before: int = 0
@export var spawns: Array[SpawnEntry] = []

## 试炼只作用于本波原始敌群，首领的召唤物沿用自身属性。
enum Trait { NONE, HASTE, ARMOR, RUSH, CHARGE }
const NAMES := ["", "疾行", "厚甲", "残血冲刺", "先锋"]
const DETAILS := ["", "移速", "生命", "半血及以下移速", "半血以上移速"]
@export var trait_id: Trait = Trait.NONE
@export_range(0, 100) var bonus_percent := 0


func description() -> String:
	if trait_id == Trait.NONE:
		return ""
	return "%s · %s +%d%%" % [NAMES[trait_id], DETAILS[trait_id], bonus_percent]


func speed_factor(healthy: bool) -> float:
	if trait_id == Trait.HASTE or (trait_id == Trait.RUSH and not healthy) or (trait_id == Trait.CHARGE and healthy):
		return 1.0 + bonus_percent * 0.01
	return 1.0
