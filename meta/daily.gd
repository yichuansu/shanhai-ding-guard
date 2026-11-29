class_name DailyChallenge
extends RefCounted
## 每日挑战：同一个 UTC 日期，所有玩家拿到同一位守鼎人、同一级鼎劫、同一个种子。
## 战斗模拟是确定性的，路线图、战场、奖励、集市都由种子派生，所以每个人打的是同一局。
## 借鉴 Shattered Pixel Dungeon 的每日挑战：每天一次，开局即算挑战过，读档重进不能重开。
##
## 为了公平：
##   - 守鼎人按日期轮换，未解锁的守鼎人也能在这里试用。
##   - 奖励池固定为全部普通异兽，不看各自的图鉴进度（见 Game.unlocked_beasts）。
##   - 每日挑战通关不解锁鼎劫等级；图鉴、战绩照常记录。

const SEED_SALT := 0x5348
const MIN_ASCENSION := 1
const MAX_ASCENSION := 4


## 今天的 UTC 日期，形如 2026-11-29。
static func today() -> String:
	return Time.get_date_string_from_system(true)


## 某天的配置：{date, seed, keeper, ascension}。
static func config(lib: ContentLibrary, date: String) -> Dictionary:
	var seed_value := RngStream.derive_seed(SEED_SALT, "daily:" + date)
	var rng := RngStream.new(seed_value).derive("setup")
	var keepers := lib.keeper_ids()
	var keeper: StringName = keepers[rng.next_int(0, keepers.size() - 1)] if not keepers.is_empty() else &""
	return {"date": date, "seed": seed_value & 0x7fffffff, "keeper": keeper, "ascension": rng.next_int(MIN_ASCENSION, MAX_ASCENSION)}


## 得分：走得越远越高，通关另加奖励并按剩余铜鼎加分。只用来和自己往日的成绩比。
static func score(run: RunState) -> int:
	var layers_per_act := run.map.layers.size()
	var layer := 0 if run.current_node < 0 else run.map.nodes[run.current_node].layer + 1
	var s := (run.act * layers_per_act + layer) * 100 + int(run.stats.get("battles", 0)) * 20 + int(run.stats.get("captures", 0)) * 5
	if run.won:
		s += 3000 + run.ding_hp * 100
	return s


static func result_text(entry: Dictionary) -> String:
	match str(entry.get("result", "")):
		"won":
			return "通关 · 得分 %d" % int(entry.get("score", 0))
		"lost":
			return "鼎破 · 得分 %d" % int(entry.get("score", 0))
		"abandoned":
			return "放弃 · 得分 %d" % int(entry.get("score", 0))
	return "进行中"
