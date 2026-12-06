class_name BattleMapDef
extends Resource
## 一张战场地图：路线、鼎位，以及只用来画背景的山水（河、湖、海、林、山）。
## 每张对应《山海经》里的一座山。坐标是设计像素，原点左上，范围 size。
## 一场战斗（BattleDef，管波次）开打时按种子从本州的地图里抽一张，可能左右镜像（RunRules.battle_for_node）。

@export var id: StringName
@export var title: String = ""
## 出处篇目，如「北山经」
@export var classic: String = ""
## 原文摘句
@export var quote: String = ""
@export var region: StringName = &"jizhou"
## 首领战专用的地图
@export var boss: bool = false
@export var size: Vector2 = Vector2(2200, 1080)
@export var path_points: PackedVector2Array = PackedVector2Array()
@export var slots: PackedVector2Array = PackedVector2Array()
@export var rivers: Array[PackedVector2Array] = []
@export var river_width: float = 60.0
## 干涸的河床（蜚「行水则竭」）
@export var dry: bool = false
@export var lakes: Array[PackedVector2Array] = []
@export var seas: Array[PackedVector2Array] = []
## 树林：x, y, 半径
@export var woods: PackedVector3Array = PackedVector3Array()
## 指定的山：x, y（山脚中点）, 宽, 高
@export var peaks: PackedVector4Array = PackedVector4Array()
## 路线涉水的路段：每项 (起点, 终点)，是沿圆角后路线的距离。由设计工具按画背景时同一套河宽算出，和画面一致。
@export var fords: PackedVector2Array = PackedVector2Array()


func display_name() -> String:
	return "%s · %s" % [classic, title] if classic != "" else title
