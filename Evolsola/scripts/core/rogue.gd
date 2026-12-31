extends Node
## 衍时纪 · 单人闯关（HTML 版 assets/rogue.js 的逐函数移植）。
## 状态机：pending["kind"] 告诉 UI 现在该弹哪一层：
##   blind_select / skip_reward / shop / relic / tier_done / clear_result / cashout / end
## 结算、商店、成就、战报、每日挑战的事件都在这里触发。

signal changed

var rng := Rng.new()
var R: Dictionary = {}          # 本局
var B: Dictionary = {}          # 本关
var SHOP: Dictionary = {}       # 当前商店
var pending: Dictionary = {}    # 当前浮层
var last_msg: String = ""       # 最近一条提示（UI 日志）
var fresh_from: int = -1        # 新摸到的牌起始下标（发牌动画用）


func has_run() -> bool:
	return not R.is_empty()


# ============================== 工具 ==============================
static func nfmt(n: int) -> String:
	var s := str(n)
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "," + out
	return out


static func fmt_mult(v: float) -> String:
	var r := float(RogueDefs.js_round(v * 100.0)) / 100.0
	if absf(r - round(r)) < 1e-9:
		return str(int(round(r)))
	return str(r)


func _msg(t: String) -> void:
	last_msg = t


func available_jokers() -> Array:
	var out: Array = []
	for j in RogueDefs.JOKERS:
		if Ach.is_unlocked(str(j.get("lock", ""))):
			out.append(j)
	return out


func available_relics() -> Array:
	var out: Array = []
	for r in RogueDefs.RELICS:
		if Ach.is_unlocked(str(r.get("lock", ""))):
			out.append(r)
	return out


func _passive_sum(key: String) -> int:
	var s := 0
	for j in R["jokers"]:
		var d: Dictionary = j["def"]
		if d.has("passive") and d["passive"].has(key):
			s += int(d["passive"][key])
	return s


func _flag_of(key: String) -> int:
	var v := 0
	for j in R["jokers"]:
		var d: Dictionary = j["def"]
		if d.has("flag") and d["flag"].has(key):
			v += int(d["flag"][key])
	return v


func interest_cap() -> int:
	return int(R["interestCap"]) + _passive_sum("interestCap")


func price_up_now() -> float:
	return 1.2 if bool(R["priceUpNext"]) else 1.0


func joker_cost(def: Dictionary) -> int:
	return maxi(1, RogueDefs.js_round(float(RogueDefs.RARITY[int(def["r"])]["cost"]) * float(R["priceMul"]) * price_up_now()))


func scale_cost(base: int) -> int:
	return maxi(1, RogueDefs.js_round(float(base) * float(R["priceMul"]) * price_up_now()))


func cur_target() -> int:
	if not B.is_empty():
		return int(B["target"])
	return RogueDefs.js_round(float(RogueDefs.tier_target(int(R["tier"]), int(R["blind"]))) * float(R["targetMul"]))


func hand_time(name: String) -> int:
	return int(Data.SCORE_TABLE[name]["time"]) + RogueDefs.UP_TIME * int(R["up"].get(name, 0))


func hand_mult(name: String) -> float:
	return float(Data.SCORE_TABLE[name]["mult"]) + RogueDefs.UP_MULT * int(R["up"].get(name, 0))


func _g() -> String:
	return "第 %d 大轮 · %s" % [int(R["tier"]) + 1, RogueDefs.BLIND_NAME[int(R["blind"])]]


# ============================== 计分 ==============================
func score_of(played: Array, held: Array) -> Dictionary:
	var pool := Rules.build_pool(played, 2)
	var hands := Rules.detect_hands(pool)
	var digit_sum := 0
	for d in pool["digits"]:
		if not d["wild"]:
			digit_sum += int(d["v"])
	var neg: Dictionary = {}
	if not B.is_empty() and B.get("neg") != null:
		neg = B["neg"].get("flag", {})
	var no_pair: bool = bool(neg.get("noPairMult", false))
	var base_chips := digit_sum
	var base_mult := 1.0
	var log: Array = [{"k": "chip", "label": "数字之和", "v": digit_sum}]
	for h in hands:
		var t := hand_time(h)
		var m := hand_mult(h)
		base_chips += t
		log.append({"k": "chip", "label": h, "v": t})
		if not (no_pair and (h == "一对" or h == "两对")):
			base_mult += m
			log.append({"k": "mult", "label": h, "v": m})
	if hands.is_empty():
		log.append({"k": "note", "label": "没有成立任何牌型", "v": ""})
	var ctx := {
		"played": played, "held": held, "pool": pool, "hands": hands,
		"blind": B, "run": R, "neg": neg,
		"baseChips": base_chips, "chips": base_chips, "mult": base_mult, "xmult": 1.0,
		"log": log
	}
	for j in R["jokers"]:
		RogueDefs.joker_score(str(j["def"]["id"]), ctx)
	for rel in R["relics"]:
		RogueDefs.relic_score(str(rel["id"]), ctx)
	if bool(neg.get("halfChip", false)):
		var extra: int = int(ctx["chips"]) - int(ctx["baseChips"])
		ctx["chips"] = int(ctx["baseChips"]) + int(floor(float(extra) / 2.0))
		log.append({"k": "note", "label": "劫 · 钝锋：加法底分减半", "v": ""})
	if bool(neg.get("x07", false)):
		ctx["xmult"] = float(ctx["xmult"]) * 0.7
		log.append({"k": "x", "label": "劫 · 天倾", "v": 0.7})
	ctx["chips"] = int(ctx["chips"]) + int(B["chipBuff"])
	if int(B["chipBuff"]) != 0:
		log.append({"k": "chip", "label": "符箓", "v": int(B["chipBuff"])})
	if float(B["multBuff"]) != 1.0:
		ctx["xmult"] = float(ctx["xmult"]) * float(B["multBuff"])
		log.append({"k": "x", "label": "符箓 · 倍之", "v": float(B["multBuff"])})
	var score := int(floor(float(ctx["chips"]) * float(ctx["mult"]) * float(ctx["xmult"])))
	return {"chips": int(ctx["chips"]), "mult": float(ctx["mult"]), "xmult": float(ctx["xmult"]),
		"score": score, "hands": hands, "log": log}


func _best_pick(hand: Array, k: int, start: int, acc: Array, best: Dictionary, all_sizes: bool) -> void:
	var n := hand.size()
	if all_sizes and acc.size() > 0:
		var played: Array = []
		for i in acc:
			played.append(hand[i])
		var held: Array = []
		for i in range(n):
			if not acc.has(i):
				held.append(hand[i])
		var r := score_of(played, held)
		if best.is_empty() or int(r["score"]) > int(best["r"]["score"]):
			best["idx"] = acc.duplicate()
			best["r"] = r
	if acc.size() == k:
		if not all_sizes:
			var played2: Array = []
			for i in acc:
				played2.append(hand[i])
			var r2 := score_of(played2, [])
			if best.is_empty() or int(r2["score"]) > int(best["r"]["score"]):
				best["idx"] = acc.duplicate()
				best["r"] = r2
		return
	for i in range(start, n):
		acc.append(i)
		_best_pick(hand, k, i + 1, acc, best, all_sizes)
		acc.pop_back()


func best_combo(hand: Array) -> Dictionary:
	var n := hand.size()
	if n == 0:
		return {}
	var best := {}
	_best_pick(hand, mini(5, n), 0, [], best, false)
	return best


func best_play_of(hand: Array) -> Dictionary:
	var held_matters := false
	for j in R["jokers"]:
		if str(j["def"]["id"]) == "xiaoman":
			held_matters = true
	if not held_matters:
		return best_combo(hand)
	if hand.is_empty():
		return {}
	var best := {}
	_best_pick(hand, mini(5, hand.size()), 0, [], best, true)
	return best


# ============================== 本关 ==============================
func _build_deck() -> Array:
	var src: Array = Data.DECKS["mode2"]
	var out: Array = []
	for i in range(src.size()):
		var c: Dictionary = src[i].duplicate(true)
		c["uid"] = "r-%s-%d" % [str(c["name"]), i]
		out.append(c)
	return rng.shuffled(out)


func fill(n: int) -> void:
	var at: int = B["hand"].size()
	while n > 0 and B["hand"].size() < int(B["handMax"]):
		n -= 1
		if int(B["ptr"]) >= B["deck"].size():
			B["ptr"] = 0
			B["deck"] = _build_deck()
		var i: int = int(B["ptr"])
		B["hand"].append(B["deck"][i])
		B["ptr"] = i + 1
	if B["hand"].size() > at:
		fresh_from = at


func begin_blind() -> void:
	pending = {}
	var neg: Variant = null
	if int(R["blind"]) == 2:
		neg = RogueDefs.neg_for(int(R["tier"]))
	B = {
		"tier": int(R["tier"]), "blind": int(R["blind"]),
		"target": RogueDefs.js_round(float(RogueDefs.tier_target(int(R["tier"]), int(R["blind"]))) * float(R["targetMul"])),
		"deck": _build_deck(), "ptr": 0, "hand": [], "sel": [],
		"handMax": int(R["handMax"]), "playsLeft": int(R["playsMax"]), "discardsLeft": int(R["discardsMax"]),
		"score": 0, "playsUsed": 0, "chipBuff": 0, "multBuff": 1.0, "priceUp": false,
		"locked": false, "done": false, "neg": neg, "log": [], "last_res": null
	}
	if neg != null:
		RogueDefs.neg_apply(str(neg["n"]), B)
	B["playsLeft"] = maxi(1, int(B["playsLeft"]) - _flag_of("playsMinus"))
	if int(B["handMax"]) < 5:
		B["handMax"] = 5
	fill(int(B["handMax"]))
	_msg("目标 %s 分：在 %d 次出牌内打够就过关。" % [nfmt(int(B["target"])), int(B["playsLeft"])])
	if neg != null:
		_msg("本关是 Boss 关（劫），附加限制：%s。目标 %s 分。" % [str(neg["text"]), nfmt(int(B["target"]))])
	if Replay.active():
		Replay.step({
			"g": _g(), "k": "blind", "t": "开始这一关", "target": int(B["target"]),
			"lines": [
				{"label": "目标分", "value": nfmt(int(B["target"])), "tone": "gold"},
				{"label": "出牌", "value": str(int(B["playsLeft"])) + " 次"},
				{"label": "弃牌", "value": str(int(B["discardsLeft"])) + " 次"},
				{"label": "手牌", "value": str(int(B["handMax"])) + " 张"}
			],
			"note": ("劫 · %s：%s" % [str(neg["n"]), str(neg["text"])]) if neg != null else ""
		})
	changed.emit()


func _snap_card(c: Dictionary) -> Dictionary:
	var ds: Array = []
	for d in c["digits"]:
		ds.append(str(int(d)))
	return {"n": c["name"], "d": "·".join(ds), "s": c["season"]}


func _record_play(played: Array, best: Dictionary, best_names: Array, res: Dictionary, hands_txt: String) -> void:
	if not Replay.active():
		return
	var lines: Array = [
		{"label": "本手得分", "value": nfmt(int(res["score"])), "tone": "gold"},
		{"label": "累计 / 目标", "value": nfmt(int(B["score"])) + " / " + nfmt(int(B["target"]))},
		{"label": "剩余出牌", "value": str(int(B["playsLeft"])) + " 次"},
		{"label": "底分 × 倍率", "value": nfmt(int(res["chips"])) + " × " + fmt_mult(float(res["mult"]))}
	]
	if float(res["xmult"]) != 1.0:
		lines.append({"label": "令牌倍率", "value": "×" + fmt_mult(float(res["xmult"]))})
	var best_info: Variant = null
	if not best.is_empty() and not best.get("r", {}).is_empty():
		var diff: int = int(best["r"]["score"]) - int(res["score"])
		if diff > 0:
			best_info = {"delta": diff, "text": "若打「%s」可得 %s 分（高 %s）%s" % [
				"、".join(best_names), nfmt(int(best["r"]["score"])), nfmt(diff),
				"；这里按打满 5 张比较。" if played.size() < 5 else "。"]}
		else:
			best_info = {"delta": 0, "text": "这一手就是当前手牌里的最高分（%s 分）。" % nfmt(int(res["score"]))}
	var rows: Array = []
	for x in res["log"]:
		var k: String = str(x["k"])
		var typ := "底分" if k == "chip" else ("倍率" if k == "mult" else ("令牌倍率" if k == "x" else "说明"))
		var val := "—"
		if str(x["v"]) != "":
			val = (("×" + fmt_mult(float(x["v"]))) if k == "x" else ("+" + fmt_mult(float(x["v"]))))
		rows.append([str(x["label"]), typ, val])
	var note := ""
	if int(B["score"]) >= int(B["target"]):
		note = "这一手直接打到了目标分。"
	elif int(B["playsLeft"]) <= 0:
		note = "出牌用完了，还差 %s 分。" % nfmt(int(B["target"]) - int(B["score"]))
	else:
		note = "还差 %s 分，剩 %d 次出牌。" % [nfmt(int(B["target"]) - int(B["score"])), int(B["playsLeft"])]
	var title_hands := hands_txt
	var rh: Array = res["hands"]
	if rh.size() > 3:
		title_hands = " · ".join(rh.slice(0, 3)) + " 等 %d 种" % rh.size()
	var cards_snap: Array = []
	for c in played:
		cards_snap.append(_snap_card(c))
	Replay.step({
		"g": _g(), "k": "play",
		"t": "第 %d 次出牌 · %s" % [int(B["playsUsed"]), title_hands],
		"tag": "+" + nfmt(int(res["score"])), "score": int(res["score"]),
		"cards": cards_snap, "hands": rh.duplicate(),
		"formula": "底分 %s × 倍率 %s%s = %s" % [nfmt(int(res["chips"])), fmt_mult(float(res["mult"])),
			(" × 令牌倍率 " + fmt_mult(float(res["xmult"]))) if float(res["xmult"]) != 1.0 else "", nfmt(int(res["score"]))],
		"lines": lines,
		"table": {"head": ["来源", "类型", "数值"], "rows": rows} if rows.size() > 0 else null,
		"best": best_info,
		"note": note
	})


func toggle_sel(i: int) -> void:
	if B.is_empty() or bool(B["done"]) or bool(B["locked"]):
		return
	var sel: Array = B["sel"]
	var at := sel.find(i)
	if at >= 0:
		sel.remove_at(at)
	elif sel.size() < 5:
		sel.append(i)
	else:
		_msg("一次最多打 5 张。")
		return
	changed.emit()


func play_cards() -> bool:
	if B.is_empty() or bool(B["done"]) or bool(B["locked"]):
		return false
	var sel: Array = B["sel"].duplicate()
	sel.sort()
	if sel.is_empty() or sel.size() > 5:
		_msg("请选 1–5 张牌再打出。")
		return false
	var played: Array = []
	for i in sel:
		played.append(B["hand"][i])
	var held: Array = []
	for i in range(B["hand"].size()):
		if not sel.has(i):
			held.append(B["hand"][i])
	B["playsUsed"] = int(B["playsUsed"]) + 1
	R["playsTotal"] = int(R["playsTotal"]) + 1
	var res := score_of(played, held)
	var best: Dictionary = {}
	if Replay.active():
		best = best_play_of(B["hand"])
	var best_names: Array = []
	if not best.is_empty():
		for i in best["idx"]:
			best_names.append(B["hand"][int(i)]["name"])
	B["score"] = int(B["score"]) + int(res["score"])
	if int(res["score"]) > int(R["bestPlay"]):
		R["bestPlay"] = int(res["score"])
		R["bestHand"] = {"cards": played.duplicate(), "hands": res["hands"].duplicate()}
	R["totalScore"] = int(R["totalScore"]) + int(res["score"])
	B["hand"] = held
	B["sel"] = []
	B["playsLeft"] = int(B["playsLeft"]) - 1
	B["last_res"] = res
	var hands_txt: String = " · ".join(res["hands"]) if res["hands"].size() > 0 else "散牌"
	_record_play(played, best, best_names, res, hands_txt)
	Ach.fire({"type": "roguePlay", "score": int(res["score"]), "hands": res["hands"]})
	if int(B["score"]) >= int(B["target"]):
		clear_blind()
	elif int(B["playsLeft"]) <= 0:
		fail()
	else:
		fill(int(B["handMax"]) - B["hand"].size())
	changed.emit()
	return true


func discard_cards() -> bool:
	if B.is_empty() or bool(B["done"]) or bool(B["locked"]):
		return false
	var sel: Array = B["sel"].duplicate()
	sel.sort()
	if sel.is_empty() or sel.size() > 5:
		_msg("请选 1–5 张牌再弃掉。")
		return false
	if int(B["discardsLeft"]) <= 0:
		return false
	B["discardsLeft"] = int(B["discardsLeft"]) - 1
	var gone: Array = []
	for i in sel:
		gone.append(B["hand"][i])
	var kept: Array = []
	for i in range(B["hand"].size()):
		if not sel.has(i):
			kept.append(B["hand"][i])
	B["hand"] = kept
	B["sel"] = []
	var no_redraw: bool = B.get("neg") != null and bool(B["neg"].get("flag", {}).get("noRedraw", false))
	if Replay.active():
		var cards_snap: Array = []
		for c in gone:
			cards_snap.append(_snap_card(c))
		Replay.step({
			"g": _g(), "k": "discard",
			"t": "第 %d 次弃牌 · 弃掉 %d 张" % [int(R["discardsMax"]) - int(B["discardsLeft"]), gone.size()],
			"cards": cards_snap,
			"lines": [{"label": "剩余弃牌", "value": str(int(B["discardsLeft"])) + " 次"}],
			"note": "劫 · 枯竭：这一关弃牌后不再补牌。" if no_redraw else ""
		})
	_msg("弃掉 %d 张牌%s" % [sel.size(), "（劫 · 枯竭：不再补牌）" if no_redraw else "，重新摸牌。"])
	if not no_redraw:
		fill(int(B["handMax"]) - B["hand"].size())
	changed.emit()
	return true


func clear_blind() -> void:
	if B.is_empty() or bool(B["done"]):
		return
	B["done"] = true
	var overflow: int = maxi(0, int(B["score"]) - int(B["target"]))
	var base: int = RogueDefs.js_round(float(RogueDefs.tier_coin(int(R["tier"]))) * float(R["coinMul"]))
	var bonus: int = int(R["_bonus"])
	var interest: int = mini(interest_cap(), int(floor(float(int(R["coins"])) / 5.0)))
	var over: int = mini(8, int(floor(float(overflow) / float(maxi(1, int(B["target"]))) * 2.5)))
	var total: int = base + bonus + interest + over
	R["coins"] = int(R["coins"]) + total
	R["blindsCleared"] = int(R["blindsCleared"]) + 1
	R["priceUpNext"] = bool(B["priceUp"])
	for j in R["jokers"]:
		var jid: String = str(j["def"]["id"])
		if jid == "dengshi":
			R["_bonus"] = int(R["_bonus"]) + 12
		elif jid == "shiji":
			R["_bonus"] = int(R["_bonus"]) + 20
	for rel in R["relics"]:
		if str(rel["id"]) == "tonghu":
			R["_bonus"] = int(R["_bonus"]) + 8
	R["_bonus"] = 0
	Ach.fire({"type": "rogueBlind", "tier": int(R["tier"]), "blind": int(R["blind"]), "score": int(B["score"]), "coins": int(R["coins"])})
	var base_cleared: bool = int(R["tier"]) == RogueDefs.BASE_TIERS - 1 and int(R["blind"]) == 2
	if Replay.active():
		Replay.step({
			"g": _g(), "k": "clear",
			"t": "过关 · 得分 %s / 目标 %s" % [nfmt(int(B["score"])), nfmt(int(B["target"]))],
			"tag": "过关", "score": int(B["score"]), "target": int(B["target"]),
			"lines": [
				{"label": "通关金币", "value": "+" + str(base)},
				{"label": "节令牌 / 遗物", "value": ("+" + str(bonus)) if bonus > 0 else "—"},
				{"label": "利息", "value": "+" + str(interest)},
				{"label": "超额奖励", "value": "+" + str(over)},
				{"label": "合计", "value": "+" + str(total), "tone": "gold"},
				{"label": "现有金币", "value": nfmt(int(R["coins"]))}
			],
			"note": "基础 24 关全通，可踏入无尽。" if base_cleared else ""
		})
	var payload := {"base": base, "bonus": bonus, "interest": interest, "over": over, "total": total}
	if int(R["blind"]) == 2:
		if base_cleared or bool(R["endless"]):
			pending = {"kind": "cashout", "base_cleared": base_cleared}
			payload["kind"] = "cashout"
			pending.merge(payload)
			changed.emit()
			return
		relic_choice()
		if str(pending.get("kind", "")) == "relic":
			pending.merge(payload)
		return
	R["blind"] = int(R["blind"]) + 1
	pending = {"kind": "clear_result"}
	pending.merge(payload)
	changed.emit()


func fail() -> void:
	B["done"] = true
	end_run(false, "fail")


func cashout_choice(base_cleared: bool) -> void:
	pending = {"kind": "cashout", "base_cleared": base_cleared}


func cashout_end() -> void:
	end_run(true, "cashout")


func cashout_continue() -> void:
	R["endless"] = true
	relic_choice()


func end_run(win: bool, kind: String) -> void:
	if R.is_empty() or bool(R.get("over", false)):
		return
	R["over"] = true
	R["win"] = win
	R["endType"] = kind
	Ach.fire({"type": "rogueEnd", "tier": int(R["tier"]), "blind": int(R["blind"]), "coins": int(R["coins"]), "win": win,
		"score": int(R["totalScore"]), "blindsCleared": int(R["blindsCleared"]), "endless": bool(R["endless"]),
		"daily": bool(R["daily"]), "mode": 4 if bool(R["daily"]) else 3})
	if bool(R["daily"]):
		Daily.record({"date": str(R.get("dailyDate", "")), "tier": int(R["tier"]), "blind": int(R["blind"]), "win": win,
			"blindsCleared": int(R["blindsCleared"]), "totalScore": int(R["totalScore"]), "coins": int(R["coins"])})
	var tier: int = int(R["tier"]) + 1
	var head := ""
	if win:
		head = ("收手 · 结算于第 %d 大轮" % tier) if kind == "cashout" else "破局 · 走完了基础 24 关"
	else:
		head = "止步 · 第 %d 大轮" % tier
	var body1 := ""
	if win:
		body1 = "见好就收，这一局漂亮收场。" if kind == "cashout" else "基础八轮二十四关全部通关。"
	else:
		body1 = "没打到目标分，这一局到此为止。"
	if Replay.active():
		var jn: Array = []
		for j in R["jokers"]:
			jn.append(str(j["def"]["n"]))
		Replay.finish({
			"outcome": "win" if win else "fail",
			"headline": head,
			"score": int(R["totalScore"]), "scoreLabel": "累计得分",
			"lines": [
				"抵达：第 %d 大轮 · %s" % [tier, RogueDefs.BLIND_NAME[int(R["blind"])]],
				"通过关卡：%d" % int(R["blindsCleared"]),
				"单次最高：%s 分" % nfmt(int(R["bestPlay"])),
				"剩余金币：%d" % int(R["coins"]),
				"节令牌：%d 张%s" % [R["jokers"].size(), ("（" + "、".join(jn) + "）") if jn.size() > 0 else ""]
			],
			"note": "每日挑战：成绩按「抵达大轮 × 1000 + 剩余金币」计入每日榜。" if bool(R["daily"]) else "无尽 · 衍时纪：成绩按「抵达大轮 × 1000 + 剩余金币」计入无尽榜。"
		})
	pending = {"kind": "end", "win": win, "win_kind": kind, "head": head, "body1": body1, "tier": tier}
	changed.emit()


# ============================== 商店 ==============================
func _roll_rarity() -> int:
	var t: int = int(R["tier"])
	var w := [float(maxi(12, 52 - t * 5)), 28.0 + float(t) * 1.5, 15.0 + float(t) * 2.5, 5.0 + float(t) * 1.0]
	var sum: float = w[0] + w[1] + w[2] + w[3]
	var x: float = rng.next_float() * sum
	for i in range(4):
		x -= w[i]
		if x <= 0.0:
			return i
	return 0


func _roll_joker(min_r: int) -> Variant:
	var av: Array = available_jokers()
	for g in range(60):
		var r: int = maxi(min_r, _roll_rarity())
		var pool: Array = []
		for j in av:
			if int(j["r"]) == r and not _has_joker(j["id"]):
				pool.append(j)
		if pool.size() > 0:
			return pool[rng.rand_int(pool.size())]
	var any: Array = []
	for j in av:
		if not _has_joker(j["id"]):
			any.append(j)
	if any.size() > 0:
		return any[rng.rand_int(any.size())]
	return null


func _has_joker(id: String) -> bool:
	for j in R["jokers"]:
		if str(j["def"]["id"]) == id:
			return true
	return false


func _has_relic(id: String) -> bool:
	for r in R["relics"]:
		if str(r["id"]) == id:
			return true
	return false


func roll_shop() -> void:
	var stock := {"jokers": [], "talismans": [], "voucher": null, "upgrades": []}
	var minr := [0, 1, 2]
	for i in range(3):
		var j: Variant = _roll_joker(int(minr[i]))
		if j != null:
			stock["jokers"].append(j)
	var ts: Array = RogueDefs.TALISMANS.duplicate()
	for i in range(2):
		if ts.is_empty():
			break
		var idx: int = rng.rand_int(ts.size())
		stock["talismans"].append(ts[idx])
		ts.remove_at(idx)
	var vs: Array = []
	for v in RogueDefs.VOUCHERS:
		if not R["vouchers"].has(v["id"]):
			vs.append(v)
	if vs.size() > 0:
		stock["voucher"] = vs[rng.rand_int(vs.size())]
	var types: Array = upgradable_types()
	for i in range(2):
		if types.is_empty():
			break
		var idx2: int = rng.rand_int(types.size())
		stock["upgrades"].append(types[idx2])
		types.remove_at(idx2)
	SHOP = stock


func upgradable_types(also_exclude: Array = []) -> Array:
	var out: Array = []
	for h in Data.POKER_ORDER:
		if Data.RARE_HANDS.has(h):
			continue
		if int(R["up"].get(h, 0)) >= RogueDefs.UP_MAX:
			continue
		if also_exclude.has(h):
			continue
		out.append(h)
	return out


func up_cost(name: String) -> int:
	return scale_cost(40 + 25 * int(R["up"].get(name, 0)))


func open_shop() -> void:
	if SHOP.is_empty():
		roll_shop()
	pending = {"kind": "shop"}
	if Replay.active():
		Replay.step({
			"g": "商店 · 第 %d 大轮" % (int(R["tier"]) + 1), "k": "shop", "t": "进入商店",
			"lines": [
				{"label": "金币", "value": nfmt(int(R["coins"])), "tone": "gold"},
				{"label": "节令牌", "value": "%d / %d" % [R["jokers"].size(), int(R["jokerMax"])]}
			],
			"note": "这一轮的货已经摆好；买完点「下一关」继续。"
		})
	changed.emit()


func buy_joker(i: int) -> bool:
	var arr: Array = SHOP["jokers"]
	if i < 0 or i >= arr.size() or arr[i] == null:
		return false
	var def: Dictionary = arr[i]
	if R["jokers"].size() >= int(R["jokerMax"]):
		_msg("节令牌已经带满（上限 %d 张），先卖掉一张。" % int(R["jokerMax"]))
		return false
	var cost: int = joker_cost(def)
	if int(R["coins"]) < cost:
		_msg("金币不够（需要 %d）。" % cost)
		return false
	R["coins"] = int(R["coins"]) - cost
	R["jokers"].append({"def": def, "cost": cost})
	arr[i] = null
	Ach.fire({"type": "rogueShop", "jokers": R["jokers"].size(), "coins": int(R["coins"])})
	if Replay.active():
		Replay.step({
			"g": "商店 · 第 %d 大轮" % (int(R["tier"]) + 1), "k": "shop",
			"t": "买入 %s · %s" % [str(def["n"]), str(def["s"])], "tag": "-" + str(cost),
			"lines": [
				{"label": "价格", "value": "-" + str(cost)},
				{"label": "余额", "value": nfmt(int(R["coins"]))},
				{"label": "节令牌", "value": "%d / %d" % [R["jokers"].size(), int(R["jokerMax"])]}
			],
			"body": def["text"]
		})
	changed.emit()
	return true


func sell_joker(i: int) -> bool:
	if i < 0 or i >= R["jokers"].size():
		return false
	var j: Dictionary = R["jokers"][i]
	var price: int = int(RogueDefs.RARITY[int(j["def"]["r"])]["sell"])
	R["coins"] = int(R["coins"]) + price
	R["jokers"].remove_at(i)
	if Replay.active():
		Replay.step({
			"g": "商店 · 第 %d 大轮" % (int(R["tier"]) + 1), "k": "shop",
			"t": "卖出 %s · %s" % [str(j["def"]["n"]), str(j["def"]["s"])], "tag": "+" + str(price),
			"lines": [
				{"label": "卖出价", "value": "+" + str(price)},
				{"label": "余额", "value": nfmt(int(R["coins"]))},
				{"label": "节令牌", "value": "%d / %d" % [R["jokers"].size(), int(R["jokerMax"])]}
			]
		})
	changed.emit()
	return true


func buy_talisman(i: int) -> bool:
	var arr: Array = SHOP["talismans"]
	if i < 0 or i >= arr.size() or arr[i] == null:
		return false
	var t: Dictionary = arr[i]
	var cost: int = scale_cost(int(t["cost"]))
	if int(R["coins"]) < cost:
		_msg("金币不够（需要 %d）。" % cost)
		return false
	if B.is_empty():
		return false
	R["coins"] = int(R["coins"]) - cost
	arr[i] = null
	RogueDefs.apply_talisman_effect(str(t["id"]), R, B, Callable(self, "fill"))
	_msg("用掉符箓「%s · %s」。" % [str(t["n"]), str(t["s"])])
	if Replay.active():
		Replay.step({
			"g": "商店 · 第 %d 大轮" % (int(R["tier"]) + 1), "k": "shop",
			"t": "用掉符箓 %s · %s" % [str(t["n"]), str(t["s"])], "tag": "-" + str(cost),
			"lines": [{"label": "价格", "value": "-" + str(cost)}, {"label": "余额", "value": nfmt(int(R["coins"]))}],
			"body": t["text"]
		})
	changed.emit()
	return true


func buy_voucher() -> bool:
	if SHOP.get("voucher") == null:
		return false
	var v: Dictionary = SHOP["voucher"]
	var cost: int = scale_cost(int(v["cost"]))
	if int(R["coins"]) < cost:
		_msg("金币不够（需要 %d）。" % cost)
		return false
	R["coins"] = int(R["coins"]) - cost
	R["vouchers"].append(v["id"])
	RogueDefs.apply_voucher_effect(str(v["id"]), R)
	SHOP["voucher"] = null
	_msg("买下优惠券「%s」：%s" % [str(v["n"]), str(v["text"])])
	if Replay.active():
		Replay.step({
			"g": "商店 · 第 %d 大轮" % (int(R["tier"]) + 1), "k": "shop",
			"t": "买下优惠券 " + str(v["n"]), "tag": "-" + str(cost),
			"lines": [{"label": "价格", "value": "-" + str(cost)}, {"label": "余额", "value": nfmt(int(R["coins"]))}],
			"body": v["text"]
		})
	changed.emit()
	return true


func buy_upgrade(name: String) -> bool:
	var lv: int = int(R["up"].get(name, 0))
	if lv >= RogueDefs.UP_MAX:
		return false
	var cost: int = up_cost(name)
	if int(R["coins"]) < cost:
		_msg("金币不够（需要 %d）。" % cost)
		return false
	R["coins"] = int(R["coins"]) - cost
	R["up"][name] = lv + 1
	var ups: Array = SHOP["upgrades"]
	ups.erase(name)
	var types: Array = upgradable_types(ups)
	if types.size() > 0:
		ups.append(types[rng.rand_int(types.size())])
	if Replay.active():
		Replay.step({
			"g": "商店 · 第 %d 大轮" % (int(R["tier"]) + 1), "k": "shop",
			"t": "强化 %s 谱 Lv.%d → Lv.%d" % [name, lv, lv + 1], "tag": "-" + str(cost),
			"lines": [
				{"label": "价格", "value": "-" + str(cost)},
				{"label": "余额", "value": nfmt(int(R["coins"]))},
				{"label": "效果", "value": "底分 +%d，倍率 +%s" % [RogueDefs.UP_TIME, fmt_mult(RogueDefs.UP_MULT)]}
			]
		})
	changed.emit()
	return true


func reroll_shop() -> bool:
	var cost: int = int(R["rerollCost"])
	if int(R["coins"]) < cost:
		_msg("刷新需要 %d 金币。" % cost)
		return false
	R["coins"] = int(R["coins"]) - cost
	roll_shop()
	if Replay.active():
		Replay.step({
			"g": "商店 · 第 %d 大轮" % (int(R["tier"]) + 1), "k": "shop", "t": "刷新商店", "tag": "-" + str(cost),
			"lines": [{"label": "价格", "value": "-" + str(cost)}, {"label": "余额", "value": nfmt(int(R["coins"]))}]
		})
	changed.emit()
	return true


func leave_shop() -> void:
	SHOP = {}
	R["priceUpNext"] = false
	pending = {"kind": "blind_select"}
	changed.emit()


# ============================== 关卡推进 ==============================
func next_blind_info() -> Dictionary:
	var t: int = int(R["tier"])
	var b: int = int(R["blind"])
	var d := {"t": t, "b": b, "target": RogueDefs.js_round(float(RogueDefs.tier_target(t, b)) * float(R["targetMul"])),
		"coin": RogueDefs.tier_coin(t), "neg": null}
	if b == 2:
		d["neg"] = RogueDefs.neg_for(t)
	return d


func skip_blind() -> bool:
	if R["blind"] == 2:
		return false
	var t: Dictionary = RogueDefs.TALISMANS[rng.rand_int(RogueDefs.TALISMANS.size())]
	if Replay.active():
		Replay.step({"g": _g(), "k": "skip", "t": "跳过这一关", "note": "没有通关金币，换到一张符箓。"})
	R["blind"] = int(R["blind"]) + 1
	begin_blind()
	pending = {"kind": "skip_reward", "t": t, "skipped_name": RogueDefs.BLIND_NAME[int(R["blind"]) - 1]}
	changed.emit()
	return true


func skip_reward_use() -> void:
	if pending.get("kind") != "skip_reward":
		return
	var t: Dictionary = pending["t"]
	RogueDefs.apply_talisman_effect(str(t["id"]), R, B, Callable(self, "fill"))
	pending = {}
	_msg("用掉符箓「%s · %s」：%s" % [str(t["n"]), str(t["s"]), str(t["text"])])
	changed.emit()


func skip_reward_coins() -> void:
	if pending.get("kind") != "skip_reward":
		return
	R["coins"] = int(R["coins"]) + 8
	pending = {}
	_msg("收起符箓换了 8 金币。")
	changed.emit()


func relic_choice() -> void:
	var pool: Array = []
	for r in available_relics():
		if not _has_relic(str(r["id"])):
			pool.append(r)
	if pool.is_empty() or R["relics"].size() >= 4:
		after_relic()
		return
	var three: Array = []
	for i in range(3):
		if pool.is_empty():
			break
		var idx: int = rng.rand_int(pool.size())
		three.append(pool[idx])
		pool.remove_at(idx)
	pending = {"kind": "relic", "options": three}
	changed.emit()


func pick_relic(idx: int) -> void:
	if pending.get("kind") != "relic":
		return
	var opts: Array = pending["options"]
	if idx >= 0 and idx < opts.size():
		var r: Dictionary = opts[idx]
		R["relics"].append(r)
		RogueDefs.apply_relic_effect(str(r["id"]), R)
		if Replay.active():
			Replay.step({"g": "第 %d 大轮 · 劫" % (int(R["tier"]) + 1), "k": "relic", "t": "收下遗物 " + str(r["n"]),
				"body": r["text"], "note": "遗物最多带 4 件，本局永久生效。"})
	else:
		if Replay.active():
			Replay.step({"g": "第 %d 大轮 · 劫" % (int(R["tier"]) + 1), "k": "relic", "t": "没有收遗物"})
	after_relic()


func after_relic() -> void:
	pending = {"kind": "tier_done"}
	changed.emit()


func enter_shop_after_tier() -> void:
	R["tier"] = int(R["tier"]) + 1
	R["blind"] = 0
	open_shop()


# ============================== 每日 ==============================
func apply_daily(d: Variant) -> void:
	if d == null or not (d is Dictionary) or (d as Dictionary).is_empty():
		return
	var dd: Dictionary = d
	R["daily"] = true
	R["dailyDate"] = str(dd.get("date", ""))
	for x in RogueDefs.DAILY_POS:
		if x["id"] == dd.get("pos", ""):
			RogueDefs.apply_daily_effect(str(x["id"]), R)
			R["dailyPos"] = x
	for x in RogueDefs.DAILY_NEG:
		if x["id"] == dd.get("neg", ""):
			RogueDefs.apply_daily_effect(str(x["id"]), R)
			R["dailyNeg"] = x
	if dd.has("startCoins") and dd["startCoins"] != null:
		R["coins"] = int(dd["startCoins"])
	if dd.has("freeJoker") and dd["freeJoker"] != null:
		var j: Variant = RogueDefs.joker_by_id(str(dd["freeJoker"]))
		if j != null:
			R["jokers"].append({"def": j, "cost": 0, "free": true})


# ============================== 入口 ==============================
func resolve_seed(is_daily: bool) -> int:
	var env := OS.get_environment("EVOLSOLA_SEED")
	if env != "":
		return int(env) & 0xFFFFFFFF
	if OS.has_feature("web"):
		var js: Variant = Engine.get_singleton("JavaScriptBridge")
		if js != null:
			var v: Variant = js.eval("(function(){try{var q=new URLSearchParams(location.search).get('seed');return q===null?-1:parseInt(q,10);}catch(e){return -1;}})()", true)
			if v != null and int(float(v)) >= 0:
				return int(float(v)) & 0xFFFFFFFF
	if is_daily:
		return Daily.hash(str(Daily.today()["date"]) + ":deck") & 0xFFFFFFFF
	return (Time.get_ticks_usec() ^ randi()) & 0xFFFFFFFF


func start(opts: Dictionary = {}) -> void:
	last_msg = ""
	fresh_from = -1
	R = {
		"coins": 4, "tier": 0, "blind": 0,
		"jokers": [], "relics": [], "vouchers": [], "up": {},
		"jokerMax": 5, "playsMax": 4, "discardsMax": 3, "handMax": 8,
		"interestCap": 5, "rerollCost": 5, "priceMul": 1.0, "priceUpNext": false,
		"targetMul": 1.0, "coinMul": 1.0,
		"blindsCleared": 0, "playsTotal": 0, "totalScore": 0, "bestPlay": 0, "bestHand": null,
		"_bonus": 0, "over": false, "win": false, "endless": false, "daily": false, "seed": 0
	}
	for k in Data.SCORE_TABLE.keys():
		R["up"][k] = 0
	B = {}
	SHOP = {}
	apply_daily(opts.get("daily", null))
	var seed_val: int = int(opts.get("seed", -1))
	if seed_val < 0:
		seed_val = resolve_seed(bool(R["daily"]))
	rng.seed_value(seed_val)
	R["seed"] = seed_val
	Ach.fire({"type": "rogueStart", "daily": bool(R["daily"])})
	if Replay.active() or true:
		var dn: String = "每日挑战 · 衍时纪" if bool(R["daily"]) else "无尽 · 衍时纪"
		Replay.begin({
			"kind": "rogue", "modeId": 4 if bool(R["daily"]) else 3, "modeName": dn, "seed": seed_val,
			"rule": "每日挑战 · 固定条件 · 单人构筑" if bool(R["daily"]) else "基础 8 大轮 × 3 关 + 无尽加码 · 4 次出牌 · 商店构筑",
			"desc": "单人闯关：底分 × 倍率 × 令牌倍率，基础 24 关，之后目标分按指数继续加码。战报会记下每一次出牌、弃牌与商店决策。"
		})
	pending = {"kind": "blind_select"}
	changed.emit()
