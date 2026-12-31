extends Node
## Selftest — 数据 / 随机源 / 规则引擎 / 整局模拟回归（headless）。

var _errors := 0
var _checks := 0


func _ok(cond: bool, msg: String) -> void:
	_checks += 1
	if not cond:
		_errors += 1
		print("FAIL: ", msg)


func _ready() -> void:
	Data.load_all()
	_test_data()
	_test_rng()
	_test_pool_and_hands()
	_test_rare()
	_test_sixteen()
	_test_poker_vectors()
	_test_combos()
	_test_score_shape()
	_test_games()
	if _errors > 0:
		print("SELFTEST FAILED: errors=", _errors, " checks=", _checks)
	else:
		print("SELFTEST OK: checks=", _checks)
	await get_tree().create_timer(0.25).timeout
	get_tree().quit(0 if _errors == 0 else 1)


func _by_name(mode: String) -> Dictionary:
	var out: Dictionary = {}
	for c in Data.DECKS[mode]:
		out[c["name"]] = c
	return out


func _mk(by: Dictionary, names: Array) -> Array:
	var out: Array = []
	var i := 0
	for n in names:
		var c: Dictionary = by[n].duplicate(true)
		c["uid"] = "t" + str(i)
		out.append(c)
		i += 1
	return out


func _test_data() -> void:
	_ok(Data.DECKS["mode1"].size() == 36, "mode1 牌库 36 张")
	_ok(Data.DECKS["mode2"].size() == 36, "mode2 牌库 36 张")
	var by1 := _by_name("mode1")
	_ok(int(by1["清明"]["sum"]) == 9 and int(by1["春分"]["sum"]) == 5, "模式一 sum 字段")
	_ok(by1["霜降"]["sub"] == "九月廿三", "霜降 = 九月廿三")
	_ok(str(by1["端午"]["digits"]) == str([5, 5]), "端午 = 两个 5")
	var by2 := _by_name("mode2")
	_ok(int(by2["除夕"]["dayPoint"]) == 11, "模式二 除夕 日点 11")
	_ok(typeof(by2["立春"]["m"]) == TYPE_INT, "JSON 整数收敛为 int")
	_ok(Data.SCORE_TABLE.has("同花顺") and int(Data.SCORE_TABLE["同花顺"]["time"]) == 60, "SCORE_TABLE 同花顺")
	_ok(Data.POKER_ORDER.size() == 19, "POKER_ORDER 19 项")
	_ok(Data.COMBO_LIST.size() == 16, "COMBO_LIST 16 项")


func _test_rng() -> void:
	var r := Rng.new()
	r.seed_value(1)
	var expect := [0.6270739405881613, 0.002735721180215478, 0.5274470399599522, 0.9810509674716741, 0.9683778982143849]
	for i in range(5):
		var v := r.next_float()
		_ok(absf(v - expect[i]) < 1e-12, "rng seed=1 float[%d] = %.16f (got %.16f)" % [i, expect[i], v])
	r.seed_value(42)
	var ints := [r.rand_int(100), r.rand_int(100), r.rand_int(100), r.rand_int(100), r.rand_int(100)]
	_ok(str(ints) == str([60, 44, 85, 66, 17]), "rng seed=42 ints %s" % str(ints))
	# 同种子洗牌一致
	var deck: Array = Data.DECKS["mode2"].duplicate(true)
	r.seed_value(123456789)
	var a := r.shuffled(deck)
	r.seed_value(123456789)
	var b := r.shuffled(deck)
	var ua: Array = []
	var ub: Array = []
	for i in range(10):
		ua.append(a[i]["name"])
		ub.append(b[i]["name"])
	_ok(str(ua) == str(ub), "同 seed 两次洗牌前 10 张一致")


func _test_pool_and_hands() -> void:
	var by2 := _by_name("mode2")
	var cards := _mk(by2, ["立春", "端午", "秋分"])
	var pool := Rules.build_pool(cards, 2)
	var hands := Rules.detect_hands(pool)
	_ok(hands.has("一对"), "成立 一对")
	_ok(hands.has("两对"), "成立 两对")
	var combos := Rules.combo_check(cards, pool, hands, {"today": ""})
	var names: Array = []
	for c in combos:
		names.append(c["name"])
	_ok(names.has("节庆盈门"), "combo 节庆盈门")
	_ok(names.has("重日"), "combo 重日")
	_ok(names.has("四时流转"), "combo 四时流转")
	var r := Rules.score_shape(cards, pool, hands, combos, 2)
	_ok("、".join(hands) == "葫芦、顺子、三条、两对、一对", "多牌型同时成立：" + "、".join(hands))
	_ok(int(r["chips"]) == 158, "气 = 158 (got %d)" % int(r["chips"]))
	_ok(absf(float(r["mult"]) - 11.5) < 1e-6, "运 = 11.5 (got %s)" % str(r["mult"]))
	_ok(int(r["score"]) == 1817, "得分 = 1817 (got %d)" % int(r["score"]))
	# 模式一无万能牌
	var by1 := _by_name("mode1")
	var p1 := Rules.build_pool(_mk(by1, ["立春", "端午", "秋分"]), 1)
	_ok(int(p1["wilds"]) == 0, "模式一无万能数字")
	# 模式二节日牌加万能位，最多 2 个
	var p3 := Rules.build_pool(_mk(by2, ["春节", "元宵", "社日"]), 2)
	_ok(int(p3["wilds"]) == 2, "节日牌万能位上限 2")


func _hands_of(by: Dictionary, names: Array) -> Array:
	return Rules.detect_hands(Rules.build_pool(_mk(by, names), 2))


func _test_rare() -> void:
	var by2 := _by_name("mode2")
	var h9 := _hands_of(by2, ["立春", "雨水", "小雪", "冬至", "社日"])
	_ok(h9.has("九同") and h9.has("八同") and h9.has("七同"), "九同成立时八同七同同时成立")
	var h13 := _hands_of(by2, ["立春", "春分", "立秋", "下元", "除夕"])
	_ok(h13.has("十三连顺") and h13.has("十二连顺") and h13.has("十一连顺"), "十三连顺连档")
	var hsf := _hands_of(by2, ["立春", "立秋", "霜降", "中元", "重阳"])
	_ok(hsf.has("十连同花顺") and hsf.has("九连同花顺") and hsf.has("八连同花顺"), "十连同花顺连档")
	_ok(Rules.rare_of(h9).size() >= 3, "一手可同时爆多种稀有牌型")
	# 稀有档只在满 5 张时判定
	var bad3 := Rules.detect_hands(Rules.build_pool(_mk(by2, ["谷雨", "元宵", "上巳"]), 2))
	_ok(Rules.rare_of(bad3).is_empty(), "三张牌不判稀有档")
	_ok(not bad3.is_empty(), "三张牌仍有古典牌型")
	# 所有稀有牌型都在 POKER_ORDER 且标了 rare
	for h in Data.RARE_HANDS:
		_ok(Data.POKER_ORDER.has(h), "稀有牌型在 POKER_ORDER：" + str(h))
		_ok(Data.SCORE_TABLE.has(h) and bool(Data.SCORE_TABLE[h].get("rare", false)), "稀有牌型标 rare：" + str(h))


func _test_sixteen() -> void:
	var by1 := _by_name("mode1")
	var r := Rules.best_sixteen(_mk(by1, ["除夕", "大雪"]), by1["清明"], 1, 16)
	_ok(int(r["total"]) == 16 and not r["bust"], "除夕+大雪=16 未爆")
	var r2 := Rules.best_sixteen(_mk(by1, ["重阳"]), by1["春节"], 1, 16)
	_ok(r2["bust"], "重阳必爆")
	var by2 := _by_name("mode2")
	var hand := _mk(by2, ["除夕", "重阳"])
	_ok(int(by2["除夕"]["dayPoint"]) + int(by2["重阳"]["dayPoint"]) == 20, "除夕11+重阳9=20")
	var pub: Dictionary = by2["中秋"]
	var old16 := Rules.best_sixteen(hand, pub, 2, 16)
	var new20 := Rules.best_sixteen(hand, pub, 2, 20)
	_ok(old16["bust"], "爆线 16 下会爆")
	_ok(not new20["bust"] and int(new20["total"]) == 20, "爆线 20 正好压线")
	_ok(Rules.sixteen_mult(20, false, 20) == 2.0 and Rules.sixteen_mult(19, false, 20) == 1.5, "倍率随爆线缩放")


func _test_poker_vectors() -> void:
	var by1 := _by_name("mode1")
	var bA := Rules.best_poker(Rules.build_pool(_mk(by1, ["清明", "春分", "春节"]), 1))
	_ok(bA["name"] == "葫芦" and bA["vec"][0] == 1 and bA["vec"][1] == 2, "葫芦A [1,2] got %s" % str(bA["vec"]))
	var bB := Rules.best_poker(Rules.build_pool(_mk(by1, ["上巳", "社日", "清明"]), 1))
	_ok(bB["name"] == "葫芦" and bB["vec"][0] == 3 and bB["vec"][1] == 2, "葫芦B [3,2]")
	var bC := Rules.best_poker(Rules.build_pool(_mk(by1, ["立春", "雨水", "惊蛰"]), 1))
	_ok(bC["name"] == "葫芦" and bC["vec"][0] == 1 and bC["vec"][1] == 6, "葫芦C [1,6] got %s" % str(bC["vec"]))
	var bD := Rules.best_poker(Rules.build_pool(_mk(by1, ["小雪", "立夏", "立春"]), 1))
	_ok(bD["name"] == "顺子" and bD["vec"][0] == 4, "顺子D 高点4")
	var bE := Rules.best_poker(Rules.build_pool(_mk(by1, ["除夕", "立夏", "端午"]), 1))
	_ok(bE["name"] == "顺子" and bE["vec"][0] == 6, "顺子E 高点6")
	var bF := Rules.best_poker(Rules.build_pool(_mk(by1, ["端午", "重阳", "清明"]), 1))
	_ok(bF["name"] == "两对" and str(bF["vec"]) == str([9, 5, 6]), "两对 [9,5,6] got %s" % str(bF["vec"]))


func _test_combos() -> void:
	var by2 := _by_name("mode2")
	# 月令成章：连续三个月
	var cards := _mk(by2, ["立春", "惊蛰", "清明"])
	var pool := Rules.build_pool(cards, 2)
	var hands := Rules.detect_hands(pool)
	var cs := Rules.combo_check(cards, pool, hands, {})
	var names: Array = []
	for c in cs:
		names.append(c["name"])
	_ok(names.has("月令成章"), "月令成章")
	_ok(names.has("四立同辉") == false, "立春+惊蛰+清明 不含四立")
	# 朔望相对：初一 + 十五
	var by2b := _by_name("mode2")
	var d1 := ""
	var d15 := ""
	for n in by2b.keys():
		if int(by2b[n].get("d", 0)) == 1 and d1 == "":
			d1 = n
		if int(by2b[n].get("d", 0)) == 15 and d15 == "":
			d15 = n
	var c2 := _mk(by2b, [d1, d15])
	var cs2 := Rules.combo_check(c2, Rules.build_pool(c2, 2), [], {})
	var n2: Array = []
	for c in cs2:
		n2.append(c["name"])
	_ok(n2.has("朔望相对"), "朔望相对（%s + %s）" % [d1, d15])
	# 今日之节
	var c3 := _mk(by2, ["立春"])
	var cs3 := Rules.combo_check(c3, Rules.build_pool(c3, 2), [], {"today": "立春"})
	var n3: Array = []
	for c in cs3:
		n3.append(c["name"])
	_ok(n3.has("今日之节"), "今日之节")


func _test_score_shape() -> void:
	# 节日牌效果：除夕 倍率 ×2 且 toCarry = 1
	var by2 := _by_name("mode2")
	var cards := _mk(by2, ["除夕"])
	var pool := Rules.build_pool(cards, 2)
	var r := Rules.score_shape(cards, pool, [], [], 2)
	_ok(int(r["toCarry"]) == 1, "除夕 toCarry = 1")
	_ok(absf(float(r["times"]) - 2.0) < 1e-6, "除夕 倍率 ×2")


func _play_auto(mode_id: int, players: int, seed_val: int) -> Dictionary:
	Game.start_game(mode_id, players, seed_val)
	var steps := 0
	var shows := 0
	while steps < 6000:
		steps += 1
		if Game.is_over():
			break
		if bool(Game.S.get("awaitingContinue", false)):
			shows += 1
			Game.continue_round()
			continue
		var r: String = Game.step()
		if r == "human":
			var me: Dictionary = Game.S["players"][0]
			var need := maxi(0, int(Game.S["currentBet"]) - int(me["roundBet"]))
			if need > int(me["chips"]):
				Game.human_allin()
			else:
				Game.human_call()
		elif r == "ai":
			Game.ai_act()
		elif r == "showdown":
			continue
		elif r == "end":
			break
	return {"steps": steps, "shows": shows}


func _test_games() -> void:
	for mode_id in [1, 2]:
		var rounds := 8 if mode_id == 1 else 6
		for n in [2, 3, 4]:
			for seed_val in [1, 2, 3, 4]:
				var res := _play_auto(mode_id, n, seed_val)
				var tag := "模式%d %d人 种子%d" % [mode_id, n, seed_val]
				_ok(Game.is_over(), tag + " 走到结算")
				_ok(res["steps"] < 6000, tag + " 收敛")
				var S: Dictionary = Game.S
				var chips := 0
				for p in S["players"]:
					chips += int(p["chips"])
				_ok(chips + int(S["pot"]) + int(S["carry"]) == 12 * n, tag + " 筹码守恒 %d/%d" % [chips + int(S["pot"]) + int(S["carry"]), 12 * n])
				_ok(int(S["round"]) <= rounds + 1, tag + " 回合数 %d ≤ %d" % [int(S["round"]), rounds + 1])
				_ok(int(S["seed"]) == seed_val, tag + " 记录种子")
	# 同种子可复现
	_play_auto(2, 3, 777)
	var c1: Array = []
	for p in Game.S["players"]:
		c1.append(int(p["chips"]))
	var d1: Array = []
	for c in Game.S["deck"]:
		d1.append(c["uid"])
	_play_auto(2, 3, 777)
	var c2: Array = []
	for p in Game.S["players"]:
		c2.append(int(p["chips"]))
	var d2: Array = []
	for c in Game.S["deck"]:
		d2.append(c["uid"])
	_ok(str(c1) == str(c2), "同种子同终局金币 %s" % str(c1))
	_ok(str(d1) == str(d2), "同种子同最终牌序")
