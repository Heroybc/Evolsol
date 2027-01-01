extends Node
## 对局状态机（Autoload `Game`）—— HTML 版 assets/game.js 的多人局（经典 / 进阶）移植。
## 纯逻辑、同步推进：UI 用 step() 的返回值决定等待与渲染；测试可同步循环驱动。

const MODES := {
	1: {
		"id": 1, "name": "经典 · 朔望月", "sub": "中文日期 · 单挑地猴 · 爆线 16",
		"desc": "和地猴单挑，前 3 回合比牌型，之后比谁更接近 16。",
		"rounds": 8, "switchAt": 4, "deck": "mode1", "bustLine": 16,
		"meta": "8 回合 · 第 4 回合换规则 · 2–5 人"
	},
	2: {
		"id": 2, "name": "进阶 · 朔望月", "sub": "过去 · 现在 · 未来 · 爆线 20",
		"desc": "多人赌桌赢金币，前 3 回合比牌型，后 3 回合比谁更接近 20。",
		"rounds": 6, "switchAt": 4, "deck": "mode2", "bustLine": 20,
		"meta": "6 回合 · 三时纵轴 · 2–5 人"
	},
	3: {
		"id": 3, "name": "无尽 · 衍时纪", "sub": "单人闯关 · 构筑倍率 · 通关后无尽加码",
		"desc": "单人闯关，走完基础 24 关后目标分继续加码，走多远算多远。",
		"rounds": 0, "switchAt": 0, "deck": "mode2", "bustLine": 0, "rogue": true,
		"meta": "8 大轮 × 3 关 + 无尽 · 单人闯关 · 局内构筑"
	}
}

const NAMES_MODE1 := ["地猴", "齐", "陈", "乔"]
const NAMES_MODE2 := ["齐", "陈", "乔", "韩", "宋"]

var S: Dictionary = {}      # 空 = 没有进行中的对局
var rng := Rng.new()


func has_game() -> bool:
	return not S.is_empty()


func is_over() -> bool:
	return not S.is_empty() and bool(S.get("over", false))


func _resolve_seed() -> int:
	var env := OS.get_environment("EVOLSOLA_SEED")
	if env != "":
		return int(env) & 0xFFFFFFFF
	if OS.has_feature("web"):
		var js: Variant = Engine.get_singleton("JavaScriptBridge")
		if js != null:
			var v: Variant = js.eval("(function(){try{var q=new URLSearchParams(location.search).get('seed');return q===null?-1:parseInt(q,10);}catch(e){return -1;}})()", true)
			if v != null and int(float(v)) >= 0:
				return int(float(v)) & 0xFFFFFFFF
	return (Time.get_ticks_usec() ^ randi()) & 0xFFFFFFFF


func _make_players(mode_id: int, num_players: int) -> Array:
	var names: Array = NAMES_MODE1 if mode_id == 1 else NAMES_MODE2
	var players: Array = []
	for i in range(num_players):
		var human := i == 0
		players.append({
			"idx": i, "name": "你" if human else str(names[i - 1]), "human": human,
			"chips": 12, "roundBet": 0, "folded": false, "out": false, "acted": false,
			"open": null, "hole": null, "usedCheat": false, "accuseUsed": false,
			"lifeBet": false, "usedLife": false,
			"lastAction": "", "penalty": 1
		})
	return players


## 开局（对应 JS startGame）。seed_val < 0 时按环境/URL/随机解析。
func start_game(mode_id: int, num_players: int, seed_val: int = -1) -> void:
	if not MODES.has(mode_id):
		mode_id = 1
	num_players = clampi(num_players, 2, 5)
	var M: Dictionary = MODES[mode_id]
	var seed_use := seed_val if seed_val >= 0 else _resolve_seed()
	rng.seed_value(seed_use)

	var deck_all: Array = []
	var src: Array = Data.DECKS[M["deck"]]
	for i in range(src.size()):
		var c: Dictionary = src[i].duplicate(true)
		c["uid"] = "%s-%d" % [M["deck"], i]
		deck_all.append(c)
	# 模式一牌库没有「序」字段：按牌库顺序补齐（节气 = 季内 1-6，节日 = 0）
	if mode_id == 1:
		var cnt: Dictionary = {}
		for c in deck_all:
			if c["type"] == "节气":
				cnt[c["season"]] = int(cnt.get(c["season"], 0)) + 1
				c["order"] = int(cnt[c["season"]])
			else:
				c["order"] = 0

	var players := _make_players(mode_id, num_players)
	var monkey_idx := 1 if mode_id == 1 else -1
	var dealer_base := 1 if mode_id == 1 else rng.rand_int(num_players)

	S = {
		"mode": M, "modeId": mode_id, "deckAll": deck_all, "deck": [],
		"players": players, "round": 0, "pot": 0, "carry": 0,
		"currentBet": 0, "turn": 0, "active": [], "order": [],
		"community": {"past": [], "present": null, "future": null},
		"phaseLabel": "", "phaseRule": "", "phaseHidden": false,
		"known": {"shuo": null, "wang": null},
		"mystery": null, "dealer": dealer_base, "dealerBase": dealer_base,
		"monkeyIdx": monkey_idx, "swapsLeft": 0, "log": [], "lastShowdown": null,
		"history": [], "today": Rules.today_card_name(deck_all), "locked": true,
		"roundStartChips": [], "seed": seed_use, "bestRoundScore": 0, "bestHand": null,
		"over": false, "outcome": "", "awaitingContinue": false, "aiGuess": "",
		"lastEvents": []
	}
	if mode_id == 1:
		_log("开桌：" + M["name"] + " · " + str(num_players) + " 人 · 每人 12 金币。")
		_log("目标：赢下地猴。它出局你获胜，你先出局你落败。", "warn")
	else:
		var flip: bool = rng.next_float() < 0.5
		S["mystery"] = {"shuo": "shape" if flip else "number", "wang": "number" if flip else "shape"}
		S["swapsLeft"] = 2
		_log("开桌：" + M["name"] + " · " + str(num_players) + " 人 · 每人 12 金币。")
		_log("执庄：" + S["players"][dealer_base]["name"] + "。")
		_log("🌙 朔 / 🌕 望 两套规则已扣置，庄家可改判一次。", "warn")
	S["achBefore"] = Ach.unlocked.keys()
	Ach.fire({"type": "gameStart", "mode": mode_id})
	_next_round()


func _log(t: String, cls: String = "") -> void:
	S["log"].append({"t": t, "cls": cls})
	if S["log"].size() > 80:
		S["log"].pop_front()


func _record(e: Dictionary) -> void:
	if S.is_empty():
		return
	e["round"] = S["round"]
	e["phase"] = S["phaseLabel"]
	S["history"].append(e)
	if S["history"].size() > 500:
		S["history"].pop_front()


func _moon_icon() -> String:
	if int(S["modeId"]) == 2 and bool(S["phaseHidden"]):
		return "🌗"
	return "🌙" if S["phaseLabel"] == "朔" else "🌕"


func moon_name() -> String:
	if S["phaseLabel"] == "朔":
		return "朔 · 新月（上半局，比牌型）"
	return "望 · 满月（下半局，比十六点）"


func phase_text() -> String:
	var seg := "🌙 朔段" if S["phaseLabel"] == "朔" else "🌕 望段"
	if int(S["modeId"]) == 2 and bool(S["phaseHidden"]):
		return seg + " · 规则未揭晓"
	return seg + " · " + ("比牌型" if S["phaseRule"] == "shape" else "比十六点")


func rule_name(r: String) -> String:
	return "形 · 比牌型" if r == "shape" else "和 · 比十六点"


func rule_chip_text() -> String:
	if int(S["modeId"]) == 1:
		return "目标：赢下地猴"
	var t: Array = []
	var known: Dictionary = S["known"]
	if known["shuo"] == null and known["wang"] == null:
		t.append("朔望未揭晓")
	else:
		t.append("🌙 " + (rule_name(known["shuo"]) if known["shuo"] != null else "未揭晓"))
		t.append("🌕 " + (rule_name(known["wang"]) if known["wang"] != null else "未揭晓"))
	if int(S["dealer"]) == 0:
		t.append("你执庄")
	return "　·　".join(t)


func dealer_text() -> String:
	if S["dealer"] == null:
		return ""
	var nm: String = S["players"][int(S["dealer"])]["name"]
	if int(S["modeId"]) == 1 or nm == "地猴":
		return "庄 · 地猴"
	return "庄 · 地猴（%s执庄）" % nm


# ============================== 回合 ==============================
func _next_round() -> void:
	S["round"] = int(S["round"]) + 1
	if int(S["round"]) > int(S["mode"]["rounds"]):
		end_game()
		return

	var comm: Dictionary = S["community"]
	if int(S["modeId"]) == 2 and comm["present"] != null:
		comm["past"].push_front(comm["present"])
		if comm["past"].size() > 2:
			comm["past"].pop_back()

	S["deck"] = rng.shuffled(S["deckAll"])
	var p := 0
	var deck: Array = S["deck"]
	for pl in S["players"]:
		if pl["out"]:
			pl["open"] = null
			pl["hole"] = null
			continue
		pl["open"] = deck[p]
		p += 1
		pl["hole"] = deck[p]
		p += 1
		pl["roundBet"] = 0
		pl["folded"] = false
		pl["acted"] = false
		pl["lastAction"] = ""
		pl["accuseUsed"] = false
		pl["lifeBet"] = false
	if int(S["modeId"]) == 2:
		comm["present"] = comm["future"] if comm["future"] != null else deck[p]
		if comm["future"] != null:
			comm["future"] = deck[p]
			p += 1
		else:
			p += 1
			comm["future"] = deck[p]
			p += 1
	else:
		comm["present"] = deck[p]
		p += 1

	var is_shuo: bool = int(S["round"]) < int(S["mode"]["switchAt"])
	S["phaseLabel"] = "朔" if is_shuo else "望"
	if int(S["modeId"]) == 2:
		var k := "shuo" if is_shuo else "wang"
		var known: Dictionary = S["known"]
		var mystery: Dictionary = S["mystery"]
		S["phaseRule"] = known[k] if known[k] != null else mystery[k]
		S["phaseHidden"] = known[k] == null
	else:
		S["phaseRule"] = "shape" if is_shuo else "number"
		S["phaseHidden"] = false
	S["aiGuess"] = S["phaseRule"]

	# 门票
	var ticket := 0
	for pl in S["players"]:
		if pl["out"]:
			continue
		var pay := mini(1, int(pl["chips"]))
		pl["chips"] = int(pl["chips"]) - pay
		pl["roundBet"] = int(pl["roundBet"]) + pay
		ticket += pay
	S["pot"] = int(S["pot"]) + ticket
	if int(S["carry"]) > 0:
		S["pot"] = int(S["pot"]) + int(S["carry"])
		_log("上一回合流局留下的 " + str(S["carry"]) + " 金币滚进本回合的奖池。", "hi")
		S["carry"] = 0
	var rsc: Array = []
	for pl in S["players"]:
		rsc.append(int(pl["chips"]))
	S["roundStartChips"] = rsc

	S["currentBet"] = 1
	var active: Array = []
	for pl in S["players"]:
		if not pl["out"]:
			active.append(pl)
	S["active"] = active

	# 说话顺序：明牌点数最大者先说，绕一圈，庄家最后收尾
	var first := 0
	var bv := -1
	for pl in active:
		var v := int(pl["open"]["sum"]) if int(S["modeId"]) == 1 else int(pl["open"]["dayPoint"])
		if v > bv:
			bv = v
			first = int(pl["idx"])
	var ring: Array = []
	for i in range(S["players"].size()):
		ring.append((first + i) % S["players"].size())
	var order: Array = []
	for i in ring:
		if not S["players"][i]["out"] and i != int(S["dealer"]):
			order.append(i)
	for i in ring:
		if not S["players"][i]["out"] and i == int(S["dealer"]):
			order.append(i)
	S["order"] = order
	S["turn"] = order[0] if order.size() > 0 else 0

	_log("第 " + str(S["round"]) + " 回合 · " + _moon_icon() + " " + str(S["phaseLabel"]) + "段｜奖池 " +
		str(S["pot"]) + " 金币｜" + str(S["players"][first]["name"]) + " 先说话，庄家最后收尾。")
	if bool(S["phaseHidden"]):
		_log("本段规则扣置中，摊牌揭晓。", "warn")
	var order_txt := ""
	if order.size() > 0:
		var nm_list: Array = []
		for i in order:
			nm_list.append(S["players"][i]["name"])
		order_txt = "说话顺序：" + " → ".join(nm_list) + "（庄家 " + str(S["players"][int(S["dealer"])]["name"]) + " 压轴）。"
	var present: Dictionary = comm["present"]
	_record({
		"kind": "deal",
		"text": "第 " + str(S["round"]) + " 回合 · " + _moon_icon() + " " + str(S["phaseLabel"]) + "段 开始发行",
		"detail": "公共牌是「" + str(present["name"]) + "（" + str(present["sub"]) + "）」。每人交 1 枚金币门票，奖池来到 " +
			str(S["pot"]) + " 枚。" + order_txt + (" ⚠ 本段规则尚未揭晓。" if bool(S["phaseHidden"]) else "")
	})
	S["locked"] = true
	S["awaitingContinue"] = false


## 推进一步。返回：human / ai / skip / showdown / end
func step() -> String:
	if S.is_empty() or bool(S.get("over", false)):
		return "end"
	var alive: Array = []
	for x in S["players"]:
		if not x["out"] and not x["folded"]:
			alive.append(x)
	if alive.size() <= 1:
		_showdown()
		return "showdown"
	var settled := true
	for x in alive:
		if not (x["lifeBet"] or int(x["chips"]) <= 0 or (int(x["roundBet"]) >= int(S["currentBet"]) and x["acted"])):
			settled = false
			break
	if settled:
		_showdown()
		return "showdown"

	var pl: Dictionary = S["players"][int(S["turn"])]
	if pl["out"] or pl["folded"] or int(pl["chips"]) <= 0 or pl["lifeBet"]:
		_advance()
		return "skip"

	S["locked"] = false
	if pl["human"]:
		return "human"
	S["locked"] = true
	S["aiDelay"] = 560 + rng.rand_int(520)
	return "ai"


func _advance() -> void:
	var order: Array = S["order"]
	if order.is_empty():
		S["turn"] = (int(S["turn"]) + 1) % S["players"].size()
		return
	var i := order.find(int(S["turn"]))
	for k in range(1, order.size() + 1):
		var t: int = order[(i + k) % order.size()]
		if not S["players"][t]["out"]:
			S["turn"] = t
			return


func human_fold() -> void:
	_act(S["players"][0], "fold", 0, "你选择弃牌，这一回合不跟了。")


func human_call() -> void:
	_act(S["players"][0], "call", 0, "你选择跟注。")


func human_raise(n: int) -> void:
	_act(S["players"][0], "raise", n, "你选择加注施压。")


func human_allin() -> void:
	_act(S["players"][0], "allin", 0, "你把全部金币一次押上。")


func human_swap() -> void:
	if int(S["swapsLeft"]) <= 0 or not bool(S["phaseHidden"]):
		return
	var m: Dictionary = S["mystery"]
	var t: Variant = m["shuo"]
	m["shuo"] = m["wang"]
	m["wang"] = t
	m["swapped"] = true
	S["swapsLeft"] = int(S["swapsLeft"]) - 1
	S["phaseRule"] = m["shuo"] if S["phaseLabel"] == "朔" else m["wang"]
	S["aiGuess"] = S["phaseRule"]
	_log("你改判了朔望。没有人看见。", "warn")


func _act(pl: Dictionary, kind: String, amount: int, why: String) -> void:
	if bool(S["locked"]) and pl["human"]:
		return
	if pl["folded"] or pl["out"]:
		return
	S["locked"] = true
	var need_before := maxi(0, int(S["currentBet"]) - int(pl["roundBet"]))
	var pot_gain := 0

	if kind == "fold":
		pl["folded"] = true
		pl["acted"] = true
		pl["lastAction"] = "弃牌"
		_log(pl["name"] + " 弃牌。")
	elif kind == "call":
		var need := mini(int(S["currentBet"]) - int(pl["roundBet"]), int(pl["chips"]))
		pl["chips"] = int(pl["chips"]) - need
		pl["roundBet"] = int(pl["roundBet"]) + need
		S["pot"] = int(S["pot"]) + need
		pot_gain = need
		pl["acted"] = true
		pl["lastAction"] = ("跟注 " + str(need)) if need > 0 else "跟注"
		_log(pl["name"] + (" 跟注 " + str(need) + " 金币。" if need > 0 else " 跟注。"))
	elif kind == "raise":
		var cap := 1 if (int(S["modeId"]) == 2 and int(pl["idx"]) == int(S["dealer"])) else 2
		var target := int(S["currentBet"]) + mini(amount, cap)
		var need := mini(target - int(pl["roundBet"]), int(pl["chips"]))
		pl["chips"] = int(pl["chips"]) - need
		pl["roundBet"] = int(pl["roundBet"]) + need
		S["pot"] = int(S["pot"]) + need
		pot_gain = need
		S["currentBet"] = maxi(int(S["currentBet"]), int(pl["roundBet"]))
		pl["acted"] = true
		pl["lastAction"] = "加注到 " + str(S["currentBet"])
		for o in S["active"]:
			if int(o["idx"]) != int(pl["idx"]) and not o["folded"] and int(o["roundBet"]) < int(S["currentBet"]):
				o["acted"] = false
		_log(pl["name"] + " 加注到 " + str(S["currentBet"]) + " 金币。", "hi")
	elif kind == "allin":
		var need := int(pl["chips"])
		pl["chips"] = 0
		pl["roundBet"] = int(pl["roundBet"]) + need
		S["pot"] = int(S["pot"]) + need
		pot_gain = need
		S["currentBet"] = maxi(int(S["currentBet"]), int(pl["roundBet"]))
		pl["acted"] = true
		pl["lastAction"] = "梭哈 " + str(pl["roundBet"]) + " 金币"
		for o in S["active"]:
			if int(o["idx"]) != int(pl["idx"]) and not o["folded"] and int(o["roundBet"]) < int(S["currentBet"]):
				o["acted"] = false
		_log(pl["name"] + " 梭哈，把 " + str(pl["roundBet"]) + " 金币全押上！", "warn")
	elif kind == "life":
		pl["lifeBet"] = true
		pl["usedLife"] = true
		pl["acted"] = true
		pl["lastAction"] = "赌命"
		_log(pl["name"] + " 赌命！本回合不再投币，赢则夺人金币，输则当场出局。", "warn")
		if int(pl["idx"]) == 0:
			Ach.fire({"type": "lifeUse"})

	_record({
		"kind": "action", "who": pl["name"], "idx": int(pl["idx"]), "human": bool(pl["human"]),
		"action": _action_label(kind, amount, pl, need_before), "why": why,
		"view": view_text(pl)
	})
	S["lastPotGain"] = pot_gain
	_advance()


# ============================== AI ==============================
func _ai_strength(pl: Dictionary) -> float:
	var rule: String = S["phaseRule"]
	if int(S["modeId"]) == 2 and bool(S["phaseHidden"]) and int(pl["idx"]) != int(S["dealer"]) and int(S["dealer"]) != 0:
		rule = S["aiGuess"]
	if rule == "shape":
		var cards: Array = [pl["open"], pl["hole"], S["community"]["present"]]
		var pool := Rules.build_pool(cards, int(S["modeId"]))
		var hands := Rules.detect_hands(pool)
		var combos := _combos_for(pl, cards, pool, hands)
		if int(S["modeId"]) == 1:
			var b := Rules.best_poker(pool)
			return clampf(float(b["rank"]) / 8.0 * 0.9 + rng.next_float() * 0.15, 0.05, 1.0)
		var r := Rules.score_shape(cards, pool, hands, combos, int(S["modeId"]))
		return clampf(float(r["score"]) / 900.0, 0.05, 1.0)
	var own: Array = [pl["open"], pl["hole"]]
	var r16 := Rules.best_sixteen(own, S["community"]["present"], int(S["modeId"]), int(S["mode"]["bustLine"]))
	if r16["bust"]:
		return 0.05
	if int(r16["total"]) == int(S["mode"]["bustLine"]):
		return 1.0
	if int(r16["total"]) == int(S["mode"]["bustLine"]) - 1:
		return 0.9
	if int(r16["total"]) >= int(S["mode"]["bustLine"]) - 3:
		return 0.72
	if int(r16["total"]) >= int(S["mode"]["bustLine"]) - 5:
		return 0.6
	return 0.35


## 让当前 AI 行动（step() 返回 "ai" 之后调用）
func ai_act() -> void:
	var pl: Dictionary = S["players"][int(S["turn"])]
	var raw := _ai_strength(pl)
	var st := raw * (0.85 + rng.next_float() * 0.3)
	var need := int(S["currentBet"]) - int(pl["roundBet"])
	var pot_odds := float(need) / float(maxi(1, int(S["pot"]) + need))
	var pct := str(int(round(raw * 100.0))) + "%"
	var kind := "call"
	var amount := 0
	var why := ""

	if st < 0.3 and need > 0:
		kind = "fold"
		why = "算下来牌力只有 " + pct + "，还要再掏 " + str(need) + " 枚金币去跟，不值得。"
	elif st < 0.45 and float(need) > pot_odds * 3.0:
		kind = "fold"
		why = "要跟 " + str(need) + " 枚，而奖池才 " + str(S["pot"]) + " 枚，赔率太差，放弃。"
	elif not pl["usedLife"] and int(S["round"]) >= 2 and st > 0.88 and (int(pl["chips"]) <= 4 or rng.next_float() < 0.10):
		kind = "life"
		why = "牌力 " + pct + "，手上只剩 " + str(pl["chips"]) + " 枚，与其慢慢被磨死，不如赌命搏一把。"
	elif st > 0.82 and rng.next_float() < 0.55 and int(pl["chips"]) > need + 1:
		kind = "raise"
		amount = 1 + (1 if rng.next_float() < 0.35 else 0)
		why = "牌力 " + pct + "，主动加注施压，顺便把奖池做大。"
	elif st > 0.96 and rng.next_float() < 0.08 and int(pl["chips"]) > 0:
		kind = "allin"
		why = "牌力 " + pct + "，几乎是最好的一手，直接梭哈。"
	else:
		kind = "call"
		why = ("牌力 " + pct + "，跟注 " + str(need) + " 枚" +
			("（奖池 " + str(S["pot"]) + " 枚，赔率划得来）" if need > 0 else "（不用再掏钱）") + "，先看下去。")
	_act(pl, kind, amount, why)


# ============================== 结算 ==============================
func _combos_for(pl: Dictionary, cards: Array, pool: Dictionary, hands: Array) -> Array:
	if int(S["modeId"]) == 1:
		return []
	var extra: Array = S["community"]["past"] if int(S["modeId"]) == 2 else []
	var all: Array = cards.duplicate()
	for c in extra:
		if c != null:
			all.append(c)
	return Rules.combo_check(all, pool, hands, {"today": S["today"]})


func _seq_key(pl: Dictionary) -> int:
	var os: Array = []
	for c in [pl["open"], pl["hole"]]:
		if c != null:
			os.append(int(c["order"]) if int(c.get("order", 0)) > 0 else 7)
	if os.is_empty():
		return -7
	return -int(os.min())


func _open_point(pl: Dictionary) -> int:
	if pl["open"] == null:
		return 0
	return int(pl["open"]["sum"]) if int(S["modeId"]) == 1 else int(pl["open"]["dayPoint"])


func _cmp_tie(a: Array, b: Array) -> int:
	var n := maxi(a.size(), b.size())
	for i in range(n):
		var x := int(a[i]) if i < a.size() else 0
		var y := int(b[i]) if i < b.size() else 0
		if x != y:
			return 1 if x > y else -1
	return 0


func _player_result(pl: Dictionary) -> Dictionary:
	var own: Array = []
	for c in [pl["open"], pl["hole"]]:
		if c != null:
			own.append(c)
	if S["phaseRule"] == "shape":
		var all: Array = own.duplicate()
		all.append(S["community"]["present"])
		var pool := Rules.build_pool(all, int(S["modeId"]))
		var hands := Rules.detect_hands(pool)
		var combos := _combos_for(pl, all, pool, hands)
		if int(S["modeId"]) == 1:
			var b := Rules.best_poker(pool)
			var tie: Array = [int(b["rank"])]
			tie.append_array(b["vec"])
			tie.append(_seq_key(pl))
			tie.append(_open_point(pl))
			tie.append(-int(pl["idx"]))
			return {
				"kind": "shape", "cards": all, "pool": pool, "hands": hands, "poker": b,
				"power": int(b["rank"]) * 1000 + int(b["tiebreak"]), "powerText": b["name"],
				"tie": tie
			}
		var r := Rules.score_shape(all, pool, hands, combos, int(S["modeId"]))
		var dsum := 0
		for d in pool["digits"]:
			if not d["wild"]:
				dsum += int(d["v"])
		var tie2: Array = [int(r["score"]), dsum, _seq_key(pl), _open_point(pl), -int(pl["idx"])]
		return {
			"kind": "shape", "cards": all, "pool": pool, "hands": hands, "combos": combos,
			"score": r, "power": int(r["score"]), "powerText": str(r["score"]) + " 分", "tie": tie2
		}
	var r16 := Rules.best_sixteen(own, S["community"]["present"], int(S["modeId"]), int(S["mode"]["bustLine"]))
	var tie3: Array = [-1 if r16["bust"] else int(r16["total"]), int(r16["noPublic"]), _seq_key(pl), _open_point(pl), -int(pl["idx"])]
	return {
		"kind": "number", "cards": own, "sixteen": r16,
		"power": -1 if r16["bust"] else int(r16["total"]),
		"powerText": (str(r16["total"]) + " 爆") if r16["bust"] else (str(r16["total"]) + " 点"),
		"tie": tie3
	}


func _showdown() -> void:
	var alive: Array = []
	for x in S["players"]:
		if not x["out"] and not x["folded"]:
			alive.append(x)
	if alive.size() == 1:
		var won_pot := int(S["pot"])
		alive[0]["chips"] = int(alive[0]["chips"]) + int(S["pot"])
		_log(alive[0]["name"] + " 无人应战，收下 " + str(S["pot"]) + " 金币。", "hi")
		S["pot"] = 0
		_finish_round([{"pl": alive[0], "r": _player_result(alive[0]), "win": true}],
			{"winners": [int(alive[0]["idx"])], "pot": won_pot, "note": "其余人都弃牌了，无人应战。"})
		return

	var rows: Array = []
	for pl in alive:
		rows.append({"pl": pl, "r": _player_result(pl), "win": false})
	var valid: Array = []
	for x in rows:
		if int(x["r"]["power"]) >= 0:
			valid.append(x)
	if valid.size() == 0:
		var lost_pot := int(S["pot"])
		_log("全员爆点，月晦 —— 池子滚入下一回合。", "warn")
		Ach.fire({"type": "moonless"})
		S["carry"] = int(S["pot"])
		S["pot"] = 0
		_finish_round(rows, {"winners": [], "pot": lost_pot, "note": "全员爆点（月晦），奖池滚进下一回合。"})
		return

	var me_row0: Dictionary = {}
	for x in rows:
		if int(x["pl"]["idx"]) == 0:
			me_row0 = x
			break
	valid.sort_custom(func(x, y): return _cmp_tie(x["r"]["tie"], y["r"]["tie"]) > 0)
	var winners: Array = [valid[0]]
	var tie_levels: Array
	if S["phaseRule"] == "shape":
		tie_levels = ["牌型", "数值", "牌序", "明牌点数", "座位"] if int(S["modeId"]) == 1 else ["总分", "数字和", "牌序", "明牌点数", "座位"]
	else:
		tie_levels = ["点数", "自有牌点数", "牌序", "明牌点数", "座位"]
	var decided_by := ""
	if valid.size() > 1:
		var a: Array = valid[0]["r"]["tie"]
		var b: Array = valid[1]["r"]["tie"]
		for i in range(1, maxi(a.size(), b.size())):
			var av := int(a[i]) if i < a.size() else 0
			var bv := int(b[i]) if i < b.size() else 0
			if av != bv:
				var a0 := int(a[0]) if a.size() > 0 else 0
				var b0 := int(b[0]) if b.size() > 0 else 0
				if a0 == b0:
					decided_by = str(tie_levels[i]) if i < tie_levels.size() else ""
				break
	winners[0]["note"] = ("同为" + str(tie_levels[0]) + "，比" + decided_by + " 分出高低") if decided_by != "" else ""
	var share := int(int(S["pot"]) / winners.size())
	for w in winners:
		w["pl"]["chips"] = int(w["pl"]["chips"]) + share
	var rem := int(S["pot"]) - share * winners.size()
	if rem > 0:
		winners[0]["pl"]["chips"] = int(winners[0]["pl"]["chips"]) + rem
	_log(winners[0]["pl"]["name"] + " 以 " + str(winners[0]["r"]["powerText"]) + " 赢下 " + str(S["pot"]) + " 金币。" +
		("（同为" + str(tie_levels[0]) + "，比" + decided_by + " 分出高低）" if decided_by != "" else ""), "hi")
	var pot_was := int(S["pot"])
	S["pot"] = 0
	for w in winners:
		w["win"] = true

	# 成就/最高分记录：只统计你自己
	if not me_row0.is_empty():
		if me_row0["r"]["kind"] == "shape":
			var sc := 0
			if me_row0["r"].has("score"):
				sc = int(me_row0["r"]["score"]["score"])
			if sc > int(S["bestRoundScore"]):
				S["bestRoundScore"] = sc
				S["bestHand"] = {"cards": me_row0["r"]["cards"].duplicate(), "hands": me_row0["r"]["hands"].duplicate()}
			var seasons := {}
			for c in me_row0["r"]["cards"]:
				seasons[str(c["season"])] = true
			Ach.fire({"type": "shape", "hands": me_row0["r"]["hands"], "score": sc, "seasons": seasons.size()})
		else:
			var six: Dictionary = me_row0["r"]["sixteen"]
			Ach.fire({"type": "number", "total": int(six["total"]), "line": int(S["mode"]["bustLine"]), "bust": bool(six["bust"])})
		var human_won := false
		for w in winners:
			if int(w["pl"]["idx"]) == 0:
				human_won = true
		if human_won:
			var chips_before: int = int(S["roundStartChips"][0]) if S["roundStartChips"].size() > 0 else int(S["players"][0]["chips"])
			Ach.fire({"type": "roundWin", "phase": S["phaseLabel"], "pot": pot_was, "chipsBefore": chips_before})
			if bool(S["players"][0]["usedCheat"]):
				Ach.fire({"type": "cheatWin"})

	var win_names: Array = []
	for w in winners:
		win_names.append(w["pl"]["name"])
	var rows_txt: Array = []
	for x in rows:
		rows_txt.append(x["pl"]["name"] + " " + str(x["r"]["powerText"]) + ("（胜）" if x["win"] else ""))
	_record({
		"kind": "result",
		"text": "第 " + str(S["round"]) + " 回合结算 · " + ("🌙 朔段" if S["phaseLabel"] == "朔" else "🌕 望段") +
			"比" + ("牌型" if S["phaseRule"] == "shape" else "点数") + "：" + "、".join(win_names) + " 赢下 " + str(pot_was) + " 枚金币",
		"detail": "　|　".join(rows_txt) + "　·　获奖者当时的判断依据见上方各条记录"
	})

	# 节日牌附加效果（全部为筹码转移或进入下回合池）
	for x in rows:
		if not x["r"].has("score") or x["r"]["score"] == null:
			continue
		var r: Dictionary = x["r"]["score"]
		if int(r["toCarry"]) > 0:
			var pay := mini(int(r["toCarry"]), int(x["pl"]["chips"]))
			x["pl"]["chips"] = int(x["pl"]["chips"]) - pay
			S["carry"] = int(S["carry"]) + pay
		if int(r["takeFromWinner"]) > 0 and not x["win"] and winners.size() > 0:
			var from: Dictionary = winners[0]["pl"]
			if int(from["chips"]) > 0:
				from["chips"] = int(from["chips"]) - 1
				x["pl"]["chips"] = int(x["pl"]["chips"]) + 1
				_log(x["pl"]["name"] + " 端午辟邪，自 " + str(from["name"]) + " 取回 1 金币。")
		if bool(r["rob"]):
			var others: Array = []
			for y in rows:
				if int(y["pl"]["idx"]) != int(x["pl"]["idx"]) and int(y["pl"]["chips"]) > 0:
					others.append(y)
			others.sort_custom(func(a, b): return int(a["pl"]["chips"]) > int(b["pl"]["chips"]))
			if others.size() > 0:
				others[0]["pl"]["chips"] = int(others[0]["pl"]["chips"]) - 1
				x["pl"]["chips"] = int(x["pl"]["chips"]) + 1
				_log(x["pl"]["name"] + " 中元施孤，自 " + str(others[0]["pl"]["name"]) + " 取 1 金币。")

	# 赌命结算
	var life_rows: Array = []
	for x in rows:
		if x["pl"]["lifeBet"]:
			life_rows.append(x)
	for x in life_rows:
		if not x["win"]:
			continue
		var got := 0
		for y in rows:
			if int(y["pl"]["idx"]) == int(x["pl"]["idx"]):
				continue
			var take := mini(3, int(y["pl"]["chips"]))
			y["pl"]["chips"] = int(y["pl"]["chips"]) - take
			got += take
		x["pl"]["chips"] = int(x["pl"]["chips"]) + got
		_log("💀 " + str(x["pl"]["name"]) + " 赌命成功，从其他人手里夺走 " + str(got) + " 枚金币！", "hi")
		if int(x["pl"]["idx"]) == 0:
			Ach.fire({"type": "lifeWin"})
	for x in life_rows:
		if x["win"]:
			continue
		var lost := int(x["pl"]["chips"])
		x["pl"]["chips"] = 0
		if winners.size() > 0 and lost > 0:
			var each := int(lost / winners.size())
			for w in winners:
				w["pl"]["chips"] = int(w["pl"]["chips"]) + each
			var rem2 := lost - each * winners.size()
			if rem2 > 0:
				winners[0]["pl"]["chips"] = int(winners[0]["pl"]["chips"]) + rem2
		elif lost > 0:
			S["carry"] = int(S["carry"]) + lost
		_log("💀 " + str(x["pl"]["name"]) + " 赌命失败，" + str(lost) + " 枚金币尽归赢家，当场出局。", "warn")
	for x in rows:
		if x["pl"]["usedCheat"]:
			x["pl"]["cheated"] = true

	var win_idx: Array = []
	for w in winners:
		win_idx.append(int(w["pl"]["idx"]))
	_finish_round(rows, {"winners": win_idx, "pot": pot_was, "decidedBy": decided_by, "note": ""})


func _finish_round(rows: Array, meta: Dictionary) -> void:
	S["lastShowdown"] = {"rows": rows, "phase": S["phaseLabel"], "rule": S["phaseRule"], "hidden": S["phaseHidden"], "meta": meta}
	if int(S["modeId"]) == 2 and bool(S["phaseHidden"]):
		var k := "shuo" if int(S["round"]) < int(S["mode"]["switchAt"]) else "wang"
		S["known"][k] = S["mystery"][k]
		_log("揭晓：" + ("🌙 朔段" if k == "shuo" else "🌕 望段") + " 实际比的是「" + rule_name(S["mystery"][k]) + "」。", "warn")
	for pl in S["players"]:
		if int(pl["chips"]) <= 0 and not pl["out"]:
			pl["out"] = true
			_log(pl["name"] + " 金币用尽，退出本局。", "warn")
	S["locked"] = true
	S["awaitingContinue"] = true
	if int(S["modeId"]) == 1:
		var me: Dictionary = S["players"][0]
		var monkey: Dictionary = S["players"][int(S["monkeyIdx"])]
		if monkey["out"]:
			S["outcome"] = "win"
		elif me["out"]:
			S["outcome"] = "lose"


func continue_round() -> void:
	S["awaitingContinue"] = false
	if S.is_empty() or bool(S["over"]):
		return
	var me: Dictionary = S["players"][0]
	if int(S["modeId"]) == 1 and str(S["outcome"]) != "":
		end_game()
		return
	if me["out"]:
		_log("你的金币已用尽，本局到此为止。", "warn")
		end_game()
		return
	var alive: Array = []
	for x in S["players"]:
		if not x["out"]:
			alive.append(x)
	if alive.size() <= 1:
		end_game()
		return
	_next_round()


func end_game() -> void:
	if S.is_empty() or bool(S["over"]):
		return
	S["over"] = true
	S["awaitingContinue"] = false
	var rank: Array = S["players"].duplicate()
	rank.sort_custom(func(a, b): return int(a["chips"]) > int(b["chips"]))
	var me: Dictionary = S["players"][0]
	var won := false
	if int(S["modeId"]) == 1:
		var monkey: Dictionary = S["players"][int(S["monkeyIdx"])]
		if str(S["outcome"]) != "":
			won = str(S["outcome"]) == "win"
		else:
			won = int(me["chips"]) > int(monkey["chips"])
	else:
		won = int(rank[0]["idx"]) == 0
	S["rank"] = rank
	S["won"] = won
	Ach.fire({"type": "gameEnd", "mode": int(S["modeId"]), "coins": int(me["chips"]),
		"outcome": (str(S["outcome"]) if str(S["outcome"]) != "" else null)})
	var newly: Array = []
	var before: Array = S.get("achBefore", [])
	for k in Ach.unlocked.keys():
		if not before.has(k):
			newly.append(k)
	S["newAch"] = newly


# ============================== 出千 / 喝破 ==============================
func human_cheat() -> void:
	if S.is_empty():
		return
	var me: Dictionary = S["players"][0]
	if me["usedCheat"] or bool(S["locked"]):
		return
	me["usedCheat"] = true
	var top: Variant = null
	if S["deck"].size() > 0:
		top = S["deck"].pop_back()
	if top != null:
		me["hole"] = top
	_log("你不动声色地换了一张暗牌……", "warn")


func accuse(target_idx: int) -> void:
	if S.is_empty():
		return
	var me: Dictionary = S["players"][0]
	if target_idx < 0 or target_idx >= S["players"].size():
		return
	var t: Dictionary = S["players"][target_idx]
	if me["accuseUsed"] or t["out"] or t["folded"]:
		return
	me["accuseUsed"] = true
	if t["usedCheat"]:
		var take := mini(3, int(t["chips"]))
		t["chips"] = int(t["chips"]) - take
		me["chips"] = int(me["chips"]) + take
		t["penalty"] = 0.5
		_log("你喝破 " + str(t["name"]) + " 出千 —— 属实！对方赔你 " + str(take) + " 金币，本回合倍率减半。", "hi")
		Ach.fire({"type": "accuse", "ok": true})
	else:
		var pay := mini(1, int(me["chips"]))
		me["chips"] = int(me["chips"]) - pay
		t["chips"] = int(t["chips"]) + pay
		_log("你喝破 " + str(t["name"]) + " —— 冤枉了，赔对方 " + str(pay) + " 金币。", "warn")
		Ach.fire({"type": "accuse", "ok": false})


# ============================== 文案辅助 ==============================
func _val_of(c: Dictionary) -> int:
	return int(c["sum"]) if int(S["modeId"]) == 1 else int(c["dayPoint"])


func _val_name() -> String:
	return "合计" if int(S["modeId"]) == 1 else "日点"


func _action_label(kind: String, amount: int, pl: Dictionary, need: int) -> String:
	if kind == "fold":
		return "弃牌"
	if kind == "call":
		return ("跟注 " + str(need) + " 枚") if need > 0 else "跟注（已平）"
	if kind == "raise":
		return "加注到 " + str(S["currentBet"]) + " 枚"
	if kind == "allin":
		return "梭哈 " + str(pl["roundBet"]) + " 枚"
	if kind == "life":
		return "赌命"
	return kind


func view_text(pl: Dictionary) -> String:
	var L := int(S["mode"]["bustLine"])
	var pub: Variant = S["community"]["present"]
	var own: Array = []
	for c in [pl["open"], pl["hole"]]:
		if c != null:
			own.append(c)
	var bits: Array = []
	if pl["open"] != null:
		bits.append("明牌 " + str(pl["open"]["name"]) + "（" + _val_name() + " " + str(_val_of(pl["open"])) + "）")
	if pl["hole"] != null:
		bits.append("暗牌 " + str(pl["hole"]["name"]) + "（" + _val_name() + " " + str(_val_of(pl["hole"])) + "）")
	if pub != null:
		bits.append("公共牌 " + str(pub["name"]) + "（" + _val_name() + " " + str(_val_of(pub)) + "）")
	if int(S["modeId"]) == 2 and S["community"]["future"] != null:
		var fut: Dictionary = S["community"]["future"]
		bits.append("未来牌 " + str(fut["name"]) + "（" + _val_name() + " " + str(_val_of(fut)) + "，下回合才用）")
	var parts: Array = ["看得到：" + "，".join(bits)]
	if S["phaseRule"] == "shape":
		var all: Array = own.duplicate()
		if pub != null:
			all.append(pub)
		var pool := Rules.build_pool(all, int(S["modeId"]))
		var hands := Rules.detect_hands(pool)
		var combos := _combos_for(pl, all, pool, hands)
		var digs: Array = []
		for d in pool["digits"]:
			digs.append("万能" if d["wild"] else str(d["v"]))
		var dig := "算得出：数字池 " + " ".join(digs) + "，"
		if int(S["modeId"]) == 1:
			parts.append(dig + "最高牌型「" + str(Rules.best_poker(pool)["name"]) + "」")
		else:
			var r := Rules.score_shape(all, pool, hands, combos, int(S["modeId"]))
			var htxt := "、".join(hands) if hands.size() > 0 else "散牌"
			var ctxt := ""
			if combos.size() > 0:
				var cn: Array = []
				for c in combos:
					cn.append(c["name"])
				ctxt = "（combo：" + "、".join(cn) + "）"
			parts.append(dig + "成立 " + htxt + "，估分 " + str(r["score"]) + ctxt)
	else:
		var no_pub := 0
		for c in own:
			no_pub += _val_of(c)
		var with_pub := no_pub + (_val_of(pub) if pub != null else 0)
		var r16 := Rules.best_sixteen(own, pub, int(S["modeId"]), L)
		parts.append("算得出：自有牌 " + str(no_pub) + " 点，加公共牌 " + str(with_pub) + " 点（爆线 " + str(L) +
			"），最佳取值 " + str(r16["total"]) + " 点" + (" → 已经爆了" if r16["bust"] else ""))
	if int(S["modeId"]) == 2 and bool(S["phaseHidden"]):
		parts.append("⚠ 本段规则还没揭晓，只能两套都估一遍")
	return "　·　".join(parts)
