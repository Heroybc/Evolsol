extends Node
## UITest — 真实输入（push_input）冒烟 + 响应式 / 安全区布局断言（headless 可跑）。
## 覆盖：菜单 → 规则/故事弹窗 → 选模式/人数 → 进入牌桌 → 弹窗开合 → 跟注/梭哈打完一局
## → 摊牌 → 终局 → 再来一局 → 退出；桌面 / 手机竖屏 / 手机横屏 × 顶部安全区 inset=48 的布局断言。

var app: Control
var errors: Array = []
var checks := 0


func _ok(cond: bool, msg: String) -> void:
	checks += 1
	if not cond:
		errors.append(msg)
		print("UI FAIL: ", msg)


func _frames(n: int = 2) -> void:
	for _i in n:
		await get_tree().process_frame


func _wait(sec: float) -> void:
	await get_tree().create_timer(sec).timeout


# ---------------- 控件查找 ----------------
func _all_buttons(node: Node, out: Array) -> void:
	for c in node.get_children():
		if c is Button and c.is_visible_in_tree():
			out.append(c)
		_all_buttons(c, out)


func _buttons() -> Array:
	var out: Array = []
	_all_buttons(app, out)
	return out


func _find_btn(text: String, exact: bool = true, need_enabled: bool = true) -> Button:
	for b in _buttons():
		var t := str((b as Button).text)
		var hit := (t == text) if exact else t.begins_with(text)
		if hit and (not need_enabled or not (b as Button).disabled):
			return b as Button
	return null


func _has_btn(text: String, exact: bool = true) -> bool:
	return _find_btn(text, exact, false) != null


func _find_label(text: String) -> Label:
	for c in app.find_children("*", "Label", true, false):
		if (c as Label).text == text and (c as Label).is_visible_in_tree():
			return c as Label
	return null


func _find_label_part(part: String) -> Label:
	for c in app.find_children("*", "Label", true, false):
		if (c as Label).text.contains(part) and (c as Label).is_visible_in_tree():
			return c as Label
	return null


func _modal_title() -> String:
	if app._modal_root == null or not is_instance_valid(app._modal_root):
		return ""
	for c in app._modal_root.find_children("*", "Label", true, false):
		var l := c as Label
		if l.is_visible_in_tree() and l.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER:
			return l.text
	return ""


func _modal_buttons() -> Array:
	var out: Array = []
	if app._modal_root != null and is_instance_valid(app._modal_root):
		_all_buttons(app._modal_root, out)
	return out


func _find_drag_scroll(node: Node) -> DragScroll:
	for c in node.get_children():
		if c is DragScroll:
			return c as DragScroll
		var r := _find_drag_scroll(c)
		if r != null:
			return r
	return null


func _drag(a: Vector2, b: Vector2, steps: int = 8) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = a
	ev.global_position = a
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	get_viewport().push_input(ev, true)
	await get_tree().process_frame
	for i in range(1, steps + 1):
		var p := a.lerp(b, float(i) / float(steps))
		var mm := InputEventMouseMotion.new()
		mm.position = p
		mm.global_position = p
		mm.button_mask = MOUSE_BUTTON_MASK_LEFT
		get_viewport().push_input(mm, true)
		await get_tree().process_frame
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = b
	up.global_position = b
	up.button_mask = 0
	get_viewport().push_input(up, true)
	await get_tree().process_frame


func _in_scroll(c: Control) -> bool:
	var n: Node = c.get_parent()
	while n != null:
		if n is ScrollContainer:
			return true
		n = n.get_parent()
	return false


# ---------------- 真实输入 ----------------
func _click(pos: Vector2) -> void:
	var mm := InputEventMouseMotion.new()
	mm.position = pos
	mm.global_position = pos
	get_viewport().push_input(mm, true)
	await get_tree().process_frame
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		get_viewport().push_input(ev, true)
		await get_tree().process_frame


func _click_control(c: Control) -> bool:
	if c == null or not is_instance_valid(c):
		_ok(false, "click_control: null/invalid control")
		return false
	var r := c.get_global_rect()
	var pos := r.get_center()
	var vr := get_viewport().get_visible_rect()
	if not vr.grow(2.0).has_point(pos):
		var nm: String = (c as Button).text if c is Button else c.name
		_ok(false, "target outside viewport: [%s] pos=%s viewport=%s" % [nm, str(pos), str(vr)])
		return false
	await _click(pos)
	await _frames(2)
	return true


func _find_more() -> Button:
	if app._modal_root != null and is_instance_valid(app._modal_root):
		for b in _modal_buttons():
			if str((b as Button).text).begins_with("更多"):
				return b as Button
		return null
	for b in _buttons():
		if str((b as Button).text).begins_with("更多"):
			return b as Button
	return null


## 找按钮；被折进「更多 ⋯」时先展开再取
func _reveal_btn(text: String, exact: bool = true) -> Button:
	var b := _find_btn(text, exact)
	if b != null:
		return b
	var m := _find_more()
	if m == null:
		return null
	await _click_control(m)
	await _frames(2)
	return _find_btn(text, exact)


func _click_btn(text: String, exact: bool = true) -> bool:
	var b: Button = await _reveal_btn(text, exact)
	if b == null:
		_ok(false, "button not found: [" + text + "] exact=" + str(exact))
		return false
	return await _click_control(b)


func _click_mode_card(title: String) -> bool:
	var l := _find_label(title)
	if l == null:
		_ok(false, "mode card label not found: " + title)
		return false
	var n: Node = l
	while n != null and not (n is PanelContainer):
		n = n.get_parent()
	if n == null:
		_ok(false, "mode card panel not found: " + title)
		return false
	return await _click_control(n as Control)


# ---------------- 布局断言 ----------------
func _check_layout(tag: String, inset: float) -> void:
	var vr := get_viewport().get_visible_rect()
	var eps := 1.0
	var content: Control = app._content
	_ok(content.get_global_rect().position.y >= inset - eps,
		"%s: 内容区顶部 %.1f 应 >= 安全区 %.1f" % [tag, content.get_global_rect().position.y, inset])
	var n_btn := 0
	for b in _buttons():
		var btn: Button = b
		var r := btn.get_global_rect()
		n_btn += 1
		_ok(r.position.y >= inset - eps,
			"%s: 按钮[%s] 顶部 %.1f 被安全区 %.1f 遮挡" % [tag, btn.text, r.position.y, inset])
		if _in_scroll(btn):
			continue
		_ok(r.position.x >= -eps and r.end.x <= vr.size.x + eps,
			"%s: 按钮[%s] 水平溢出 x=%.1f..%.1f / 视口宽 %.1f" % [tag, btn.text, r.position.x, r.end.x, vr.size.x])
		_ok(r.end.y <= vr.size.y + eps,
			"%s: 按钮[%s] 底部溢出 y=%.1f / 视口高 %.1f" % [tag, btn.text, r.end.y, vr.size.y])
		_ok(r.size.x > 4.0 and r.size.y > 4.0,
			"%s: 按钮[%s] 尺寸异常 %s" % [tag, btn.text, str(r.size)])
	_ok(n_btn > 0, "%s: 应有可见按钮" % tag)


func _check_modal_layout(tag: String, inset: float) -> void:
	var vr := get_viewport().get_visible_rect()
	var eps := 1.0
	var bs := _modal_buttons()
	_ok(bs.size() > 0, "%s: 弹窗应有按钮" % tag)
	for b in bs:
		var btn: Button = b
		var r := btn.get_global_rect()
		_ok(r.position.y >= inset - eps, "%s: 弹窗按钮[%s] 顶部 %.1f 被安全区 %.1f 遮挡" % [tag, btn.text, r.position.y, inset])
		_ok(r.end.y <= vr.size.y + eps, "%s: 弹窗按钮[%s] 底部溢出 %.1f / %.1f" % [tag, btn.text, r.end.y, vr.size.y])
		_ok(r.position.x >= -eps and r.end.x <= vr.size.x + eps, "%s: 弹窗按钮[%s] 水平溢出 %.1f..%.1f / %.1f" % [tag, btn.text, r.position.x, r.end.x, vr.size.x])


# ---------------- 牌局等待 / 驱动 ----------------
func _human_turn() -> bool:
	if not Game.has_game() or app._screen != "table":
		return false
	if bool(Game.S.get("locked", true)) or bool(Game.S.get("over", false)):
		return false
	if app._modal_root != null:
		return false
	return int(Game.S["turn"]) == 0 and not bool(Game.S["players"][0]["out"]) and not bool(Game.S["players"][0]["folded"])


func _wait_until(pred: Callable, timeout: float = 8.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(timeout * 1000.0):
		if pred.call():
			return true
		await get_tree().process_frame
	return false


func _wait_human_or_modal(timeout: float = 10.0) -> String:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(timeout * 1000.0):
		if app._modal_root != null and is_instance_valid(app._modal_root):
			return "modal"
		if _human_turn():
			return "human"
		await get_tree().process_frame
	return ""


func _play_to_end(timeout: float = 60.0) -> Dictionary:
	# 固定策略：有跟注点跟注，否则梭哈；弹窗点第一个主按钮
	var t0 := Time.get_ticks_msec()
	var saw_showdown := false
	var saw_end := false
	var saw_end_title := ""
	var steps := 0
	while Time.get_ticks_msec() - t0 < int(timeout * 1000.0) and steps < 500:
		steps += 1
		if app._modal_root != null and is_instance_valid(app._modal_root):
			var title := _modal_title()
			if title == "摊牌":
				saw_showdown = true
				if not await _click_btn("下一回合", false):
					await _click_btn("看最终结果", false)
				await _frames(2)
				continue
			if title == "本局胜利" or title == "本局落败":
				saw_end = true
				saw_end_title = title
				break
			break
		if _human_turn():
			var cb := _find_btn("跟注", false)
			if cb != null:
				await _click_control(cb)
			else:
				var ab := _find_btn("梭哈", false)
				if ab != null:
					await _click_control(ab)
			await _frames(2)
			continue
		await get_tree().process_frame
	return {"saw_showdown": saw_showdown, "saw_end": saw_end, "title": saw_end_title, "steps": steps}


# ---------------- 竖屏满时间轴 / 多对手防出界回归 ----------------
func _all_of_type(node: Node, want: String, out: Array) -> void:
	for c in node.get_children():
		if want == "card" and c is CardView and c.is_visible_in_tree():
			out.append(c)
		elif want == "panel" and c is PanelContainer and c.is_visible_in_tree():
			out.append(c)
		_all_of_type(c, want, out)


func _check_panels_fit(tag: String) -> void:
	var vr := get_viewport().get_visible_rect()
	var eps := 1.5
	for kind in ["panel", "card"]:
		var arr: Array = []
		_all_of_type(app._content, kind, arr)
		for n in arr:
			var ctrl: Control = n
			if _in_scroll(ctrl):
				continue
			var r := ctrl.get_global_rect()
			_ok(r.position.x >= -eps and r.end.x <= vr.size.x + eps,
				"%s: %s 水平出界 x=%.1f..%.1f / %.1f" % [tag, kind, r.position.x, r.end.x, vr.size.x])
			_ok(r.position.y >= -eps and r.end.y <= vr.size.y + eps,
				"%s: %s 垂直出界 y=%.1f..%.1f / %.1f" % [tag, kind, r.position.y, r.end.y, vr.size.y])


func _opp_scroll_container() -> ScrollContainer:
	var arr: Array = []
	_collect_type(app._content, arr)
	for n in arr:
		var sc: ScrollContainer = n
		if sc.drag_horizontal and not sc.drag_vertical and sc.horizontal_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED:
			return sc
	return null


func _collect_type(node: Node, out: Array) -> void:
	for c in node.get_children():
		if c is ScrollContainer:
			out.append(c)
		_collect_type(c, out)


func _test_portrait_late_round() -> void:
	if app._screen != "menu":
		app._go_menu()
		await _frames(2)
	app.debug_set_viewport(Vector2(411, 800), 0.0)
	OS.set_environment("EVOLSOLA_TOP_INSET", "86")
	await _frames(2)
	for count in [4, 5]:
		app._selected_mode = 2
		app._player_count = count
		app._render()
		await _frames(2)
		await _click_btn("进 入")
		await _wait_human_or_modal(8.0)
		if app._modal_root != null:
			app._close_modal(false)
			await _frames(2)
		# 构造第 4 回合、过去满 2 张牌的最宽时间轴
		var c1 = Game.S["players"][1]["open"]
		var c2 = Game.S["players"][mini(2, Game.S["players"].size() - 1)]["open"]
		Game.S["community"]["past"] = [c1, c2]
		Game.S["round"] = 4
		app._render()
		await _frames(4)
		var vr := get_viewport().get_visible_rect()
		_check_layout("竖屏 进阶%d人 第4回合" % count, 86.0)
		_check_panels_fit("竖屏 进阶%d人 第4回合" % count)
		# 对手横滑容器本身必须在屏幕内
		var osc := _opp_scroll_container()
		_ok(osc != null, "存在对手横滑区")
		if osc != null:
			_ok(osc.get_global_rect().end.x <= vr.size.x + 1.5,
				"对手横滑区右缘 %.1f 应在屏内 %.1f" % [osc.get_global_rect().end.x, vr.size.x])
			if count == 4:
				var row: Control = osc.get_child(0)
				_ok(row.size.x <= osc.size.x + 1.5,
					"3 个对手应一屏放下、无需横滑 (row %.1f vs view %.1f)" % [row.size.x, osc.size.x])
		# 展开算分明细再测一次
		var tog := _find_btn("算分明细", false)
		if tog != null:
			await _click_control(tog)
			await _frames(3)
			_check_panels_fit("竖屏 进阶%d人 展开明细" % count)
		app._go_menu()
		await _frames(2)
	OS.set_environment("EVOLSOLA_TOP_INSET", "0")
	OS.set_environment("EVOLSOLA_CSS_SIZE", "1280x800")
	app.debug_set_viewport(Vector2(1280, 800), 0.0)
	await _frames(3)


# ---------------- 主流程 ----------------
func _ready() -> void:
	Data.load_all()
	OS.set_environment("EVOLSOLA_AI_SPEED", "0.02")
	OS.set_environment("EVOLSOLA_CSS_SIZE", "1280x800")
	OS.set_environment("EVOLSOLA_TOP_INSET", "0")
	Data.CFG["music"] = 0
	Data.CFG["last_mode"] = 1
	Game.S = {}

	app = load("res://scenes/Main.tscn").instantiate()
	add_child(app)
	await _frames(3)
	await _wait(0.1)

	await _test_menu_desktop()
	await _test_table_desktop()
	await _test_rogue_desktop()
	await _test_responsive()
	await _test_rogue_responsive()
	await _test_portrait_late_round()

	if errors.is_empty():
		print("UI SMOKE TEST PASS: checks=", checks)
	else:
		print("UI SMOKE TEST FAILED: checks=", checks, " errors=", errors.size())
		for e in errors:
			print("  - ", e)
	await _wait(0.25)
	get_tree().quit(0 if errors.is_empty() else 1)


func _test_menu_desktop() -> void:
	_ok(app._screen == "menu", "boot: 停在菜单")
	_ok(not Game.has_game(), "boot: 没有进行中的对局")
	_ok(app._logical == Vector2(1280, 800), "桌面逻辑分辨率 1280×800 (got %s)" % str(app._logical))
	_ok(app._compact == false, "桌面不是紧凑模式")
	_ok(app._top_inset == 0.0, "桌面无宿主悬浮框 → 安全区 0")
	_ok(_has_btn("进 入") and _has_btn("规则") and _has_btn("更多", false), "菜单：进入 / 规则 / 更多 按钮")
	_ok(not _has_btn("故事") and not _has_btn("战报"), "菜单：低频入口默认折叠")
	_ok(_has_btn("2") and _has_btn("3") and _has_btn("4") and _has_btn("5"), "菜单：人数 2–5 按钮")
	_ok(_find_label("经典 · 朔望月") != null and _find_label("进阶 · 朔望月") != null and _find_label("无尽 · 衍时纪") != null, "菜单：三张模式卡")
	_check_layout("menu desktop", 0.0)

	# 规则弹窗
	await _click_btn("规则")
	await _frames(2)
	_ok(_modal_title() == "玩法规则", "菜单规则弹窗标题 (got %s)" % _modal_title())
	_check_modal_layout("menu rules", 0.0)
	await _click_btn("知道了")
	await _frames(2)
	_ok(app._modal_root == null, "规则弹窗关闭")

	# 故事弹窗：更多 → 故事，下一页 / 跳过
	await _click_btn("更多", false)
	await _frames(2)
	_ok(_has_btn("故事") and _has_btn("成就") and _has_btn("战报"), "更多 展开：故事 / 成就 / 战报")
	await _click_btn("故事")
	await _frames(2)
	_ok(_modal_title() == "朔望月 · 缘起", "故事弹窗标题 (got %s)" % _modal_title())
	_check_modal_layout("menu story", 0.0)
	await _click_btn("下一页")
	await _frames(2)
	_ok(_find_label_part("2 / 4") != null, "故事翻到 2/4")
	await _click_btn("跳过")
	await _frames(2)
	_ok(app._modal_root == null, "故事弹窗关闭")

	# 音乐循环
	var m0 := int(Data.CFG.get("music", 0))
	await _click_btn("音乐：", false)
	await _frames(2)
	_ok(int(Data.CFG.get("music", 0)) == (m0 + 1) % 3, "音乐按钮切换 ( %d -> %d )" % [m0, int(Data.CFG.get("music", 0))])
	_ok(_find_btn("音乐：" + app.MUSIC_NAMES[(m0 + 1) % 3], false) != null, "音乐按钮文字随状态变化")
	Data.CFG["music"] = 0

	# 选模式 / 人数
	await _click_mode_card("进阶 · 朔望月")
	await _frames(2)
	_ok(app._selected_mode == 2, "点击模式卡 → 选中进阶")
	await _click_btn("2")
	await _frames(2)
	_ok(app._player_count == 2, "点击人数 2")
	_check_layout("menu desktop after pick", 0.0)


func _test_table_desktop() -> void:
	await _click_btn("进 入")
	await _frames(3)
	_ok(app._screen == "table", "进入 → 牌桌")
	_ok(Game.has_game() and int(Game.S["modeId"]) == 2, "对局已开始（进阶模式）")
	_ok(Game.S["players"].size() == 2, "2 人对局")

	var st := await _wait_human_or_modal(8.0)
	_ok(st != "", "等到人类决策点或摊牌弹窗 (got %s)" % st)
	_check_layout("table desktop", 0.0)

	if st == "human":
		_ok(_find_btn("跟注", false) != null, "行动栏有跟注按钮")
		_ok(_find_btn("弃牌", false) != null, "行动栏有弃牌按钮")
		_ok(_find_btn("加注", false) != null, "行动栏有加注按钮")
		_ok(_find_btn("梭哈", false) != null, "行动栏有梭哈按钮")
		# 算分明细展开 / 收起
		var tog := _find_btn("算分明细", false)
		_ok(tog != null, "有算分明细按钮")
		if tog != null:
			_ok(tog.text.ends_with("展开"), "算分明细初始为展开 (got %s)" % tog.text)
			await _click_control(tog)
			await _frames(2)
			var tog2 := _find_btn("算分明细", false)
			_ok(tog2 != null and tog2.text.ends_with("收起"), "点击后变为收起")
			await _click_control(tog2)
			await _frames(2)
		# 手段弹窗（取消）
		await _click_btn("手段", false)
		await _frames(2)
		_ok(_modal_title() == "手段", "手段弹窗 (got %s)" % _modal_title())
		_check_modal_layout("table tools", 0.0)
		await _click_btn("取消")
		await _frames(2)
		_ok(app._modal_root == null, "手段弹窗取消")
		_check_layout("table desktop after modal", 0.0)

	# 顶栏弹窗：规则 / 牌库 / 记录
	await _click_btn("规则")
	await _frames(2)
	_ok(_modal_title() == "玩法规则", "牌桌规则弹窗")
	_check_modal_layout("table rules", 0.0)
	await _click_btn("知道了")
	await _frames(2)
	await _click_btn("牌库")
	await _frames(2)
	_ok(_modal_title() == "牌库（36 张）", "牌库弹窗 (got %s)" % _modal_title())
	_check_modal_layout("table deck", 0.0)
	await _click_btn("关闭")
	await _frames(2)
	await _click_btn("记录")
	await _frames(2)
	_ok(_modal_title() == "牌局记录", "记录弹窗 (got %s)" % _modal_title())
	_check_modal_layout("table history", 0.0)
	await _click_btn("关闭")
	await _frames(2)
	_ok(app._modal_root == null, "记录弹窗关闭")

	# 打完整局
	var res := await _play_to_end(60.0)
	_ok(res["saw_showdown"], "整局中至少出现过一次摊牌弹窗")
	_ok(res["saw_end"] and Game.is_over(), "走到终局结算 (title=%s, over=%s, steps=%d)" % [str(res["title"]), str(Game.is_over()), int(res["steps"])])
	_ok(str(res["title"]) == ("本局胜利" if bool(Game.S.get("won", false)) else "本局落败"), "终局标题与胜负一致")
	_check_layout("end modal", 0.0)
	_check_modal_layout("end modal", 0.0)

	# 再来一局
	await _click_btn("再来一局")
	await _frames(3)
	_ok(Game.has_game() and not Game.is_over() and int(Game.S["round"]) == 1, "再来一局：新开一局第 1 回合")
	_ok(app._screen == "table", "再来一局仍在牌桌")
	await _wait_human_or_modal(8.0)
	_check_layout("table desktop round 2", 0.0)

	# 退出
	await _click_btn("退出")
	await _frames(3)
	_ok(app._screen == "menu" and not Game.has_game(), "退出 → 回到菜单并清空对局")
	_check_layout("menu desktop after exit", 0.0)


func _test_responsive() -> void:
	var cases := [
		{"name": "手机竖屏", "css": Vector2(400, 800), "compact": true, "base": Vector2(400, 800)},
		{"name": "手机横屏", "css": Vector2(760, 360), "compact": true, "base": Vector2(760, 360)},
		{"name": "平板竖屏", "css": Vector2(768, 1024), "compact": true, "base": Vector2(760, 1080)},
		{"name": "桌面宽屏", "css": Vector2(1280, 800), "compact": false, "base": Vector2(1280, 800)},
	]
	for c in cases:
		var css: Vector2 = c["css"]
		var nm: String = c["name"]
		OS.set_environment("EVOLSOLA_TOP_INSET", "48")
		app.debug_set_viewport(css, 48.0)
		await _frames(3)
		await _wait(0.05)
		var vr := get_viewport().get_visible_rect()
		_ok(app._compact == bool(c["compact"]), "%s: compact=%s (got %s)" % [nm, str(c["compact"]), str(app._compact)])
		_ok(Vector2(app._base_size) == c["base"], "%s: 基准分辨率 %s (got %s)" % [nm, str(c["base"]), str(app._base_size)])
		_ok(app._logical.x >= css.x - 1.0 and app._logical.y >= css.y - 1.0, "%s: 逻辑分辨率 %s 应覆盖 CSS %s" % [nm, str(app._logical), str(css)])
		_ok(absf(app._logical.x - vr.size.x) < 2.0 and absf(app._logical.y - vr.size.y) < 2.0,
			"%s: 逻辑尺寸 %s 与视口 %s 一致" % [nm, str(app._logical), str(vr.size)])
		_ok(absf(app._top_inset - 48.0) < 0.01, "%s: 安全区 48 生效 (got %.2f)" % [nm, app._top_inset])
		_ok(app._margin.get_theme_constant("margin_top") >= 48, "%s: 内容顶边距 %.1f >= 48" % [nm, float(app._margin.get_theme_constant("margin_top"))])
		_ok(app._screen == "menu", "%s: 回到菜单" % nm)
		_check_layout(nm + " 菜单", 48.0)

		# 进入牌桌
		app._selected_mode = 2
		app._player_count = 2
		app._render()
		await _frames(2)
		await _click_btn("进 入")
		await _frames(3)
		var st := await _wait_human_or_modal(8.0)
		_ok(st != "", "%s: 牌桌到达决策点 (got %s)" % [nm, st])
		_check_layout(nm + " 牌桌", 48.0)
		if st == "human":
			_ok(_find_btn("跟注", false) != null and _find_btn("弃牌", false) != null, "%s: 行动按钮可见" % nm)
		if nm == "手机横屏" and st != "":
			var sc := _find_drag_scroll(app._content)
			_ok(sc != null and sc.drag_vertical and not sc.drag_horizontal, "%s: 牌桌存在纵向拖动滚动区" % nm)
			if sc != null:
				var before := sc.scroll_vertical
				var gr := sc.get_global_rect()
				await _drag(gr.get_center() + Vector2(0, 30), gr.get_center() - Vector2(0, 70))
				await _frames(2)
				_ok(sc.scroll_vertical > before, "%s: 拖动后纵向滚动生效 (%d -> %d)" % [nm, before, sc.scroll_vertical])
				_check_layout(nm + " 牌桌(滚动后)", 48.0)
		# 弹窗也要避开安全区
		await _click_btn("规则")
		await _frames(2)
		_ok(_modal_title() == "玩法规则", "%s: 规则弹窗" % nm)
		_check_modal_layout(nm + " 规则弹窗", 48.0)
		await _click_btn("知道了")
		await _frames(2)
		# 退出
		await _click_btn("退出")
		await _frames(3)
		_ok(app._screen == "menu", "%s: 退出回菜单" % nm)
		OS.set_environment("EVOLSOLA_TOP_INSET", "0")
		OS.set_environment("EVOLSOLA_CSS_SIZE", "1280x800")


# ---------------- 衍时纪（往返 + 流程） ----------------
func _rogue_cards() -> Array:
	var out: Array = []
	for c in app._content.find_children("*", "", true, false):
		if c is CardView and (c as CardView).is_visible_in_tree() and c.get_parent() is PanelContainer:
			out.append(c.get_parent())
	return out


func _test_rogue_desktop() -> void:
	_ok(app._screen == "menu", "rogue 前置：停在菜单")
	await _click_mode_card("无尽 · 衍时纪")
	await _frames(2)
	_ok(app._selected_mode == 3, "点击无尽模式卡 → 选中 (got %d)" % app._selected_mode)
	_check_layout("menu 选中无尽", 0.0)
	await _click_btn("进 入")
	await _frames(3)
	_ok(app._screen == "rogue" and Rogue.has_run(), "进入衍时纪")
	_ok(str(Rogue.pending.get("kind", "")) == "blind_select", "开局停在关卡选择 (got %s)" % str(Rogue.pending.get("kind", "")))
	_ok(_modal_title().begins_with("第 1 大轮"), "关卡选择弹窗标题 (got %s)" % _modal_title())
	_check_modal_layout("rogue 关卡选择", 0.0)

	await _click_btn("开始这一关")
	await _frames(3)
	_ok(app._modal_root == null and not Rogue.B.is_empty(), "开始这一关 → 无弹窗、进入牌局")
	_ok((Rogue.B["hand"] as Array).size() == 8, "开局手牌 8 张 (got %d)" % (Rogue.B["hand"] as Array).size())
	var cards := _rogue_cards()
	_ok(cards.size() == 8, "衍时纪牌面控件 8 张 (got %d)" % cards.size())
	_check_layout("rogue 桌面", 0.0)

	# 选牌 → 预览 → 打出
	var pb := _find_btn("打 出", false, false)
	_ok(pb != null and pb.disabled, "未选牌时「打出」禁用")
	await _click_control(cards[0])
	await _frames(2)
	_ok((Rogue.B["sel"] as Array).size() == 1, "点牌 → 选中 1 张")
	_ok(_find_label_part("底分") != null, "预览出现「底分 × 倍率」")
	pb = _find_btn("打 出", false)
	_ok(pb != null and not pb.disabled, "选牌后「打出」可点")
	await _click_control(pb)
	await _frames(3)
	_ok(int(Rogue.B["playsLeft"]) == 3, "打出后剩余出牌 3 (got %d)" % int(Rogue.B["playsLeft"]))
	_ok(int(Rogue.B["score"]) > 0, "打出后本关得分 > 0 (got %d)" % int(Rogue.B["score"]))
	_ok(Rogue.B["last_res"] != null, "结算结果已记录")

	# 弃牌
	cards = _rogue_cards()
	await _click_control(cards[0])
	cards = _rogue_cards()
	await _click_control(cards[1])
	await _frames(2)
	_ok((Rogue.B["sel"] as Array).size() == 2, "选中 2 张准备弃牌 (got %d)" % (Rogue.B["sel"] as Array).size())
	await _click_btn("弃 牌", false)
	await _frames(3)
	_ok(int(Rogue.B["discardsLeft"]) == 2, "弃牌后剩余弃牌 2 (got %d)" % int(Rogue.B["discardsLeft"]))
	_ok((Rogue.B["hand"] as Array).size() == 8, "弃牌后补满 8 张 (got %d)" % (Rogue.B["hand"] as Array).size())

	# 手牌 / 规则 / 战报 弹窗
	await _click_btn("手牌")
	await _frames(2)
	_ok(_modal_title() == "手牌 · 牌堆", "手牌弹窗 (got %s)" % _modal_title())
	_check_modal_layout("rogue 手牌", 0.0)
	await _click_btn("知道了")
	await _frames(2)
	await _click_btn("规则")
	await _frames(2)
	_ok(_modal_title() == "无尽 · 衍时纪 · 玩法规则", "衍时纪规则弹窗 (got %s)" % _modal_title())
	_check_modal_layout("rogue 规则", 0.0)
	await _click_btn("知道了")
	await _frames(2)
	await _click_btn("战报")
	await _frames(2)
	_ok(_modal_title() == "战报 · 复盘", "战报弹窗 (got %s)" % _modal_title())
	await _click_btn("关闭")
	await _frames(2)

	# 打到过关 → 过关结算 → 商店 → 买令牌 → 下一关
	Rogue.B["score"] = int(Rogue.B["target"]) - 1
	app._render()
	await _frames(2)
	cards = _rogue_cards()
	await _click_control(cards[0])
	await _frames(2)
	await _click_btn("打 出", false)
	await _frames(3)
	_ok(str(Rogue.pending.get("kind", "")) == "clear_result", "达到目标分 → 过关结算 (got %s)" % str(Rogue.pending.get("kind", "")))
	_ok(_modal_title().contains("通过"), "过关弹窗标题 (got %s)" % _modal_title())
	_check_modal_layout("rogue 过关", 0.0)
	await _click_btn("进入商店")
	await _frames(3)
	_ok(str(Rogue.pending.get("kind", "")) == "shop", "进入商店 (got %s)" % str(Rogue.pending.get("kind", "")))
	_ok(_modal_title().begins_with("商店 · 第 1 大轮"), "商店弹窗标题 (got %s)" % _modal_title())
	_check_modal_layout("rogue 商店", 0.0)
	_ok(_find_label_part("节令牌") != null and _find_label_part("符箓") != null and _find_label_part("优惠券") != null, "商店四类货架")
	Rogue.R["coins"] = 200
	app._render()
	await _frames(3)
	var buy_ok := Rogue.buy_joker(0)
	app._render()
	await _frames(2)
	_ok(buy_ok and (Rogue.R["jokers"] as Array).size() == 1, "商店买到节令牌")
	_ok(Rogue.SHOP["jokers"][0] == null, "买走后该货位显示已售出")
	await _click_btn("下一关")
	await _frames(3)
	_ok(str(Rogue.pending.get("kind", "")) == "blind_select", "离开商店 → 下一关选择 (got %s)" % str(Rogue.pending.get("kind", "")))
	_ok(_modal_title() == "第 1 大轮 · 大关", "下一关是「第 1 大轮 · 大关」 (got %s)" % _modal_title())

	# 跳过 → 符箓二选一
	await _click_btn("跳过", false)
	await _frames(3)
	_ok(str(Rogue.pending.get("kind", "")) == "skip_reward", "跳过 → 符箓奖励 (got %s)" % str(Rogue.pending.get("kind", "")))
	_check_modal_layout("rogue 跳过奖励", 0.0)
	await _click_btn("用掉它")
	await _frames(3)
	_ok(Rogue.pending.is_empty() and int(Rogue.B["blind"]) == 2, "用掉符箓后进入劫 (blind=%d)" % int(Rogue.B["blind"]))
	_ok(_find_label_part("劫 ·") != null, "HUD 显示劫的限制")

	# 失败 → 结算面板 → 战报 / 导出 → 返回菜单
	Rogue.fail()
	app._render()
	await _frames(3)
	_ok(str(Rogue.pending.get("kind", "")) == "end", "失败 → 结算面板")
	_ok(_modal_title().begins_with("止步"), "结算标题 (got %s)" % _modal_title())
	_check_modal_layout("rogue 结算", 0.0)
	await _frames(4)
	await _click_btn("战报 · 复盘")
	await _frames(3)
	_ok(_modal_title().begins_with("战报 · "), "从结算打开战报 (got %s)" % _modal_title())
	_ok(_find_label_part("第 1 /") != null or _find_label_part("步") != null, "复盘显示步骤")
	await _click_btn("导出 Markdown")
	await _frames(2)
	await _click_btn("返回列表")
	await _frames(3)
	_ok(_modal_title() == "战报 · 复盘", "返回战报列表")
	await _click_btn("关闭")
	await _frames(2)
	await _click_btn("退出")
	await _frames(3)
	_ok(app._screen == "menu", "衍时纪退出 → 菜单")
	_ok(Ach.is_unlocked("rogue_first"), "首次进入衍时纪解锁「初入轮回」")

	# 每日挑战入口
	await _click_btn("每日挑战")
	await _frames(3)
	_ok(_modal_title() == "每日挑战 · 衍时纪", "每日挑战弹窗 (got %s)" % _modal_title())
	_check_modal_layout("每日挑战", 0.0)
	if _has_btn("关闭"):
		await _click_btn("关闭")
	else:
		await _click_btn("取消")
	await _frames(2)


func _test_rogue_responsive() -> void:
	for c in [{"name": "手机竖屏", "css": Vector2(400, 800)}, {"name": "手机横屏", "css": Vector2(760, 360)}]:
		var css: Vector2 = c["css"]
		var nm: String = c["name"]
		OS.set_environment("EVOLSOLA_TOP_INSET", "48")
		app.debug_set_viewport(css, 48.0)
		await _frames(3)
		app._enter_rogue(false)
		await _frames(3)
		_ok(app._screen == "rogue", "%s: 进入衍时纪" % nm)
		_ok(_modal_title().begins_with("第 1 大轮"), "%s: 关卡选择弹窗 (got %s)" % [nm, _modal_title()])
		_check_modal_layout(nm + " 衍时纪关卡选择", 48.0)
		await _click_btn("开始这一关")
		await _frames(3)
		_check_layout(nm + " 衍时纪牌桌", 48.0)
		_ok(_find_btn("打 出", false, false) != null and _find_btn("弃 牌", false, false) != null, "%s: 衍时纪行动按钮可见" % nm)
		if nm == "手机横屏":
			var sc := _find_drag_scroll(app._content)
			_ok(sc != null and sc.drag_vertical, "手机横屏: 衍时纪存在纵向拖动滚动区")
		app._on_rogue_quit()
		await _frames(3)
		_ok(app._screen == "menu", "%s: 退出衍时纪回菜单" % nm)
	OS.set_environment("EVOLSOLA_TOP_INSET", "0")
	OS.set_environment("EVOLSOLA_CSS_SIZE", "1280x800")
