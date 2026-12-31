extends Node
## Parity — 与 HTML 原版的规则等价护栏（headless）。
## 读 res://data/parity_trace.json（tools/parity_trace.js 用同种子 + 同动作策略跑出的 JS 轨迹），
## 在 Godot 侧用相同种子、相同策略重放，逐字段比对：发牌快照 / 摊牌结果 / 记录 / 终局。

const TRACE_PATH := "res://data/parity_trace.json"

var _errors := 0
var _cases := 0


func _ready() -> void:
	Data.load_all()
	if not FileAccess.file_exists(TRACE_PATH):
		print("PARITY FAILED: 缺少 ", TRACE_PATH, "（先运行 node tools/parity_trace.js）")
		get_tree().quit(1)
		return
	var txt := FileAccess.get_file_as_string(TRACE_PATH)
	var data: Variant = JSON.parse_string(txt)
	if typeof(data) != TYPE_DICTIONARY or not data.has("cases"):
		print("PARITY FAILED: 轨迹 JSON 无法解析")
		get_tree().quit(1)
		return
	for c in data["cases"]:
		_run_case(c)
	if _errors > 0:
		print("PARITY FAILED: cases=", _cases, " errors=", _errors)
	else:
		print("PARITY OK: cases=", _cases)
	await get_tree().create_timer(0.25).timeout
	get_tree().quit(0 if _errors == 0 else 1)


func _u(c: Variant) -> Variant:
	return c["uid"] if c != null else null


func _deal_snap() -> Dictionary:
	var S: Dictionary = Game.S
	var comm: Dictionary = S["community"]
	var top: Array = []
	for i in range(mini(16, S["deck"].size())):
		top.append(_u(S["deck"][i]))
	var pls: Array = []
	for p in S["players"]:
		pls.append([_u(p["open"]), _u(p["hole"])])
	var past: Array = []
	for c in comm["past"]:
		past.append(_u(c))
	return {
		"round": int(S["round"]), "phase": S["phaseLabel"], "rule": S["phaseRule"], "hidden": bool(S["phaseHidden"]),
		"deckTop": top, "players": pls,
		"community": {"past": past, "present": _u(comm["present"]), "future": _u(comm["future"])},
		"order": S["order"].duplicate(), "turn": int(S["turn"]), "pot": int(S["pot"])
	}


func _showdown_snap(sd: Dictionary) -> Dictionary:
	var S: Dictionary = Game.S
	var rows: Array = []
	for x in sd["rows"]:
		var r: Dictionary = x["r"]
		rows.append({
			"idx": int(x["pl"]["idx"]), "kind": r["kind"], "power": int(r["power"]), "powerText": r["powerText"],
			"win": bool(x["win"]), "note": str(x.get("note", ""))
		})
	var chips: Array = []
	for p in S["players"]:
		chips.append(int(p["chips"]))
	var meta: Dictionary = sd["meta"]
	var winners: Array = []
	for w in meta["winners"]:
		winners.append(int(w))
	return {
		"phase": sd["phase"], "rule": sd["rule"], "hidden": bool(sd["hidden"]), "winners": winners, "rows": rows,
		"chips": chips, "carry": int(S["carry"]), "pot": int(S["pot"]), "round": int(S["round"]), "outcome": str(S.get("outcome", ""))
	}


func _history_snap() -> Array:
	var out: Array = []
	for e in Game.S["history"]:
		if e["kind"] == "action":
			out.append(["action", e["who"], e["action"], str(e.get("why", ""))])
		else:
			out.append([e["kind"], str(e.get("text", "")), str(e.get("detail", ""))])
	return out


func _play(mode_id: int, players: int, seed_val: int) -> Dictionary:
	Game.start_game(mode_id, players, seed_val)
	var rounds: Array = []
	var last_round := 0
	var last_sd: Variant = null
	var guard := 0
	while guard < 6000:
		guard += 1
		# 与 JS 轨迹对齐：先把 AI / 跳过推进到「人类决策点 / 摊牌弹窗 / 终局」，
		# 再取快照（JS 侧是 drain 完所有定时器后读 state）。
		while true:
			if Game.is_over():
				break
			if bool(Game.S.get("awaitingContinue", false)):
				break
			var r: String = Game.step()
			if r == "human":
				break
			elif r == "ai":
				Game.ai_act()
			elif r == "skip":
				continue
			elif r == "showdown":
				continue
			elif r == "end":
				break
		var S: Dictionary = Game.S
		if int(S["round"]) != last_round:
			last_round = int(S["round"])
			rounds.append(_deal_snap())
		var sd: Variant = S.get("lastShowdown")
		if sd != null and (last_sd == null or not is_same(sd, last_sd)):
			last_sd = sd
			if rounds.size() > 0:
				rounds[rounds.size() - 1]["showdown"] = _showdown_snap(sd)
		if Game.is_over():
			break
		if bool(S.get("awaitingContinue", false)):
			Game.continue_round()
			continue
		var me: Dictionary = S["players"][0]
		var need := maxi(0, int(S["currentBet"]) - int(me["roundBet"]))
		if need > int(me["chips"]):
			Game.human_allin()
		else:
			Game.human_call()
	var chips: Array = []
	for p in Game.S["players"]:
		chips.append(int(p["chips"]))
	return {
		"rounds": rounds, "history": _history_snap(),
		"final": {
			"chips": chips, "round": int(Game.S["round"]), "won": bool(Game.S.get("won", false)),
			"outcome": str(Game.S.get("outcome", "")), "bestRoundScore": int(Game.S.get("bestRoundScore", 0)),
			"seed": int(Game.S["seed"])
		}
	}


func _diff(path: String, js: Variant, gd: Variant, out: Array) -> void:
	if out.size() >= 8:
		return
	if typeof(js) == TYPE_DICTIONARY and typeof(gd) == TYPE_DICTIONARY:
		for k in js.keys():
			if not gd.has(k):
				out.append("%s.%s 缺失 (JS=%s)" % [path, k, str(js[k])])
				continue
			_diff("%s.%s" % [path, k], js[k], gd[k], out)
		for k in gd.keys():
			if not js.has(k):
				out.append("%s.%s 多余 (GD=%s)" % [path, k, str(gd[k])])
		return
	if typeof(js) == TYPE_ARRAY and typeof(gd) == TYPE_ARRAY:
		if js.size() != gd.size():
			out.append("%s 长度 JS=%d GD=%d" % [path, js.size(), gd.size()])
		for i in range(mini(js.size(), gd.size())):
			_diff("%s[%d]" % [path, i], js[i], gd[i], out)
		return
	if typeof(js) == TYPE_FLOAT or typeof(gd) == TYPE_FLOAT:
		if absf(float(js) - float(gd)) > 1e-6:
			out.append("%s JS=%s GD=%s" % [path, str(js), str(gd)])
		return
	if str(js) != str(gd):
		out.append("%s JS=%s GD=%s" % [path, str(js), str(gd)])


func _run_case(c: Dictionary) -> void:
	_cases += 1
	var mode_id := int(c["mode"])
	var players := int(c["players"])
	var seed_val := int(c["seed"])
	var got := _play(mode_id, players, seed_val)
	var tag := "模式%d %d人 种子%d" % [mode_id, players, seed_val]
	# bestRoundScore 是 Godot 侧为成就/最高分预留的状态字段，JS 原版只存在于结算面板局部变量，
	# 不属于规则等价范围，单独排除。
	var js_final: Dictionary = c["final"].duplicate()
	var gd_final: Dictionary = got["final"].duplicate()
	js_final.erase("bestRoundScore")
	gd_final.erase("bestRoundScore")
	var errs: Array = []
	_diff("rounds", c["rounds"], got["rounds"], errs)
	_diff("history", c["history"], got["history"], errs)
	_diff("final", js_final, gd_final, errs)
	if errs.is_empty():
		print("MATCH  ", tag, "  rounds=", got["rounds"].size(), " history=", got["history"].size())
	else:
		_errors += 1
		print("MISMATCH ", tag)
		for e in errs:
			print("    ", e)
