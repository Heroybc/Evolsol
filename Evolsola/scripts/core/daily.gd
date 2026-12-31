extends Node
## 每日挑战（HTML 版 assets/daily.js 移植）。
## 每天给所有玩家同一套固定起始条件（日期哈希 + 固定修饰词），每人每天只有一次有效尝试。

const FILE := "user://evolsola_daily.json"
const VERSION := "2.5"
const SALT := "evolsol-daily"

var data: Dictionary = {"byDate": {}, "last": "", "lastDone": "", "streak": 0, "bestStreak": 0}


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
	data["byDate"] = d.get("byDate", {}) if d.get("byDate") is Dictionary else {}
	data["last"] = str(d.get("last", ""))
	data["lastDone"] = str(d.get("lastDone", ""))
	data["streak"] = int(d.get("streak", 0))
	data["bestStreak"] = int(d.get("bestStreak", 0))


func save_data() -> void:
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data))


## FNV-1a：把字符串稳定散列成 32 位无符号整数
func hash(s: String) -> int:
	var h := 2166136261
	for i in range(s.length()):
		h = h ^ s.unicode_at(i)
		h = (h * 16777619) & 0xFFFFFFFF
	return h


func date_str() -> String:
	var d := Time.get_datetime_dict_from_system()
	return "%04d-%02d-%02d" % [int(d["year"]), int(d["month"]), int(d["day"])]


func _yesterday_str() -> String:
	var tz := Time.get_time_zone_from_system()
	var local_epoch: int = int(Time.get_unix_time_from_system()) + int(tz.get("bias", 0)) * 60
	var dt := Time.get_datetime_dict_from_unix_time(local_epoch - 86400)
	return "%04d-%02d-%02d" % [int(dt["year"]), int(dt["month"]), int(dt["day"])]


func _pick(pool: Array, salt: String) -> Variant:
	if pool.is_empty():
		return null
	return pool[hash(salt) % pool.size()]


## 今天的固定条件：一正一负，同一天全世界玩家一致
func today() -> Dictionary:
	var d := date_str()
	var pos: Variant = _pick(RogueDefs.DAILY_POS, d + ":pos:" + SALT + ":" + VERSION)
	var neg: Variant = _pick(RogueDefs.DAILY_NEG, d + ":neg:" + SALT + ":" + VERSION)
	return {
		"date": d,
		"pos": pos["id"] if pos != null else null,
		"neg": neg["id"] if neg != null else null,
		"posText": pos["text"] if pos != null else "",
		"negText": neg["text"] if neg != null else ""
	}


func played(date: String) -> Variant:
	var bd: Dictionary = data["byDate"]
	if bd.has(date) and bd[date] is Dictionary:
		return bd[date]
	return null


## 打完一局（无论输赢 / 收手 / 失败）都会记录；只有第一次有效
func record(result: Dictionary) -> Variant:
	if result.is_empty():
		return null
	var date: String = str(result.get("date", ""))
	if date == "":
		date = date_str()
	if not data.has("byDate") or not (data["byDate"] is Dictionary):
		data["byDate"] = {}
	var bd: Dictionary = data["byDate"]
	if not bd.has(date):
		bd[date] = {
			"tier": int(result.get("tier", 0)), "blind": int(result.get("blind", 0)), "win": bool(result.get("win", false)),
			"blindsCleared": int(result.get("blindsCleared", 0)), "totalScore": int(result.get("totalScore", 0)),
			"coins": int(result.get("coins", 0))
		}
		var yesterday := _yesterday_str()
		var prev_best: int = int(data.get("bestStreak", 0))
		data["last"] = date
		data["streak"] = (int(data.get("streak", 0)) + 1) if str(data.get("lastDone", "")) == yesterday else 1
		data["lastDone"] = date
		if int(data.get("bestStreak", 0)) < int(data["streak"]):
			data["bestStreak"] = int(data["streak"])
		save_data()
		if int(data["bestStreak"]) != prev_best:
			Ach.submit_growth()
	return played(date)


## 当前连胜：只有「今天」或「昨天」还连着才显示，断档即归零（历史峰值另存）
func streak() -> int:
	var ld: String = str(data.get("lastDone", ""))
	if ld != "" and (ld == date_str() or ld == _yesterday_str()):
		return int(data.get("streak", 0))
	return 0


func best_streak() -> int:
	return int(data.get("bestStreak", 0))


func reset() -> void:
	data = {"byDate": {}, "last": "", "lastDone": "", "streak": 0, "bestStreak": 0}
	save_data()
