class_name MapNode
extends RefCounted
## 路线图上的一个节点。

enum Type { BATTLE, ELITE, EVENT, SHOP, FORGE, REST, BOSS }

const DISPLAY := {
	Type.BATTLE: "战斗",
	Type.ELITE: "精英",
	Type.EVENT: "奇遇",
	Type.SHOP: "集市",
	Type.FORGE: "炼鼎",
	Type.REST: "祭祀",
	Type.BOSS: "首领",
}

var id := 0
var layer := 0
var column := 0
## 0..1 的横向位置，用来连线和排版。
var x := 0.5
var type: Type = Type.BATTLE
var next := PackedInt32Array()


func is_combat() -> bool:
	return type == Type.BATTLE or type == Type.ELITE or type == Type.BOSS

enum PathKind { SHARED, TREASURE, CONQUEST, TAMING }
const TITLES := ["", "寻宝之道", "征伐之道", "御兽之道"]
const COLORS := ["454c48", "866023", "923c32", "246350"]
const NOTES := ["", "每站 +6 贝币", "敌血 +10% · 夺法宝", "每战 +1 临时符"]
const TREASURE_SHELLS := 6
var route: PathKind = PathKind.SHARED
var nest := false
var phantom := false


func caption() -> String:
	if phantom:
		return "首领幻影"
	if nest:
		return "兽巢"
	return DISPLAY[type]


func route_detail() -> String:
	if phantom:
		return "末波首领幻影，漏过即败。胜利可选专属法宝"
	if nest:
		return "额外 1 张临时符，捕获线提高 15 个百分点，战后优先提供同种异兽"
	if route == PathKind.TAMING and type == Type.FORGE:
		return "同种升阶或五行融合"
	return NOTES[route]


enum Layout { SINGLE, MERGE, SIEGE }


func layout() -> Layout:
	if route == PathKind.CONQUEST and type == Type.ELITE and not phantom:
		return Layout.SIEGE
	if nest or (route == PathKind.CONQUEST and layer == 0):
		return Layout.MERGE
	return Layout.SINGLE


func layout_name() -> String:
	return ["", "双路合流", "四方围鼎"][layout()]
