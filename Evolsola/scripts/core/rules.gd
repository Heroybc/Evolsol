class_name Rules
extends RefCounted
## 规则引擎（HTML 版 assets/engine.js 的逐函数移植）。
## 纯函数、不依赖场景树；数据表来自 Data（由 JS 版导出）。

static var _runs_cache: Dictionary = {}


# ---------- 工具 ----------
static func count_map(arr: Array) -> Dictionary:
	var m: Dictionary = {}
	for v in arr:
		m[v] = int(m.get(v, 0)) + 1
	return m


static func max_count(m: Dictionary) -> int:
	var x := 0
	for v in m.values():
		if int(v) > x:
			x = int(v)
	return x


static func sum_arr(arr: Array) -> int:
	var s := 0
	for v in arr:
		s += int(v)
	return s


static func runs_of(n: int) -> Array:
	if _runs_cache.has(n):
		return _runs_cache[n]
	var out: Array = []
	for s in range(0, 13 - n + 1):
		var r: Array = []
		for i in range(n):
			r.append(s + i)
		out.append(r)
	_runs_cache[n] = out
	return out


# ---------- 数字池 ----------
## mode 2/3：每张节日牌额外提供 1 个万能数字（一手最多 2 个）；mode 1 无万能牌。
static func build_pool(cards: Array, mode: int) -> Dictionary:
	var digits: Array = []
	var wilds := 0
	for ci in range(cards.size()):
		var c: Variant = cards[ci]
		if c == null:
			continue
		for v in c.get("digits", []):
			digits.append({"v": int(v), "season": c["season"], "ci": ci, "wild": false})
		if mode != 1 and c["type"] == "节日" and wilds < 2:
			wilds += 1
			digits.append({"v": null, "season": c["season"], "ci": ci, "wild": true})
	var kept: Array = []
	for c in cards:
		if c != null:
			kept.append(c)
	return {"digits": digits, "wilds": wilds, "cards": kept}


static func real_vals(pool: Dictionary) -> Array:
	var out: Array = []
	for d in pool["digits"]:
		if not d["wild"]:
			out.append(d)
	return out


static func _real_nums(pool: Dictionary) -> Array:
	var out: Array = []
	for d in real_vals(pool):
		out.append(int(d["v"]))
	return out


# ---------- 牌型判定（含万能数字） ----------
static func can_pair(pool: Dictionary) -> bool:
	if pool["digits"].size() < 2:
		return false
	return max_count(count_map(_real_nums(pool))) + int(pool["wilds"]) >= 2


static func can_two_pair(pool: Dictionary) -> bool:
	var W: int = pool["wilds"]
	var m := count_map(_real_nums(pool))
	var pairs := 0
	for v in m.values():
		if int(v) >= 2:
			pairs += 1
	var distinct := m.size()
	if pairs >= 2:
		return true
	if pairs == 1 and W >= 1 and distinct >= 2:
		return true
	if pairs == 0 and W >= 2 and distinct >= 2:
		return true
	return false


static func can_three(pool: Dictionary) -> bool:
	return max_count(count_map(_real_nums(pool))) + int(pool["wilds"]) >= 3


static func can_four(pool: Dictionary) -> bool:
	return max_count(count_map(_real_nums(pool))) + int(pool["wilds"]) >= 4


static func can_full_house(pool: Dictionary) -> bool:
	var W: int = pool["wilds"]
	var m := count_map(_real_nums(pool))
	var keys: Array = m.keys()
	for a in keys:
		for b in keys:
			if a == b:
				continue
			for wa in range(0, W + 1):
				var wb: int = W - wa
				if int(m[a]) + wa >= 3 and int(m[b]) + wb >= 2:
					return true
	return false


static func can_straight(pool: Dictionary) -> bool:
	var W: int = pool["wilds"]
	var m := count_map(_real_nums(pool))
	for run in runs_of(5):
		var need := 0
		for v in run:
			if not m.has(v):
				need += 1
		if need <= W:
			return true
	return false


static func can_flush(pool: Dictionary) -> bool:
	var W: int = pool["wilds"]
	var seasons: Array = []
	for d in real_vals(pool):
		seasons.append(d["season"])
	var by_s := count_map(seasons)
	for c in by_s.values():
		if int(c) + W >= 5:
			return true
	return false


static func can_straight_flush(pool: Dictionary) -> bool:
	var W: int = pool["wilds"]
	var real := real_vals(pool)
	for season in ["春", "夏", "秋", "冬"]:
		var s: Dictionary = {}
		for d in real:
			if d["season"] == season:
				s[int(d["v"])] = true
		for run in runs_of(5):
			var need := 0
			for v in run:
				if not s.has(v):
					need += 1
			if need <= W:
				return true
	return false


# ---------- 稀有牌型 ----------
static func can_same(pool: Dictionary, k: int) -> bool:
	return max_count(count_map(_real_nums(pool))) + int(pool["wilds"]) >= k


static func has_run_n(pool: Dictionary, runs: Array) -> bool:
	var W: int = pool["wilds"]
	var m := count_map(_real_nums(pool))
	for run in runs:
		var need := 0
		for v in run:
			if not m.has(v):
				need += 1
		if need <= W:
			return true
	return false


static func has_flush_n(pool: Dictionary, k: int) -> bool:
	var W: int = pool["wilds"]
	var seasons: Array = []
	for d in real_vals(pool):
		seasons.append(d["season"])
	var by_s := count_map(seasons)
	for c in by_s.values():
		if int(c) + W >= k:
			return true
	return false


static func has_straight_flush_n(pool: Dictionary, runs: Array) -> bool:
	var W: int = pool["wilds"]
	var real := real_vals(pool)
	for season in ["春", "夏", "秋", "冬"]:
		var s: Dictionary = {}
		for d in real:
			if d["season"] == season:
				s[int(d["v"])] = true
		for run in runs:
			var need := 0
			for v in run:
				if not s.has(v):
					need += 1
			if need <= W:
				return true
	return false


static func rare_of(hands: Array) -> Array:
	var out: Array = []
	for h in hands:
		if Data.RARE_HANDS.has(h):
			out.append(h)
	return out


static func pool_distinct(pool: Dictionary) -> int:
	var s: Dictionary = {}
	for d in pool["digits"]:
		if not d["wild"]:
			s[int(d["v"])] = true
	return s.size()


## 返回本回合所有「同时成立」的牌型（顺序与 JS 版一致）
static func detect_hands(pool: Dictionary) -> Array:
	var out: Array = []
	if pool["digits"].size() < 5:
		return out
	# 稀有档只在满 5 张出牌时判定
	if pool["cards"].size() >= 5:
		if has_straight_flush_n(pool, runs_of(10)):
			out.append("十连同花顺")
		if has_straight_flush_n(pool, runs_of(9)):
			out.append("九连同花顺")
		if has_straight_flush_n(pool, runs_of(8)):
			out.append("八连同花顺")
		if can_same(pool, 9):
			out.append("九同")
		if can_same(pool, 8):
			out.append("八同")
		if can_same(pool, 7):
			out.append("七同")
		if has_run_n(pool, runs_of(13)):
			out.append("十三连顺")
		if has_run_n(pool, runs_of(12)):
			out.append("十二连顺")
		if has_run_n(pool, runs_of(11)):
			out.append("十一连顺")
		if has_flush_n(pool, 13):
			out.append("十三花")
	if can_straight_flush(pool):
		out.append("同花顺")
	if can_four(pool):
		out.append("四条")
	if can_full_house(pool):
		out.append("葫芦")
	if can_flush(pool):
		out.append("同花")
	if can_straight(pool):
		out.append("顺子")
	if can_three(pool):
		out.append("三条")
	if can_two_pair(pool):
		out.append("两对")
	if can_pair(pool):
		out.append("一对")
	return out


static func _best_run_high(vals: Dictionary) -> int:
	var hi := -1
	for run in runs_of(5):
		var ok := true
		for v in run:
			if not vals.has(v):
				ok = false
				break
		if ok:
			hi = maxi(hi, int(run[4]))
	return hi


## 同牌型决胜：最高牌型的「数值向量」，逐位比大小
static func poker_vector(pool: Dictionary, best_name: String) -> Array:
	var real: Array = _real_nums(pool)
	var m := count_map(real)
	var vals_desc: Array = real.duplicate()
	vals_desc.sort()
	vals_desc.reverse()
	var take := func(n: int) -> Array:
		var out: Array = []
		for k in m.keys():
			if int(m[k]) >= n:
				out.append(int(k))
		out.sort()
		out.reverse()
		return out
	match best_name:
		"同花顺":
			for s in ["春", "夏", "秋", "冬"]:
				var setd: Dictionary = {}
				for d in real_vals(pool):
					if d["season"] == s:
						setd[int(d["v"])] = true
				var hi := _best_run_high(setd)
				if hi >= 0:
					return [hi]
			return vals_desc.slice(0, 5)
		"四条":
			var qs: Array = take.call(4)
			var q: int = int(qs[0]) if qs.size() > 0 else 0
			var k1 := 0
			for v in vals_desc:
				if int(v) != q:
					k1 = int(v)
					break
			return [q, k1]
		"葫芦":
			var ts: Array = take.call(3)
			var t3: int = int(ts[0]) if ts.size() > 0 else 0
			var pairs: Array = []
			for v in take.call(2):
				if int(v) != t3:
					pairs.append(int(v))
			var rest: Array = []
			for k in m.keys():
				if int(k) != t3:
					rest.append(int(k))
			var second: int = int(pairs[0]) if pairs.size() > 0 else (rest.max() if rest.size() > 0 else 0)
			return [t3, second]
		"同花":
			for s in ["春", "夏", "秋", "冬"]:
				var vs: Array = []
				for d in real_vals(pool):
					if d["season"] == s:
						vs.append(int(d["v"]))
				vs.sort()
				vs.reverse()
				if vs.size() >= 5:
					return vs.slice(0, 5)
			return vals_desc.slice(0, 5)
		"顺子":
			var setr: Dictionary = {}
			for v in real:
				setr[int(v)] = true
			return [_best_run_high(setr)]
		"三条":
			var t: int = int(take.call(3)[0])
			var rest2: Array = []
			for v in vals_desc:
				if int(v) != t:
					rest2.append(int(v))
			return [t] + rest2.slice(0, 2)
		"两对":
			var ps: Array = take.call(2).slice(0, 2)
			var k2 := 0
			for v in vals_desc:
				if int(v) != int(ps[0]) and int(v) != int(ps[1]):
					k2 = int(v)
					break
			return ps + [k2]
		"一对":
			var p: int = int(take.call(2)[0])
			var rest3: Array = []
			for v in vals_desc:
				if int(v) != p:
					rest3.append(int(v))
			return [p] + rest3.slice(0, 3)
		_:
			return vals_desc.slice(0, 5)


## 模式一用：取最高牌型 + 决胜用数字和
static func best_poker(pool: Dictionary) -> Dictionary:
	var hands := detect_hands(pool)
	var best := "散牌"
	var bi: int = Data.POKER_ORDER.size() - 1
	for h in hands:
		var i: int = Data.POKER_ORDER.find(h)
		if i >= 0 and i < bi:
			bi = i
			best = h
	var vals: Array = _real_nums(pool)
	vals.sort()
	vals.reverse()
	var tb := sum_arr(vals.slice(0, 5))
	return {
		"name": best,
		"rank": Data.POKER_ORDER.size() - 1 - bi,
		"tiebreak": tb,
		"vec": poker_vector(pool, best)
	}


# ---------- 十六点 ----------
static func sixteen_mode1(hand_cards: Array, public_card: Variant, use_public: bool) -> int:
	var t := 0
	for c in hand_cards:
		if c != null:
			t += int(c["sum"])
	if use_public and public_card != null:
		t += int(public_card["sum"])
	return t


static func sixteen_mode2(hand_cards: Array, public_card: Variant, use_public: bool) -> int:
	var t := 0
	for c in hand_cards:
		if c != null:
			t += int(c["dayPoint"])
	if use_public and public_card != null:
		t += int(public_card["dayPoint"])
	return t


## 望回合：返回最佳选择（取 ≤ 爆线 的最大值；两种方案都超线则爆）
static func best_sixteen(hand_cards: Array, public_card: Variant, mode: int, line: int = 16) -> Dictionary:
	var L := line if line > 0 else 16
	var a := sixteen_mode1(hand_cards, public_card, false) if mode == 1 else sixteen_mode2(hand_cards, public_card, false)
	var b := sixteen_mode1(hand_cards, public_card, true) if mode == 1 else sixteen_mode2(hand_cards, public_card, true)
	var ok: Array = []
	if a <= L:
		ok.append(a)
	if b <= L:
		ok.append(b)
	var total := 0
	var with_public := false
	if ok.size() > 0:
		total = int(ok.max())
		with_public = total == b
	else:
		total = mini(a, b)
	return {"total": total, "bust": total > L, "line": L, "withPublic": with_public, "noPublic": a}


static func sixteen_mult(total: int, bust: bool, line: int = 16) -> float:
	var L := line if line > 0 else 16
	if bust:
		return 0.5
	if total == L:
		return 2.0
	if total == L - 1:
		return 1.5
	if total >= L - 3:
		return 1.2
	if total >= L - 5:
		return 1.0
	return 0.8


# ---------- Combo（模式二/三） ----------
static func combo_check(cards: Array, pool: Dictionary, hands: Array, opts: Dictionary = {}) -> Array:
	var res: Array = []
	var names: Array = []
	var months: Array = []
	var day_points: Array = []
	for c in cards:
		names.append(c["name"])
		months.append(int(c.get("m", 0)))
		day_points.append(int(c.get("dayPoint", 0)))
	var has := func(n: String) -> bool: return names.has(n)

	# 1 月令成章
	var mset: Array = []
	for m in months:
		if not mset.has(m):
			mset.append(m)
	mset.sort()
	var best := 0
	var cur := 1
	for i in range(1, mset.size()):
		cur = cur + 1 if int(mset[i]) == int(mset[i - 1]) + 1 else 1
		best = maxi(best, cur)
	best = maxi(best, 1 if mset.size() > 0 else 0)
	if best >= 3:
		res.append({"name": "月令成章", "desc": "%d 个连续月份" % best, "mult": 2})

	# 2 朔望相对
	var has_d1 := false
	var has_d15 := false
	for c in cards:
		if int(c.get("d", 0)) == 1:
			has_d1 = true
		if int(c.get("d", 0)) == 15:
			has_d15 = true
	if has_d1 and has_d15:
		res.append({"name": "朔望相对", "desc": "同时握有初一与十五", "mult": 3})

	# 3 重日
	var dp_m := count_map(day_points)
	var dp_pairs := 0
	for v in dp_m.values():
		dp_pairs += int(v) / 2
	if dp_pairs > 0:
		res.append({"name": "重日", "desc": "%d 对同点" % dp_pairs, "chips": 10 * dp_pairs})

	# 4 同月
	var mo_m := count_map(months)
	var mo_pairs := 0
	for v in mo_m.values():
		mo_pairs += int(v) / 2
	if mo_pairs > 0:
		res.append({"name": "同月", "desc": "%d 对同月" % mo_pairs, "mult": 1 * mo_pairs})

	# 5 二分二至
	var nf := 0
	for nm in ["春分", "秋分", "夏至", "冬至"]:
		if names.has(nm):
			nf += 1
	if nf >= 2:
		res.append({"name": "二分二至", "desc": "%d 个分至" % nf, "times": 1.5})

	# 6 四立同辉
	var nl := 0
	for nm in ["立春", "立夏", "立秋", "立冬"]:
		if names.has(nm):
			nl += 1
	if nl >= 2:
		res.append({"name": "四立同辉", "desc": "%d 立齐聚" % nl, "mult": 6 if nl >= 3 else 3})

	# 7 天地交泰
	if (has.call("春分") or has.call("秋分")) and (has.call("夏至") or has.call("冬至")):
		res.append({"name": "天地交泰", "desc": "分至交汇", "times": 2})

	# 8 岁首岁末
	if (has.call("立春") and has.call("大寒")) or (has.call("春节") and has.call("除夕")):
		res.append({"name": "岁首岁末", "desc": "一元复始", "times": 2})

	# 9 节气连环
	if hands.has("顺子"):
		res.append({"name": "节气连环", "desc": "五数连珠", "mult": 2})

	# 10 四时流转 / 11 一季当令
	var seasons: Dictionary = {}
	for c in cards:
		seasons[c["season"]] = true
	if seasons.size() >= 3:
		res.append({"name": "四时流转", "desc": "%d 季同堂" % seasons.size(), "mult": 2})
	if cards.size() > 0 and seasons.size() == 1:
		res.append({"name": "一季当令", "desc": "同气连枝", "mult": 2})

	# 12 序贯（仅模式二/三，且无节日牌）
	var all_order := true
	for c in cards:
		if int(c.get("order", 0)) <= 0:
			all_order = false
			break
	if all_order and cards.size() > 0:
		var o: Array = []
		for c in cards:
			o.append(int(c["order"]))
		o.sort()
		var ok := o.size() >= 2
		for i in range(1, o.size()):
			if int(o[i]) != int(o[i - 1]) + 1:
				ok = false
				break
		if ok:
			res.append({"name": "序贯", "desc": "三候相续", "plusMult": 1.5})

	# 13 节庆盈门
	var nfest := 0
	for c in cards:
		if c["type"] == "节日":
			nfest += 1
	if nfest > 0:
		res.append({"name": "节庆盈门", "desc": "%d 张节庆牌" % nfest, "chips": 20 * nfest})

	# 14 重数
	var mx := max_count(count_map(_real_nums(pool)))
	if mx >= 3:
		res.append({"name": "重数", "desc": "同一数字出现 %d 次" % mx, "chips": 15})

	# 16 今日之节
	var today: String = str(opts.get("today", ""))
	if today != "" and names.has(today):
		res.append({"name": "今日之节", "desc": "正逢" + today, "times": 2})

	return res


# ---------- 节日牌效果 ----------
static func _apply_festival(ctx: Dictionary, fname: String) -> void:
	match fname:
		"春节":
			ctx["addMult"] += 3
		"元宵":
			ctx["times"] *= 1.5
		"社日":
			if int(ctx["sameSeason"]) >= 2:
				ctx["addMult"] += 4
		"上巳":
			ctx["chips"] += int(ctx["digitSum"]) * 2
		"端午":
			ctx["takeFromWinner"] = 1
		"七夕":
			ctx["repeat"] = true
		"中元":
			ctx["rob"] = true
		"中秋":
			if bool(ctx["has15"]):
				ctx["addMult"] += 5
		"重阳":
			if bool(ctx["twoPairUp"]):
				ctx["addMult"] += 4
		"下元":
			if bool(ctx["threeUp"]):
				ctx["chips"] += 25
		"腊八":
			ctx["chips"] += 30
		"除夕":
			ctx["times"] *= 2
			ctx["toCarry"] = 1


# ---------- 朔回合结算 ----------
static func score_shape(cards: Array, pool: Dictionary, hands: Array, combos: Array, mode: int) -> Dictionary:
	var digit_sum := sum_arr(_real_nums(pool))
	var chips := digit_sum * 2
	var add_mult := 0.0
	var times := 1.0
	for h in hands:
		var t: Dictionary = Data.SCORE_TABLE[h]
		chips += int(t["time"])
		add_mult += float(t["mult"])

	var season_counts: Array = []
	for c in cards:
		season_counts.append(c["season"])
	var same_season := max_count(count_map(season_counts))

	var has15 := false
	for c in cards:
		if int(c.get("d", 0)) == 15:
			has15 = true
	var two_pair_up: bool = hands.has("两对") or hands.has("葫芦") or hands.has("四条")
	var three_up: bool = hands.has("三条") or hands.has("葫芦") or hands.has("四条") or hands.has("同花顺")

	var ctx := {
		"chips": chips, "addMult": add_mult, "times": times, "digitSum": digit_sum,
		"sameSeason": same_season, "has15": has15, "twoPairUp": two_pair_up, "threeUp": three_up,
		"toCarry": 0, "takeFromWinner": 0, "rob": false, "repeat": false
	}

	var fests: Array = []
	for c in cards:
		if c["type"] == "节日" and Data.FESTIVAL_TEXT.has(c["name"]):
			fests.append(c)
	for f in fests:
		_apply_festival(ctx, f["name"])
	if bool(ctx["repeat"]) and fests.size() >= 2:
		for f in fests:
			_apply_festival(ctx, f["name"])

	var base_chips: int = ctx["chips"]
	var base_mult: float = ctx["addMult"]
	var base_times: float = ctx["times"]
	var detail: Array = []
	for h in hands:
		var t: Dictionary = Data.SCORE_TABLE[h]
		detail.append({"name": h, "time": int(t["time"]), "mult": t["mult"], "kind": "hand"})
	for c in combos:
		if c.has("chips"):
			base_chips += int(c["chips"])
		if c.has("mult"):
			base_mult += float(c["mult"])
		if c.has("plusMult"):
			base_mult += float(c["plusMult"])
		if c.has("times"):
			base_times *= float(c["times"])
		detail.append({
			"name": c["name"], "desc": c.get("desc", ""),
			"chips": int(c.get("chips", 0)), "mult": float(c.get("mult", c.get("plusMult", 0))),
			"times": float(c.get("times", 0)), "kind": "combo"
		})
	for f in fests:
		detail.append({"name": f["name"], "desc": Data.FESTIVAL_TEXT[f["name"]], "kind": "fest"})

	return {
		"chips": int(round(float(base_chips))),
		"mult": float("%.2f" % base_mult),
		"times": float("%.2f" % base_times),
		"score": int(round(float(base_chips) * base_mult * base_times)),
		"detail": detail,
		"toCarry": int(ctx["toCarry"]),
		"takeFromWinner": int(ctx["takeFromWinner"]),
		"rob": bool(ctx["rob"])
	}


## 今日之节：返回当天（2026 年）对应的牌名（无则空串）
static func today_card_name(deck: Array) -> String:
	var d := Time.get_date_dict_from_system()
	if int(d["year"]) != 2026:
		return ""
	var mm := int(d["month"])
	var dd := int(d["day"])
	var hit := ""
	var hit2 := ""
	for c in deck:
		if c["type"] == "节气" and int(c.get("m", -1)) == mm and int(c.get("d", -1)) == dd:
			hit = c["name"]
	for c in deck:
		if c["type"] == "节日" and int(c.get("m", -1)) == mm and int(c.get("d", -1)) == dd:
			hit2 = c["name"]
	var t := hit2 if hit2 != "" else hit
	return t
