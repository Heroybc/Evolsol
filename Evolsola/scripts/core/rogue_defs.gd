class_name RogueDefs
extends RefCounted
## 衍时纪（无尽 · 朔望 / 每日挑战）静态数值表：节令牌、符箓、优惠券、劫、遗物、目标分曲线。
## 与 HTML 原版 assets/rogue.js 顶部数值表逐条一致；所有效果集中在 joker_score / neg_apply 等函数里派发。

const TIER_TARGET := [
	[23000, 33000, 40000],
	[60000, 86000, 105000],
	[156000, 227000, 274000],
	[405000, 587000, 708000],
	[1051000, 1530000, 1840000],
	[2737000, 3968000, 4784000],
	[7107000, 10304000, 12443000],
	[18469000, 26772000, 32315000]
]
const TIER_COIN := [32, 45, 60, 78, 100, 126, 158, 195]
const BLIND_NAME := ["小关", "大关", "劫"]
const BLIND_SUB := ["标准目标分", "目标分更高", "Boss 关：附加一条限制"]
const UP_MAX := 3
const UP_TIME := 12
const UP_MULT := 0.6
const BASE_TIERS := 8
const CARD_HAND_LIMIT := 5

const RARITY := [
	{"n": "普通", "cost": 30, "sell": 15},
	{"n": "罕见", "cost": 50, "sell": 25},
	{"n": "稀有", "cost": 80, "sell": 40},
	{"n": "传说", "cost": 120, "sell": 60}
]

## 节令牌（常驻被动）。lock 非空时要先在局外成就里解锁，才会进商店牌池。
const JOKERS := [
	# ── 普通：加法底分 / 经济 ──
	{"id": "guyu", "n": "谷雨", "s": "润物", "r": 0, "text": "每张打出的牌 +14 底分"},
	{"id": "jingzhe", "n": "惊蛰", "s": "初动", "r": 0, "text": "每张打出的节气牌 +18 底分"},
	{"id": "xiaoman", "n": "小满", "s": "未盈", "r": 0, "text": "每张留在手里的牌 +16 底分"},
	{"id": "bailu", "n": "白露", "s": "凝霜", "r": 0, "text": "打出的牌每多 1 种季（花色），底分 +25"},
	{"id": "zishi", "n": "子时", "s": "交子", "r": 0, "text": "打出的牌含数字 0 → +90 底分"},
	{"id": "dengshi", "n": "元宵", "s": "灯市", "r": 0, "text": "每通过一关额外 +12 金币"},
	{"id": "suanshou", "n": "算筹", "s": "聚财", "r": 0, "passive": {"interestCap": 5}, "text": "利息上限 +5"},
	# ── 罕见：条件乘法 / 经济 ──
	{"id": "xiazhi", "n": "夏至", "s": "阳极", "r": 1, "text": "每次出牌，倍率 ×1.5"},
	{"id": "tongqi", "n": "同气", "s": "连枝", "r": 1, "text": "打出的牌全属同一季 → 倍率 ×2"},
	{"id": "duiying", "n": "对影", "s": "成双", "r": 1, "text": "每成立 1 种牌型 +3 倍率"},
	{"id": "xuguan", "n": "序贯", "s": "连珠", "r": 1, "text": "同时成立 ≥3 种牌型 → 倍率 ×2"},
	{"id": "duanwu", "n": "端午", "s": "辟邪", "r": 1, "text": "每打出 1 张节日牌，倍率 ×1.6（可连乘）"},
	{"id": "chongshu", "n": "重数", "s": "叠影", "r": 1, "text": "打出的数字里，某个数字出现 ≥3 次 → 倍率 ×2"},
	{"id": "shuowang", "n": "朔望", "s": "盈虚", "r": 1, "text": "本关第 4 次出牌起，倍率 ×2.5"},
	{"id": "shiji", "n": "市集", "s": "丰穰", "r": 1, "text": "每通过一关额外 +20 金币"},
	# ── 稀有：成型流派 ──
	{"id": "sishi", "n": "四时", "s": "流转", "r": 2, "text": "打出的牌含 3 种季 → 倍率 ×3"},
	{"id": "wuqi", "n": "五气", "s": "朝元", "r": 2, "text": "同时成立 ≥5 种牌型 → 倍率 ×3"},
	{"id": "lianhuan", "n": "连环", "s": "节气", "r": 2, "text": "成立顺子 → 倍率 ×4"},
	{"id": "yise", "n": "一色", "s": "同花", "r": 2, "text": "成立同花 → 倍率 ×4"},
	{"id": "diecui", "n": "叠翠", "s": "葫芦", "r": 2, "text": "成立葫芦 / 四条 / 同花顺 → 倍率 ×3.5"},
	{"id": "yingyue", "n": "盈月", "s": "将满", "r": 2, "text": "本关分数过半后，再出牌倍率 ×2.5"},
	{"id": "chonglou", "n": "重楼", "s": "叠嶂", "r": 2, "text": "七同 ×3、八同 ×9、九同 ×27（同族一起成立时连乘）"},
	{"id": "jishu", "n": "极数", "s": "穷极", "r": 2, "text": "每成立 1 种稀有牌型，倍率 ×2（可连乘）"},
	{"id": "zhoutian", "n": "周天", "s": "周流", "r": 2, "text": "打出的数字覆盖 ≥10 种 → 倍率 ×8"},
	{"id": "bayin", "n": "八音", "s": "克谐", "r": 2, "text": "同时成立 ≥10 种牌型 → 倍率 ×5"},
	# ── 传说：自带代价的引擎 ──
	{"id": "taiyi", "n": "太一", "s": "衍时", "r": 3, "text": "本局每出过 1 次牌，倍率 +0.25（累积）"},
	{"id": "lunhui", "n": "轮回", "s": "不息", "r": 3, "text": "每过 1 关，倍率 ×1.15（可连乘累积）"},
	{"id": "qiongqi", "n": "穷奇", "s": "暴食", "r": 3, "flag": {"playsMinus": 1}, "text": "倍率 ×2.5；代价：每关少 1 次出牌"},
	{"id": "tianji", "n": "天机", "s": "机变", "r": 3, "text": "每多带 1 张其他节令牌，倍率 +1.3"},
	{"id": "wending", "n": "问鼎", "s": "逐鹿", "r": 3, "text": "同时成立 ≥10 种牌型 → 倍率 ×12；每多 1 种再 ×2（连乘）"},
	# ── 局外解锁（variety not power：解锁才进池）──
	{"id": "guanshi", "n": "观时", "s": "不重", "r": 1, "lock": "rogue_half", "text": "打出的数字互不重复 → 倍率 ×2"},
	{"id": "tianjuan", "n": "天眷", "s": "垂青", "r": 2, "lock": "all_modes", "text": "每成立 1 种稀有牌型，底分 +100"},
	{"id": "guiyi", "n": "归一", "s": "周而复始", "r": 3, "lock": "rogue_break", "text": "每过 1 大轮，倍率 ×1.5（可连乘累积）"},
	# ── 关注回馈：限定节令牌 ──
	{"id": "guantian", "n": "观天", "s": "知时", "r": 1, "lock": "follow_gift", "text": "每关第一次出牌，倍率 ×2"}
]

const TALISMANS := [
	{"id": "huanri", "n": "换日", "s": "洗牌", "cost": 12, "text": "手牌全部弃掉，重新摸等量"},
	{"id": "chouqian", "n": "抽签", "s": "补手", "cost": 10, "text": "把手牌补到上限"},
	{"id": "shiqian", "n": "时迁", "s": "借时", "cost": 18, "text": "本关出牌次数 +1"},
	{"id": "xirang", "n": "息壤", "s": "缓行", "cost": 14, "text": "本关弃牌次数 +2"},
	{"id": "dianjin", "n": "点金", "s": "生财", "cost": 10, "text": "立刻 +10 金币"},
	{"id": "cuili", "n": "淬砺", "s": "锋锐", "cost": 16, "text": "本关所有底分 +120"},
	{"id": "beizhi", "n": "倍之", "s": "叠运", "cost": 20, "text": "本关倍率 ×1.5"},
	{"id": "zeji", "n": "择吉", "s": "趋避", "cost": 22, "text": "本关目标分降低 25%"}
]

const VOUCHERS := [
	{"id": "jieling", "n": "节令", "cost": 60, "text": "节令牌携带上限 +1"},
	{"id": "yuyu", "n": "余裕", "cost": 55, "text": "每关出牌次数 +1"},
	{"id": "satuo", "n": "洒脱", "cost": 45, "text": "每关弃牌次数 +1"},
	{"id": "fengnian", "n": "丰年", "cost": 40, "text": "利息上限 +5"},
	{"id": "chonglai", "n": "重来", "cost": 35, "text": "商店刷新费用降为 2 金币"},
	{"id": "xianji", "n": "先机", "cost": 50, "text": "手牌上限 +1"}
]

## 劫（Boss 负面，第 n 大轮的劫固定用第 n 条）
const NEGS := [
	{"n": "重税", "text": "下一家商店涨价 20%"},
	{"n": "形散", "text": "对子与两对不再提供倍率", "flag": {"noPairMult": true}},
	{"n": "局窄", "text": "本关手牌上限 -2"},
	{"n": "路狭", "text": "弃牌次数 -1"},
	{"n": "钝锋", "text": "所有加法底分（来自节令牌与遗物）减半", "flag": {"halfChip": true}},
	{"n": "枯竭", "text": "弃牌不再补牌", "flag": {"noRedraw": true}},
	{"n": "时促", "text": "出牌次数 -1"},
	{"n": "天倾", "text": "全局倍率 ×0.7", "flag": {"x07": true}}
]

## 遗物（打完劫之后三选一，最多 4 件）
const RELICS := [
	{"id": "guibiao", "n": "圭表", "text": "每关开局多 1 次弃牌"},
	{"id": "tonghu", "n": "铜壶", "text": "每通过一关额外 +8 金币"},
	{"id": "yuheng", "n": "玉衡", "text": "每张打出的牌 +5 底分"},
	{"id": "jinfan", "n": "金乌", "text": "每次出牌固定 +0.6 倍率"},
	{"id": "yuejing", "n": "月精", "text": "手牌上限 +1"},
	{"id": "xuangui", "n": "玄圭", "text": "商店所有商品 9 折"},
	{"id": "suanchou", "n": "算筹", "text": "利息上限 +3"},
	{"id": "putuan", "n": "蒲团", "text": "每关出牌次数 +1"}
]

## 每日挑战修饰词（一正一负，按日期哈希选取）
const DAILY_POS := [
	{"id": "丰饶", "text": "起始金币 +6"},
	{"id": "破晓", "text": "每关出牌次数 +1"},
	{"id": "顺遂", "text": "所有目标分 ×0.85"},
	{"id": "广纳", "text": "节令牌携带上限 +1"}
]
const DAILY_NEG := [
	{"id": "苛税", "text": "商店价格 ×1.25"},
	{"id": "逆风", "text": "所有目标分 ×1.15"},
	{"id": "吝啬", "text": "每关通关金币减半"},
	{"id": "困顿", "text": "起始金币只有 1"}
]


static func js_round(x: float) -> int:
	return int(floor(x + 0.5))


static func tier_target(tier: int, blind: int) -> int:
	if tier < BASE_TIERS:
		return int(TIER_TARGET[tier][blind])
	var base: int = int(TIER_TARGET[BASE_TIERS - 1][2])
	var extra: int = tier - (BASE_TIERS - 1)
	return js_round(float(base) * pow(2.6, float(extra)) * [1.0, 1.45, 1.75][blind])


static func tier_coin(tier: int) -> int:
	if tier < TIER_COIN.size():
		return int(TIER_COIN[tier])
	return js_round(float(TIER_COIN[TIER_COIN.size() - 1]) * pow(1.25, float(tier - (TIER_COIN.size() - 1))))


static func neg_for(tier: int) -> Dictionary:
	var i: int = tier if tier < NEGS.size() else (tier % NEGS.size())
	return NEGS[i]


static func joker_by_id(id: String) -> Variant:
	for j in JOKERS:
		if j["id"] == id:
			return j
	return null


static func relic_by_id(id: String) -> Variant:
	for r in RELICS:
		if r["id"] == id:
			return r
	return null


static func voucher_by_id(id: String) -> Variant:
	for v in VOUCHERS:
		if v["id"] == id:
			return v
	return null


static func talisman_by_id(id: String) -> Variant:
	for t in TALISMANS:
		if t["id"] == id:
			return t
	return null


# ============================== 计分辅助 ==============================
static func _add_chips(ctx: Dictionary, v: int, label: String) -> void:
	if v == 0:
		return
	ctx["chips"] = int(ctx["chips"]) + v
	ctx["log"].append({"k": "chip", "label": label, "v": v})


static func _add_mult(ctx: Dictionary, v: float, label: String) -> void:
	if v == 0.0:
		return
	ctx["mult"] = float(ctx["mult"]) + v
	ctx["log"].append({"k": "mult", "label": label, "v": v})


static func _x_mult(ctx: Dictionary, v: float, label: String) -> void:
	ctx["xmult"] = float(ctx["xmult"]) * v
	ctx["log"].append({"k": "x", "label": label, "v": v})


static func _season_count(cards: Array) -> int:
	var s: Dictionary = {}
	for c in cards:
		s[c["season"]] = true
	return s.size()


static func _max_digit_count(pool: Dictionary) -> int:
	var m: Dictionary = {}
	for d in pool["digits"]:
		if not d["wild"]:
			var v: int = int(d["v"])
			m[v] = int(m.get(v, 0)) + 1
	var x := 0
	for k in m:
		if int(m[k]) > x:
			x = int(m[k])
	return x


# ============================== 节令牌计分效果 ==============================
static func joker_score(id: String, ctx: Dictionary) -> void:
	var played: Array = ctx["played"]
	var held: Array = ctx["held"]
	var pool: Dictionary = ctx["pool"]
	var hands: Array = ctx["hands"]
	var blind: Dictionary = ctx["blind"]
	var run: Dictionary = ctx["run"]
	match id:
		"guyu":
			_add_chips(ctx, 14 * played.size(), "谷雨")
		"jingzhe":
			var n := 0
			for x in played:
				if str(x["type"]) == "节气":
					n += 1
			_add_chips(ctx, 18 * n, "惊蛰")
		"xiaoman":
			_add_chips(ctx, 16 * held.size(), "小满")
		"bailu":
			_add_chips(ctx, 25 * _season_count(played), "白露")
		"zishi":
			var hit := false
			for x in played:
				for d in x["digits"]:
					if int(d) == 0:
						hit = true
			if hit:
				_add_chips(ctx, 90, "子时")
		"xiazhi":
			_x_mult(ctx, 1.5, "夏至")
		"tongqi":
			if _season_count(played) == 1:
				_x_mult(ctx, 2.0, "同气")
		"duiying":
			_add_mult(ctx, 3.0 * hands.size(), "对影")
		"xuguan":
			if hands.size() >= 3:
				_x_mult(ctx, 2.0, "序贯")
		"duanwu":
			var nf := 0
			for x in played:
				if str(x["type"]) == "节日":
					nf += 1
			if nf > 0:
				_x_mult(ctx, pow(1.6, nf), "端午")
		"chongshu":
			if _max_digit_count(pool) >= 3:
				_x_mult(ctx, 2.0, "重数")
		"shuowang":
			if int(blind["playsUsed"]) >= 4:
				_x_mult(ctx, 2.5, "朔望")
		"sishi":
			if _season_count(played) >= 3:
				_x_mult(ctx, 3.0, "四时")
		"wuqi":
			if hands.size() >= 5:
				_x_mult(ctx, 3.0, "五气")
		"lianhuan":
			if hands.has("顺子"):
				_x_mult(ctx, 4.0, "连环")
		"yise":
			if hands.has("同花"):
				_x_mult(ctx, 4.0, "一色")
		"diecui":
			if hands.has("葫芦") or hands.has("四条") or hands.has("同花顺"):
				_x_mult(ctx, 3.5, "叠翠")
		"yingyue":
			if float(blind["score"]) >= float(blind["target"]) / 2.0:
				_x_mult(ctx, 2.5, "盈月")
		"chonglou":
			var n := 0
			for h in Rules.rare_of(hands):
				if str(h).right(1) == "同":
					n += 1
			if n > 0:
				_x_mult(ctx, pow(3.0, n), "重楼")
		"jishu":
			var n := Rules.rare_of(hands).size()
			if n > 0:
				_x_mult(ctx, pow(2.0, n), "极数")
		"zhoutian":
			if Rules.pool_distinct(pool) >= 10:
				_x_mult(ctx, 8.0, "周天")
		"bayin":
			if hands.size() >= 10:
				_x_mult(ctx, 5.0, "八音")
		"taiyi":
			_add_mult(ctx, 0.25 * int(run["playsTotal"]), "太一")
		"lunhui":
			_x_mult(ctx, pow(1.15, int(run["blindsCleared"])), "轮回")
		"qiongqi":
			_x_mult(ctx, 2.5, "穷奇")
		"tianji":
			_add_mult(ctx, 1.3 * maxi(0, run["jokers"].size() - 1), "天机")
		"wending":
			var n := hands.size()
			if n >= 10:
				_x_mult(ctx, 12.0 * pow(2.0, n - 10), "问鼎")
		"guanshi":
			var vals: Array = []
			for d in pool["digits"]:
				if not d["wild"]:
					vals.append(int(d["v"]))
			var uniq: Dictionary = {}
			for v in vals:
				uniq[v] = true
			if vals.size() > 0 and uniq.size() == vals.size():
				_x_mult(ctx, 2.0, "观时")
		"tianjuan":
			var n := Rules.rare_of(hands).size()
			if n > 0:
				_add_chips(ctx, 100 * n, "天眷")
		"guiyi":
			_x_mult(ctx, pow(1.5, int(run.get("tier", 0)) + 1), "归一")
		"guantian":
			if int(blind["playsUsed"]) == 1:
				_x_mult(ctx, 2.0, "观天")
		_:
			pass


# ============================== 遗物计分效果 ==============================
static func relic_score(id: String, ctx: Dictionary) -> void:
	match id:
		"yuheng":
			_add_chips(ctx, 5 * ctx["played"].size(), "玉衡")
		"jinfan":
			_add_mult(ctx, 0.6, "金乌")
		_:
			pass


# ============================== 劫的即时效果（作用于本关 B）==============================
static func neg_apply(neg_name: String, b: Dictionary) -> void:
	match neg_name:
		"重税":
			b["priceUp"] = true
		"局窄":
			b["handMax"] = int(b["handMax"]) - 2
		"路狭":
			b["discardsLeft"] = maxi(0, int(b["discardsLeft"]) - 1)
		"时促":
			b["playsLeft"] = maxi(1, int(b["playsLeft"]) - 1)
		_:
			pass


# ============================== 符箓（作用于 B / R，由 Rogue 调用）==============================
static func apply_talisman_effect(tid: String, run: Dictionary, b: Dictionary, fill_cb: Callable) -> void:
	if b.is_empty():
		return
	match tid:
		"huanri":
			var n: int = b["hand"].size()
			b["hand"] = []
			b["sel"] = []
			fill_cb.call(n)
		"chouqian":
			fill_cb.call(int(b["handMax"]) - b["hand"].size())
		"shiqian":
			b["playsLeft"] = int(b["playsLeft"]) + 1
		"xirang":
			b["discardsLeft"] = int(b["discardsLeft"]) + 2
		"dianjin":
			run["coins"] = int(run["coins"]) + 10
		"cuili":
			b["chipBuff"] = int(b["chipBuff"]) + 120
		"beizhi":
			b["multBuff"] = float(b["multBuff"]) * 1.5
		"zeji":
			b["target"] = js_round(float(b["target"]) * 0.75)
		_:
			pass


static func apply_voucher_effect(vid: String, run: Dictionary) -> void:
	match vid:
		"jieling":
			run["jokerMax"] = int(run["jokerMax"]) + 1
		"yuyu":
			run["playsMax"] = int(run["playsMax"]) + 1
		"satuo":
			run["discardsMax"] = int(run["discardsMax"]) + 1
		"fengnian":
			run["interestCap"] = int(run["interestCap"]) + 5
		"chonglai":
			run["rerollCost"] = 2
		"xianji":
			run["handMax"] = int(run["handMax"]) + 1
		_:
			pass


static func apply_relic_effect(rid: String, run: Dictionary) -> void:
	match rid:
		"guibiao":
			run["discardsMax"] = int(run["discardsMax"]) + 1
		"yuejing":
			run["handMax"] = int(run["handMax"]) + 1
		"xuangui":
			run["priceMul"] = float(js_round(float(run["priceMul"]) * 90.0)) / 100.0
		"suanchou":
			run["interestCap"] = int(run["interestCap"]) + 3
		"putuan":
			run["playsMax"] = int(run["playsMax"]) + 1
		_:
			pass


static func apply_daily_effect(id: String, run: Dictionary) -> void:
	match id:
		"丰饶":
			run["coins"] = int(run["coins"]) + 6
		"破晓":
			run["playsMax"] = int(run["playsMax"]) + 1
		"顺遂":
			run["targetMul"] = float(run["targetMul"]) * 0.85
		"广纳":
			run["jokerMax"] = int(run["jokerMax"]) + 1
		"苛税":
			run["priceMul"] = float(run["priceMul"]) * 1.25
		"逆风":
			run["targetMul"] = float(run["targetMul"]) * 1.15
		"吝啬":
			run["coinMul"] = float(run["coinMul"]) * 0.5
		"困顿":
			run["coins"] = 1
		_:
			pass
