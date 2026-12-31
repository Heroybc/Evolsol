extends Node
## 数据层（Autoload `Data`）：读取由 JS 版导出的 data/game_data.json，
## 并把 JSON 里被解析成 float 的整数字段收敛回 int。

const DATA_PATH := "res://data/game_data.json"
const CFG_PATH := "user://evolsola.cfg"

var DECKS: Dictionary = {}          # mode1 / mode2 → Array[Dictionary]
var SCORE_TABLE: Dictionary = {}
var POKER_ORDER: Array = []
var RARE_HANDS: Array = []
var COMBO_LIST: Array = []
var FESTIVAL_TEXT: Dictionary = {}

var CFG: Dictionary = {
	"last_mode": 1,
	"music": 0,          # 0 关 / 1 月升 / 2 登临
	"comic_seen": false
}

const CARD_ART := {
	"立春": "c01", "雨水": "c02", "惊蛰": "c03", "春分": "c04", "清明": "c05", "谷雨": "c06",
	"立夏": "c07", "小满": "c08", "芒种": "c09", "夏至": "c10", "小暑": "c11", "大暑": "c12",
	"立秋": "c13", "处暑": "c14", "白露": "c15", "秋分": "c16", "寒露": "c17", "霜降": "c18",
	"立冬": "c19", "小雪": "c20", "大雪": "c21", "冬至": "c22", "小寒": "c23", "大寒": "c24",
	"春节": "c25", "元宵": "c26", "社日": "c27", "上巳": "c28", "端午": "c29", "七夕": "c30",
	"中元": "c31", "中秋": "c32", "重阳": "c33", "下元": "c34", "腊八": "c35", "除夕": "c36"
}

var _loaded := false


func _ready() -> void:
	load_all()
	load_cfg()


func load_all() -> void:
	if _loaded:
		return
	var f := FileAccess.open(DATA_PATH, FileAccess.READ)
	if f == null:
		push_error("Evolsola: 无法读取 " + DATA_PATH)
		return
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	if typeof(parsed) != TYPE_DICTIONARY:
		push_error("Evolsola: data/game_data.json 解析失败")
		return
	var d: Dictionary = _norm(parsed)
	DECKS = d.get("decks", {})
	SCORE_TABLE = d.get("score_table", {})
	POKER_ORDER = d.get("poker_order", [])
	RARE_HANDS = d.get("rare_hands", [])
	COMBO_LIST = d.get("combo_list", [])
	FESTIVAL_TEXT = d.get("festival_text", {})
	_loaded = true


## JSON 数字全是 float：整值收敛为 int（0.5 / 1.5 / 0.6 这类保留 float）
func _norm(v: Variant) -> Variant:
	match typeof(v):
		TYPE_FLOAT:
			var f: float = v
			if absf(f) < 1e15 and f == floor(f):
				return int(f)
			return f
		TYPE_ARRAY:
			var out: Array = []
			for x in v:
				out.append(_norm(x))
			return out
		TYPE_DICTIONARY:
			var out2: Dictionary = {}
			for k in v:
				out2[k] = _norm(v[k])
			return out2
		_:
			return v


func card_art_path(name: String) -> String:
	if CARD_ART.has(name):
		return "res://assets/cards/" + str(CARD_ART[name]) + ".jpg"
	return ""


func load_cfg() -> void:
	var cf := ConfigFile.new()
	if cf.load(CFG_PATH) == OK:
		for k in CFG.keys():
			if cf.has_section_key("cfg", k):
				CFG[k] = cf.get_value("cfg", k)
	CFG["last_mode"] = int(CFG.get("last_mode", 1))
	CFG["music"] = int(CFG.get("music", 0))
	CFG["comic_seen"] = bool(CFG.get("comic_seen", false))
	if int(CFG["last_mode"]) < 1 or int(CFG["last_mode"]) > 3:
		CFG["last_mode"] = 1


func save_cfg() -> void:
	var cf := ConfigFile.new()
	for k in CFG.keys():
		cf.set_value("cfg", k, CFG[k])
	cf.save(CFG_PATH)
