extends Node
## 成就与局外成长（HTML 版 assets/ach.js 移植，存档落在 user://始）。
## 23 个成就；带 lock 的节令牌要等对应成就解锁后才进商店牌池。

const FILE := "user://evolsola_ach.json"

const LIST := [
	{"id": "first_round", "name": "一元复始", "tint": "春", "desc": "赢下你的第一个回合。"},
	{"id": "first_game", "name": "开天辟地", "tint": "春", "desc": "完整打完第一局。"},
	{"id": "shunzi", "name": "节气连环", "tint": "春", "desc": "在朔段成立一次顺子（本牌库 5.4% 的事）。"},
	{"id": "five_hands", "name": "五气朝元", "tint": "秋", "desc": "一手牌同时成立 5 种以上牌型。"},
	{"id": "straight_flush", "name": "同花顺", "tint": "秋", "desc": "打出同花顺 —— 本牌库 0.09% 的奇迹。"},
	{"id": "perfect", "name": "圆满", "tint": "秋", "desc": "望段正好压在爆线上。"},
	{"id": "bust", "name": "月满则亏", "tint": "冬", "desc": "望段爆点，被月亮反噬。"},
	{"id": "moonless", "name": "月晦无光", "tint": "冬", "desc": "见证一次全员爆点、奖池流局。"},
	{"id": "life_use", "name": "背水一战", "tint": "夏", "desc": "第一次赌命。"},
	{"id": "life_win", "name": "赌命成功", "tint": "夏", "desc": "赌命之下赢下回合，从所有人手里夺走金币。"},
	{"id": "beat_monkey", "name": "赢下地猴", "tint": "夏", "desc": "在「经典 · 朔望月」里击败地猴。"},
	{"id": "catch_cheat", "name": "火眼金睛", "tint": "夏", "desc": "喝破一次出千，而且抓对了。"},
	{"id": "cheat_win", "name": "十赌九诈", "tint": "夏", "desc": "出千之后还赢下了这个回合。"},
	{"id": "comeback", "name": "逆天改命", "tint": "秋", "desc": "手上只剩 ≤3 枚金币时，赢下 ≥15 枚的大奖池。"},
	{"id": "four_seasons", "name": "四时流转", "tint": "春", "desc": "一手三张牌分属三个不同的季。"},
	{"id": "rich", "name": "家财万贯", "tint": "秋", "desc": "一局结束时手上金币 ≥30。"},
	{"id": "both_phases", "name": "朔望同辉", "tint": "冬", "desc": "同一局里，朔段和望段都赢过。"},
	{"id": "all_modes", "name": "四时贯通", "tint": "冬", "desc": "三种模式各至少玩过一局。"},
	{"id": "rogue_first", "name": "初入轮回", "tint": "冬", "desc": "第一次踏进「衍时纪」的闯关长廊。"},
	{"id": "rogue_half", "name": "半程", "tint": "秋", "desc": "在衍时纪里抵达第 5 大轮。"},
	{"id": "rogue_break", "name": "破局", "tint": "春", "desc": "走完衍时纪的全部 8 大轮 24 关。"},
	{"id": "rogue_big", "name": "十万之击", "tint": "夏", "desc": "在衍时纪里单次打牌得分 ≥ 100,000。"},
	{"id": "rogue_full", "name": "满堂", "tint": "秋", "desc": "在衍时纪里同时带满 5 张节令牌。"}
]

var unlocked: Dictionary = {}
var stats: Dictionary = {"games": 0, "roundsWon": 0, "bestCoins": 0, "bestScore": 0, "modes": {},
	"lifeWins": 0, "cheats": 0, "busts": 0}
var follow_gift_ts: int = 0
var toasts: Array = []          # 待 UI 弹出的成就定义
var _session := {"shuoWin": false, "wangWin": false}


func _ready() -> void:
	load_data()


func load_data() -> void:
	if not FileAccess.file_exists(FILE):
		return
	var f := FileAccess.open(FILE, FileAccess.READ)
	if f == null:
		return
	var o: Variant = JSON.parse_string(f.get_as_text())
	if typeof(o) != TYPE_DICTIONARY:
		return
	var d: Dictionary = o
	if d.get("unlocked") is Dictionary:
		for k in d["unlocked"]:
			if not unlocked.has(k):
				unlocked[k] = int(d["unlocked"][k])
	if d.get("stats") is Dictionary:
		var s: Dictionary = d["stats"]
		for k in ["games", "roundsWon", "bestCoins", "bestScore", "lifeWins", "cheats", "busts"]:
			stats[k] = maxi(int(stats.get(k, 0)), int(s.get(k, 0)))
		if s.get("modes") is Dictionary:
			for m in s["modes"]:
				stats["modes"][m] = maxi(int(stats["modes"].get(m, 0)), int(s["modes"][m]))
	if int(d.get("follow_gift", 0)) > 0 and follow_gift_ts == 0:
		follow_gift_ts = int(d["follow_gift"])


func save_data() -> void:
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify({"unlocked": unlocked, "stats": stats, "follow_gift": follow_gift_ts}))


func by_id(id: String) -> Dictionary:
	for a in LIST:
		if a["id"] == id:
			return a
	return {}


func count() -> int:
	return unlocked.size()


func is_unlocked(id: String) -> bool:
	if id == "":
		return true
	if id == "follow_gift":
		return follow_gift_ts > 0
	return unlocked.has(id)


func follow_gift_on() -> bool:
	return follow_gift_ts > 0


func grant_follow_gift() -> void:
	if follow_gift_ts > 0:
		return
	follow_gift_ts = int(Time.get_unix_time_from_system())
	save_data()
	toasts.append({"id": "follow_gift", "name": "关注回馈 · 观天", "tint": "春", "desc": "限定节令牌「观天」已加入商店牌池。"})
	submit_growth()


func unlock(id: String) -> bool:
	var def := by_id(id)
	if def.is_empty() or unlocked.has(id):
		return false
	unlocked[id] = int(Time.get_unix_time_from_system())
	save_data()
	toasts.append(def)
	submit_growth()
	return true


## 局外成长榜（原版提交到 board 5）：本地记一个成长分，成就数 × 100 + 每日连胜峰值。
func growth_score() -> int:
	return count() * 100 + Daily.best_streak()


func submit_growth() -> void:
	pass


func fire(evt: Dictionary) -> void:
	if evt.is_empty() or not evt.has("type"):
		return
	var st: Dictionary = stats
	match str(evt["type"]):
		"gameStart":
			_session["shuoWin"] = false
			_session["wangWin"] = false
			var m := str(int(evt.get("mode", 1)))
			st["modes"][m] = int(st["modes"].get(m, 0)) + 1
			if st["modes"].size() >= 3:
				unlock("all_modes")
		"rogueStart":
			_session["shuoWin"] = false
			_session["wangWin"] = false
			st["modes"]["3"] = int(st["modes"].get("3", 0)) + 1
			unlock("rogue_first")
			if st["modes"].size() >= 3:
				unlock("all_modes")
		"rogueBlind":
			if int(evt.get("tier", 0)) >= 4:
				unlock("rogue_half")
		"roguePlay":
			if int(evt.get("score", 0)) >= 100000:
				unlock("rogue_big")
		"rogueShop":
			if int(evt.get("jokers", 0)) >= 5:
				unlock("rogue_full")
			if int(evt.get("coins", 0)) > int(st["bestCoins"]):
				st["bestCoins"] = int(evt["coins"])
		"rogueEnd":
			st["games"] = int(st["games"]) + 1
			unlock("first_game")
			if int(evt.get("blindsCleared", 0)) >= 24:
				unlock("rogue_break")
			if int(evt.get("coins", 0)) > int(st["bestCoins"]):
				st["bestCoins"] = int(evt["coins"])
			if int(evt.get("coins", 0)) >= 30:
				unlock("rich")
			save_data()
		"shape":
			var hands: Array = evt.get("hands", [])
			if hands.has("顺子"):
				unlock("shunzi")
			if hands.has("同花顺"):
				unlock("straight_flush")
			if hands.size() >= 5:
				unlock("five_hands")
			if int(evt.get("seasons", 0)) >= 3:
				unlock("four_seasons")
			if int(evt.get("score", 0)) > int(st["bestScore"]):
				st["bestScore"] = int(evt["score"])
		"number":
			if bool(evt.get("bust", false)):
				st["busts"] = int(st["busts"]) + 1
				unlock("bust")
			elif int(evt.get("total", -1)) == int(evt.get("line", -2)):
				unlock("perfect")
		"moonless":
			unlock("moonless")
		"lifeUse":
			unlock("life_use")
		"lifeWin":
			st["lifeWins"] = int(st["lifeWins"]) + 1
			unlock("life_win")
			unlock("life_use")
		"accuse":
			if bool(evt.get("ok", false)):
				unlock("catch_cheat")
		"cheatWin":
			st["cheats"] = int(st["cheats"]) + 1
			unlock("cheat_win")
		"roundWin":
			st["roundsWon"] = int(st["roundsWon"]) + 1
			if int(st["roundsWon"]) >= 1:
				unlock("first_round")
			if str(evt.get("phase", "")) == "朔":
				_session["shuoWin"] = true
			if str(evt.get("phase", "")) == "望":
				_session["wangWin"] = true
			if bool(_session["shuoWin"]) and bool(_session["wangWin"]):
				unlock("both_phases")
			if int(evt.get("chipsBefore", 99)) <= 3 and int(evt.get("pot", 0)) >= 15:
				unlock("comeback")
		"gameEnd":
			st["games"] = int(st["games"]) + 1
			unlock("first_game")
			if int(evt.get("coins", 0)) > int(st["bestCoins"]):
				st["bestCoins"] = int(evt["coins"])
			if int(evt.get("coins", 0)) >= 30:
				unlock("rich")
			if int(evt.get("mode", 0)) == 1 and str(evt.get("outcome", "")) == "win":
				unlock("beat_monkey")
			save_data()
		_:
			pass


## 测试钩子：清空全部进度
func reset() -> void:
	unlocked = {}
	stats = {"games": 0, "roundsWon": 0, "bestCoins": 0, "bestScore": 0, "modes": {},
		"lifeWins": 0, "cheats": 0, "busts": 0}
	follow_gift_ts = 0
	toasts = []
	save_data()
