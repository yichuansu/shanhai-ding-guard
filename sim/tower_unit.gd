class_name TowerUnit
extends RefCounted
## 部署在鼎位上的我方异兽。

var slot := 0
var instance: BeastInstance
var def: BeastDef
## 生效的特性：自身 + 习得（部署时快照）。
var traits: Array[EffectDef] = []
var position := Vector2.ZERO
var cooldown := 0
var style_hits := {}
## 局内等级 1..3，战斗结束即失效（和阵容阶位 ★ 是两回事）。
var level := 1
## 仅当前部署生效，收回后随 TowerUnit 一起释放。
const BRANCHES := {
	&"strike": ["破阵", "直接攻击伤害 +15%，适合迎战强敌"],
	&"burst": ["震荡", "命中时对周围 110 范围内的其他敌人造成 28% 溅射伤害"],
	&"hold": ["坚壁", "镇守生命 +35%，可额外拦截 1 个敌人"],
}
var branch: StringName = &""


func branch_options() -> Array[StringName]:
	var options: Array[StringName] = [&"strike", &"hold" if is_guard else &"burst"]
	return options


func block_capacity() -> int:
	return def.block_count + (1 if branch == &"hold" else 0)

## 本场在这只异兽上花掉的灵气（部署 + 升级），收回时返还一半。
var invested := 0
## 开火后的后坐动画用，表现层读。
var last_fire_tick := -100
## 被首领毒涎定住，期间不攻击。
var stunned_ticks := 0
## 相生与光环带来的伤害加成，鼎位变化时重算。
var damage_bonus := 0.0

# 镇守型才用到下面的字段。
var is_guard := false
## 能否拦截：鼎位离路径够近。
var guard_active := false
var block_distance := 0.0
var lane_blocks := {}  # 路号 → 拦截里程，各路共用镇守容量
var guard_segments: Array[Vector4] = []  # 可驻守路段的两端坐标
var auto_blocks := {}
var guard_hp := 0.0
var guard_hp_max := 0.0
var guard_down_ticks := 0
var blocked: Array[int] = []


func guard_ready() -> bool:
	return guard_active and guard_down_ticks == 0
