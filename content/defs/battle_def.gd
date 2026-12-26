class_name BattleDef
extends Resource
## 一张战场：路径、鼎位、波次。坐标是 1920×1080 设计像素，原点左上。
## 以后改为在关卡场景里用 Path2D / Marker2D 绘制再烘焙到这里。

enum Kind { NORMAL, ELITE, BOSS }

@export var id: StringName
@export var display_name: String = ""
@export var kind: Kind = Kind.NORMAL
## 属于哪一州。一局打到哪一州，就从那一州的战场里抽。
@export var region: StringName = &"jizhou"
@export var path_points: PackedVector2Array = PackedVector2Array()
@export var slots: PackedVector2Array = PackedVector2Array()
## 两个鼎位中心距离不超过它即视为相邻（相生、光环）。
@export var adjacency_radius: float = 270.0
@export var starting_spirit: int = 15
## 每隔多少 tick 自然回 1 点灵气。
@export var spirit_income_interval_ticks: int = 10
## 战场试炼，第 3、5 波前可选鼎铭并引劫。
@export var trial_enabled := false
@export var waves: Array[WaveDef] = []
## 开打时套用的地图（BattleMapDef.id）与是否左右镜像；为空表示直接用上面的 path_points / slots。
## 由 RunRules.battle_for_node 在副本上设置，.tres 里不存。
var map_id: StringName = &""
## 涉水路段（沿路线距离的区间），来自地图；敌人在这些路段按五行受影响（BattleSim.FORD_SPEED）。
var fords := PackedVector2Array()
var mirrored := false

## 路线节点专用地形。第一路仍存于 path_points，其余道路共用同一个终点。
var branches: Array[PackedVector2Array] = []


func entrance_ids(wave: int) -> Array[int]:
	if branches.size() == 3:
		match wave:
			0: return [0]
			1: return [1]
			2: return [0,1]
			3: return [2,3]
			_: return [0,1,2,3]
	if branches.size() == 1:
		return [0,1]
	return [0]


func entrance_name(index: int) -> String:
	if branches.size() == 1:
		return ["上","下"][index]
	return (["东","西","北","南"] if mirrored else ["西","东","北","南"])[index]
