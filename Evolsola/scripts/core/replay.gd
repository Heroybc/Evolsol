extends Node
## 战报（HTML 版 assets/replay.js 移植）：记录每一手、商店决策，逐步复盘，导出 JSON / Markdown。
## 自包含快照，不重跑引擎；最近 6 局存在 user://evolsola_reports.json。

const APP := "evolsol"
const VER := 1
const FILE := "user://evolsola_reports.json"
const MAX_RUNS := 6
const MAX_CHARS := 360000

var cur: Variant = null        # 正在录的这一局
var memory: Array = []         # 写盘失败时的内存兜底
var _runs: Array = []
var _loaded := false


func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if not FileAccess.file_exists(FILE):
		return
	var f := FileAccess.open(FILE, FileAccess.READ)
	if f == null:
		return
	var arr: Variant = JSON.parse_string(f.get_as_text())
	if typeof(arr) == TYPE_ARRAY:
		for r in arr:
			if typeof(r) == TYPE_DICTIONARY and str(r.get("app", "")) == APP:
				_runs.append(r)


func read_all() -> Array:
	_load()
	return _runs


func write_all(arr: Array) -> bool:
	_runs = arr.duplicate()
	var f := FileAccess.open(FILE, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(arr))
	return true


func save(run: Dictionary) -> void:
	var text := JSON.stringify(run)
	run["saved"] = text.length() <= MAX_CHARS
	if not bool(run["saved"]):
		memory = [run]
		for r in memory:
			pass
		return
	var arr: Array = []
	for r in read_all():
		if typeof(r) == TYPE_DICTIONARY and str(r.get("id", "")) != str(run.get("id", "")):
			arr.append(r)
	arr.insert(0, run)
	if arr.size() > MAX_RUNS:
		arr = arr.slice(0, MAX_RUNS)
	if not write_all(arr):
		write_all([run])


func last() -> Variant:
	var arr := read_all()
	if arr.size() > 0:
		return arr[0]
	return null


func list() -> Array:
	return read_all()


func _iso_now() -> String:
	return Time.get_datetime_string_from_system(false, true)


func _stamp_id(mode_id: int) -> String:
	var d := Time.get_datetime_dict_from_system()
	return "%04d%02d%02d-%02d%02d%02d-%d" % [int(d["year"]), int(d["month"]), int(d["day"]),
		int(d["hour"]), int(d["minute"]), int(d["second"]), mode_id]


func begin(meta: Dictionary = {}) -> Dictionary:
	cur = {
		"app": APP, "v": VER,
		"id": _stamp_id(int(meta.get("modeId", 0))),
		"createdAt": _iso_now(), "createdTs": int(Time.get_unix_time_from_system()),
		"endedAt": null, "endedTs": null,
		"kind": "rogue" if str(meta.get("kind", "")) == "rogue" else "multi",
		"modeId": int(meta.get("modeId", 0)),
		"modeName": str(meta.get("modeName", "衍时纪 · 朔望")),
		"seed": int(meta.get("seed", 0)) if meta.get("seed", null) != null else null,
		"meta": {
			"players": meta.get("players", []),
			"rule": str(meta.get("rule", "")),
			"desc": str(meta.get("desc", ""))
		},
		"steps": [],
		"result": null
	}
	return cur


func active() -> bool:
	return cur != null


func step(o: Dictionary) -> void:
	if cur == null or o.is_empty():
		return
	var steps: Array = cur["steps"]
	if steps.size() >= 800:
		return
	o["i"] = steps.size() + 1
	steps.append(o)


func blind_table(run: Dictionary) -> Variant:
	var segs: Array = []
	for s in run.get("steps", []):
		var k := str(s.get("k", ""))
		if k == "blind":
			segs.append({"g": str(s.get("g", "关卡")), "target": int(s.get("target", 0)), "score": 0, "cleared": false, "skipped": false})
		elif k == "skip" and segs.size() > 0:
			segs[segs.size() - 1]["skipped"] = true
		elif k == "play" and segs.size() > 0:
			segs[segs.size() - 1]["score"] = int(segs[segs.size() - 1]["score"]) + int(s.get("score", 0))
		elif k == "clear" and segs.size() > 0:
			var seg: Dictionary = segs[segs.size() - 1]
			seg["cleared"] = true
			if int(s.get("score", 0)) != 0:
				seg["score"] = int(s.get("score", 0))
	if segs.is_empty():
		return null
	var rows: Array = []
	for seg in segs:
		rows.append([str(seg["g"]), Rogue.nfmt(int(seg["target"])), Rogue.nfmt(int(seg["score"])),
			"跳过" if bool(seg["skipped"]) else ("通过" if bool(seg["cleared"]) else "未通过")])
	return {"head": ["关卡", "目标分", "本关得分", "结果"], "rows": rows}


func finish(result: Dictionary) -> Variant:
	if cur == null:
		return null
	var run: Dictionary = cur
	cur = null
	run["endedAt"] = _iso_now()
	run["endedTs"] = int(Time.get_unix_time_from_system())
	run["result"] = result
	if str(run.get("kind", "")) == "rogue" and not result.has("table"):
		result["table"] = blind_table(run)
	if run["steps"].size() > 0:
		save(run)
	return run


# ============================== 导出 ==============================
const SHORT_MODE := {1: "经典-朔望月", 2: "进阶-朔望月", 3: "无尽-衍时纪", 4: "每日-衍时纪"}
const KIND := {"deal": "发牌", "action": "行动", "result": "结算", "blind": "关卡", "play": "出牌",
	"discard": "弃牌", "shop": "商店", "clear": "过关", "relic": "遗物", "skip": "跳过", "note": "备注"}


func kind_label(k: String) -> String:
	return str(KIND.get(k, "记录"))


func fmt_time(iso: Variant) -> String:
	var s := str(iso)
	if s.length() >= 16:
		return s.substr(0, 16).replace("T", " ")
	return s


func duration(run: Dictionary) -> String:
	var a: int = int(run.get("createdTs", 0))
	var b: int = int(run.get("endedTs", 0)) if run.get("endedTs", null) != null else int(Time.get_unix_time_from_system())
	if a <= 0 or b <= 0 or b < a:
		return ""
	var minutes: int = maxi(1, int(round(float(b - a) / 60.0)))
	return str(minutes) + " 分钟"


func convention_ts(run: Dictionary) -> int:
	# 对旧格式（只有 ISO 字符串）兜底：按本地时间解析
	if run.has("createdTs") and run.get("createdTs", null) != null:
		return int(run["createdTs"])
	var iso := str(run.get("createdAt", ""))
	var dt := Time.get_datetime_dict_from_datetime_string(iso, false)
	if dt.is_empty():
		return 0
	return int(Time.get_unix_time_from_datetime_dict(dt))


func outcome_text(run: Dictionary) -> String:
	var o := str(run.get("result", {}).get("outcome", "")) if run.get("result") is Dictionary else ""
	if o == "win":
		return "胜"
	if o == "lose":
		return "负"
	if o == "fail":
		return "止步"
	return "终局"


func file_name(run: Dictionary, fmt: String) -> String:
	var iso := str(run.get("createdAt", ""))
	var stamp := ""
	if iso.length() >= 16:
		stamp = iso.substr(0, 10).replace("-", "") + "-" + iso.substr(11, 5).replace(":", "")
	var sm := str(SHORT_MODE.get(int(run.get("modeId", 0)), "对局"))
	return "衍时纪-战报-%s-%s.%s" % [sm, stamp, fmt]


func to_json(run: Dictionary) -> String:
	return JSON.stringify(run, "  ")


func _md_cell(v: Variant) -> String:
	return str(v).replace("|", "\\|").replace("\n", " ")


func _table_md(t: Variant) -> Array:
	var out: Array = []
	if not (t is Dictionary) or t.is_empty() or not t.has("head") or not t.has("rows"):
		return out
	out.append("| " + " | ".join(t["head"].map(_md_cell)) + " |")
	var sep: Array = []
	for _h in t["head"]:
		sep.append(" --- ")
	out.append("|" + "|".join(sep) + "|")
	for row in t["rows"]:
		out.append("| " + " | ".join(row.map(_md_cell)) + " |")
	return out


func to_markdown(run: Dictionary) -> String:
	var r: Dictionary = run.get("result", {}) if run.get("result") is Dictionary else {}
	var L: Array = []
	L.append("# 衍时纪 · 朔望 · 战报")
	L.append("")
	L.append("- **模式**：" + str(run.get("modeName", "")))
	L.append("- **时间**：" + fmt_time(run.get("createdAt", "")) + (("（" + duration(run) + "）") if duration(run) != "" else ""))
	L.append("- **结果**：" + str(r.get("headline", "—")))
	if r.get("score", null) != null:
		L.append("- **" + str(r.get("scoreLabel", "成绩")) + "**：" + Rogue.nfmt(int(r["score"])))
	L.append("- **步数**：" + str(run.get("steps", []).size()))
	L.append("")
	var rl: Array = r.get("lines", []) if r.get("lines", []) is Array else []
	if rl.size() > 0:
		L.append("## 总览")
		L.append("")
		for x in rl:
			L.append("- " + str(x))
		L.append("")
	if r.get("table", null) != null and r["table"] is Dictionary:
		L.append_array(_table_md(r["table"]))
		L.append("")
	if str(r.get("note", "")) != "":
		L.append("> " + str(r["note"]))
		L.append("")
	L.append("---")
	L.append("")
	var last_g := ""
	for s in run.get("steps", []):
		var g := str(s.get("g", ""))
		if g != "" and g != last_g:
			last_g = g
			L.append("## " + last_g)
			L.append("")
		L.append("### %d. %s%s" % [int(s.get("i", 0)), (str(s["who"]) + " · ") if str(s.get("who", "")) != "" else "", str(s.get("t", kind_label(str(s.get("k", "")))) )])
		L.append("")
		var cards: Array = s.get("cards", []) if s.get("cards", []) is Array else []
		if cards.size() > 0:
			var cs: Array = []
			for c in cards:
				cs.append(str(c.get("n", "")) + "（" + str(c.get("d", "")) + "）")
			L.append("- 牌：" + "、".join(cs))
		var hands: Array = s.get("hands", []) if s.get("hands", []) is Array else []
		if hands.size() > 0:
			L.append("- 牌型：" + " · ".join(hands))
		if str(s.get("formula", "")) != "":
			L.append("- 算式：" + str(s["formula"]))
		var lines: Array = s.get("lines", []) if s.get("lines", []) is Array else []
		for x in lines:
			L.append("- %s：%s" % [str(x.get("label", "")), str(x.get("value", ""))])
		if s.get("best", null) != null and s["best"] is Dictionary and str(s["best"].get("text", "")) != "":
			L.append("- 最优对比：" + str(s["best"]["text"]))
		if str(s.get("body", "")) != "":
			L.append("- 说明：" + str(s["body"]))
		if str(s.get("why", "")) != "":
			L.append("- 当时怎么想：" + str(s["why"]))
		if str(s.get("view", "")) != "":
			L.append("- 当时看得到：" + str(s["view"]))
		if str(s.get("note", "")) != "":
			L.append("- 备注：" + str(s["note"]))
		if s.get("table", null) != null and s["table"] is Dictionary and s["table"].has("head"):
			L.append("")
			L.append_array(_table_md(s["table"]))
		L.append("")
	L.append("---")
	L.append("")
	L.append("*由《衍时纪 · 朔望新章》本地战报生成。每一步都是当时的快照，不重跑引擎。*")
	return "\n".join(L)


func reset_memory() -> void:
	cur = null
	memory = []
	_runs = []
	_loaded = true
