class_name BeastArt
extends RefCounted
## 按命名约定找美术资源，没有就返回 null（表现层退回灰盒色块）：
##   异兽：res://art/beasts/<beast_id>/body.png   朝右画，脚底贴图片底边
##   道具：res://art/props/<name>.png             例如 ding.png
## 图片规格见 docs/ART_SPEC.md。

## 战斗中的显示高度（1080p 像素），按稀有度分档。
const HEIGHT_BY_RARITY := {
	BeastDef.Rarity.MINION: 70.0,
	BeastDef.Rarity.COMMON: 110.0,
	BeastDef.Rarity.ELITE: 140.0,
	BeastDef.Rarity.BOSS: 200.0,
	BeastDef.Rarity.RARE: 125.0,
}

## 形态移动风格：0=四足/步走（颠簸），1=飞禽/浮游/云煞（悬浮波浪），2=蛇龙游行（柔摆扭进）。
const FLOAT_BEASTS := {
	&"bifang": true, &"jingwei": true, &"wenyao": true, &"jiegou": true,
	&"fenghuang": true, &"yinglong": true, &"goumang": true, &"bibi": true,
	&"dingsha_tu": true, &"dingsha_shui": true, &"dingsha_huo": true,
	&"dingsha_mu": true, &"dingsha_jin": true,
}
const SLITHER_BEASTS := {
	&"mingshe": true, &"huashe": true, &"xiangliu": true,
}


static func move_style(beast_id: StringName) -> int:
	if FLOAT_BEASTS.has(beast_id):
		return 1
	if SLITHER_BEASTS.has(beast_id):
		return 2
	return 0

static var _cache: Dictionary = {}


static func beast_texture(beast_id: StringName) -> Texture2D:
	return _load("res://art/beasts/%s/body.png" % beast_id)


static func prop_texture(prop: String) -> Texture2D:
	return _load("res://art/props/%s.png" % prop)


## 战场背景：res://art/backgrounds/maps/<地图>.jpg，四周比地图各多 MAP_BLEED 的出血。
const MAP_BLEED := Vector2(300, 180)


static func map_background(map_id: StringName) -> Texture2D:
	if map_id == &"":
		return null
	return _load("res://art/backgrounds/maps/%s.jpg" % map_id)


## 多路入口专用古籍舆图：按支路数（2=双路合流 merge，4=四方围鼎 siege）与州名查找，缺图时回退冀州。
static func multi_route_background(lane_count: int, region: StringName) -> Texture2D:
	var layout_key := "merge" if lane_count == 2 else "siege"
	var reg_key := String(region) if region != &"" else "jizhou"
	var tex := _load("res://art/backgrounds/maps/%s_%s.jpg" % [layout_key, reg_key])
	if tex != null:
		return tex
	return _load("res://art/backgrounds/maps/%s_jizhou.jpg" % layout_key)


## 背景图在世界坐标里铺的范围（不论是否镜像都一样：镜像是绕地图中线翻转）。
static func map_background_rect(tex: Texture2D) -> Rect2:
	return Rect2(-MAP_BLEED, tex.get_size())


static func paper_texture() -> Texture2D:
	return _load("res://art/backgrounds/paper.jpg")


static func display_height(def: BeastDef) -> float:
	return HEIGHT_BY_RARITY.get(def.rarity, 110.0)


static func has_art(beast_id: StringName) -> bool:
	return beast_texture(beast_id) != null


static func _load(path: String) -> Texture2D:
	if not _cache.has(path):
		_cache[path] = load(path) if ResourceLoader.exists(path) else null
	return _cache[path]
