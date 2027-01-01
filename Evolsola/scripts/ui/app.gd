extends Control
## Evolsola 主控：菜单 / 牌桌 / 弹窗 / 响应式布局 / 顶部安全区。
## 逻辑分辨率随窗口形态切换（桌面 1280×800、手机横屏 760×360、手机竖屏 400×800），
## 顶部安全区按 CSS 像素定义再换算成逻辑像素，保证宿主悬浮框不遮挡任何按钮。

const TOP_SAFE_CSS := 84.0
const SHARE_BASE := "https://www.bilibili.com/toy/yanshiji-shuowang/index.html"

const C_PAPER := Color("#f5efe2")
const C_PAPER2 := Color("#fffdf7")
const C_CARD := Color("#fffefa")
const C_LINE := Color("#ded3b8")
const C_LINE2 := Color("#c8ba99")
const C_INK := Color("#2f2a21")
const C_INK2 := Color("#584f3f")
const C_DIM := Color("#8b8272")
const C_GOLD := Color("#a8842c")
const C_GOLD2 := Color("#8a6a1c")
const C_GOLD_SOFT := Color("#f3e9cf")
const C_GOOD := Color("#2c8145")
const C_BAD := Color("#bd3d2b")

const MUSIC_TRACKS := [
	"res://assets/audio/shuowang-moonrise-loop.mp3",
	"res://assets/audio/shuowang-ascent-loop.mp3"
]
const MUSIC_NAMES := ["", "月升", "登临"]
## 字体子集里没有彩色 emoji / 几何符号（Noto Sans SC 不含），显示前统一剔除，避免出现豆腐块。
const EMOJI_STRIP := ["🌙", "🌕", "🌗", "⚖", "💀", "📜", "💭", "👁", "🏁", "▸", "▾"]

var _top_inset := 0.0          # 逻辑像素
var _bottom_inset := 0.0       # 逻辑像素（App 沉浸态底部安全区）
var _css_scale := 1.0
var _logical := Vector2(1280, 800)
var _base_size := Vector2i(1280, 800)
var _compact := false
var _fscale := 1.0
var _resizing := false
var _ai_speed := 1.0

var _root_layer: Control
var _content: VBoxContainer
var _margin: MarginContainer
var _bg: ColorRect
var _modal_root: Control = null

var _screen := "menu"
var _selected_mode := 1
var _player_count := 3
var _ro_open := false
var _menu_more := false
var _table_more := false
var _rogue_more := false
var _modal_more_open := false
var _table_gen := 0
var _comic_idx := 0
var _music_players: Array = []
var _toast_label: Label = null
var _toast_until := 0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_selected_mode = int(Data.CFG.get("last_mode", 1))
	var sp_env := OS.get_environment("EVOLSOLA_AI_SPEED")
	if sp_env != "":
		_ai_speed = clampf(float(sp_env), 0.001, 4.0)
	_setup_music()
	_apply_responsive_mode()
	_top_inset = _compute_top_inset()
	_bottom_inset = _compute_bottom_inset()
	if not get_window().size_changed.is_connected(_on_window_resized):
		get_window().size_changed.connect(_on_window_resized)
	if OS.has_feature("web"):
		var it := Timer.new()
		it.wait_time = 0.5
		it.autostart = true
		it.timeout.connect(_poll_insets)
		add_child(it)
	_build_root()
	_render()


# ============================================================
# 视口 / 响应式 / 安全区
# ============================================================
func _window_css_size() -> Vector2:
	var env := OS.get_environment("EVOLSOLA_CSS_SIZE")
	if env != "":
		var ps := env.to_lower().split("x")
		if ps.size() == 2:
			return Vector2(float(ps[0]), float(ps[1]))
	if OS.has_feature("web"):
		var js: Variant = Engine.get_singleton("JavaScriptBridge")
		if js != null:
			# 容器适配层（tools/web_adapter.js）会把 App 可见区收敛为 __EVOL_CSS()
			var cs: Variant = js.eval("(function(){try{var c=window.__EVOL_CSS&&window.__EVOL_CSS();return c?(c[0]+'x'+c[1]):'';}catch(e){return '';}})()", true)
			if cs != null:
				var ps := str(cs).split("x")
				if ps.size() == 2 and float(ps[0]) > 0.0 and float(ps[1]) > 0.0:
					return Vector2(float(ps[0]), float(ps[1]))
			var w: Variant = js.eval("window.innerWidth", true)
			var h: Variant = js.eval("window.innerHeight", true)
			if w != null and h != null and float(w) > 0.0 and float(h) > 0.0:
				return Vector2(float(w), float(h))
	var ws := Vector2(get_window().size)
	if ws.x <= 0.0 or ws.y <= 0.0 or (DisplayServer.get_name() == "headless" and ws == Vector2(64, 64)):
		return Vector2(
			float(ProjectSettings.get_setting("display/window/size/viewport_width", 1280)),
			float(ProjectSettings.get_setting("display/window/size/viewport_height", 800)))
	return ws


func _pick_base(css: Vector2) -> Dictionary:
	if css.x <= 0.0 or css.y <= 0.0:
		return {"size": Vector2i(1280, 800), "compact": false}
	if css.y >= css.x:
		if css.x >= 560.0:
			return {"size": Vector2i(760, 1080), "compact": true}
		return {"size": Vector2i(400, 800), "compact": true}
	if css.x >= 900.0:
		return {"size": Vector2i(1280, 800), "compact": false}
	return {"size": Vector2i(760, 360), "compact": true}


func _apply_responsive_mode() -> void:
	var css := _window_css_size()
	var pick := _pick_base(css)
	var sz: Vector2i = pick["size"]
	var win := get_window()
	if win.content_scale_size != sz:
		win.content_scale_size = sz
	_base_size = sz
	_compact = bool(pick["compact"])
	var aspect := css.x / maxf(1.0, css.y)
	var base_aspect := float(sz.x) / float(sz.y)
	if aspect >= base_aspect:
		_logical = Vector2(float(sz.y) * aspect, float(sz.y))
	else:
		_logical = Vector2(float(sz.x), float(sz.x) / maxf(0.01, aspect))
	_css_scale = css.x / maxf(1.0, _logical.x)
	if _compact:
		_fscale = clampf(14.0 / (13.0 * maxf(0.05, _css_scale)), 1.0, 1.24)
	else:
		_fscale = 1.0


func _fs(size: float) -> int:
	return int(round(size * _fscale))


func _top_inset_l() -> float:
	return _top_inset


func _compute_top_inset() -> float:
	var env := OS.get_environment("EVOLSOLA_TOP_INSET")
	if env != "":
		return maxf(0.0, float(env))
	if OS.has_feature("web"):
		var js: Variant = Engine.get_singleton("JavaScriptBridge")
		if js != null:
			var custom: Variant = js.eval("(function(){try{var v=new URLSearchParams(location.search).get('top_inset');return v===null?-1:parseInt(v,10);}catch(e){return -1;}})()", true)
			if custom != null and float(custom) >= 0.0:
				return clampf(float(custom), 0.0, 300.0)
			var css := _window_css_size()
			var csw := css.x
			# B站 App 容器（web_adapter.js 已拿到容器状态）：竖屏非沉浸态 safeArea.top 常为 0，
			# 但原生状态栏 + 悬浮胶囊仍盖在 WebView 上（实测胶囊底约 81 CSS px），必须兜底下限。
			# 注意：JavaScriptBridge.eval 会把 JS 布尔 true/false 传成整数 1/0，不能直接 == true。
			var in_app_v: Variant = js.eval("window.__EVOL_APP===true", true)
			var imm_v: Variant = js.eval("window.__EVOL_IMMERSIVE===true", true)
			var in_app: bool = in_app_v != null and bool(in_app_v)
			var immersive: bool = imm_v != null and bool(imm_v)
			var satop: Variant = js.eval("(typeof window.__EVOL_SAFE_TOP==='number')?window.__EVOL_SAFE_TOP:-1", true)
			var sa_v := float(satop) if satop != null else -1.0
			if in_app and csw > 1.0 and _logical.x > 1.0:
				var top_css := 86.0
				if immersive:
					top_css = maxf(sa_v, 20.0)
				elif css.y >= css.x:
					top_css = maxf(sa_v, 86.0)
				else:
					top_css = maxf(sa_v, 36.0)
				return clampf(top_css * _logical.x / csw, 0.0, 300.0)
			if sa_v >= 36.0 and csw > 1.0 and _logical.x > 1.0:
				return clampf(sa_v * _logical.x / csw, 0.0, 300.0)
			var host_w: Variant = js.eval("(function(){try{var s=(location.hostname+location.pathname+location.search+String(document.referrer||'')).toLowerCase();var hit=window.self!==window.top||s.indexOf('bilibili')>=0||s.indexOf('/toy/')>=0||s.indexOf('taptap')>=0||s.indexOf('tap.io')>=0;return hit?(window.innerWidth||0):0;}catch(e){return 0;}})()", true)
			var css_w: float = float(host_w) if host_w != null else 0.0
			if css_w > 1.0 and _logical.x > 1.0:
				return TOP_SAFE_CSS * _logical.x / css_w
	return 0.0


func _poll_insets() -> void:
	if not is_inside_tree():
		return
	var nt := _compute_top_inset()
	var nb := _compute_bottom_inset()
	if absf(nt - _top_inset) > 0.5 or absf(nb - _bottom_inset) > 0.5:
		_top_inset = nt
		_bottom_inset = nb
		_apply_margins()


func _compute_bottom_inset() -> float:
	if not OS.has_feature("web"):
		return 0.0
	var js: Variant = Engine.get_singleton("JavaScriptBridge")
	if js == null:
		return 0.0
	var s: Variant = js.eval("(typeof window.__EVOL_SAFE_BOTTOM==='number')?window.__EVOL_SAFE_BOTTOM:-1", true)
	if s == null or float(s) < 0.0:
		return 0.0
	var csw := _window_css_size().x
	if csw <= 1.0 or _logical.x <= 1.0:
		return 0.0
	return clampf(float(s) * _logical.x / csw, 0.0, 300.0)


func _on_window_resized() -> void:
	if _resizing or not is_inside_tree():
		return
	_resizing = true
	await get_tree().process_frame
	_resizing = false
	if not is_inside_tree():
		return
	_apply_responsive_mode()
	_top_inset = _compute_top_inset()
	_bottom_inset = _compute_bottom_inset()
	_render()


func _is_portrait() -> bool:
	return _logical.y >= _logical.x


# ============================================================
# 音乐
# ============================================================
func _setup_music() -> void:
	for p in MUSIC_TRACKS:
		var pl := AudioStreamPlayer.new()
		var st: Variant = load(p)
		if st != null and st is AudioStreamMP3:
			(st as AudioStreamMP3).loop = true
		pl.stream = st
		pl.volume_db = -10.0
		add_child(pl)
		_music_players.append(pl)
	_music_apply()


func _music_apply() -> void:
	var st := int(Data.CFG.get("music", 0))
	for i in range(_music_players.size()):
		var pl: AudioStreamPlayer = _music_players[i]
		if st == i + 1:
			if not pl.playing:
				pl.play()
		else:
			if pl.playing:
				pl.stop()


func _music_label() -> String:
	var st := int(Data.CFG.get("music", 0))
	if st <= 0:
		return "音乐：关"
	return "音乐：" + MUSIC_NAMES[st]


func _on_music_cycle() -> void:
	Data.CFG["music"] = (int(Data.CFG.get("music", 0)) + 1) % 3
	Data.save_cfg()
	_music_apply()
	_render()


# ============================================================
# 通用控件
# ============================================================
func _em(text: String) -> String:
	var s := text
	for e in EMOJI_STRIP:
		s = s.replace(e, "")
	while s.contains("  "):
		s = s.replace("  ", " ")
	return s


func _sb(bg: Color, border: Color, bw: float = 1.5, radius: int = 10, pad_h: float = 10.0, pad_v: float = 6.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(int(ceil(bw)))
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	return sb


func _btn(text: String, cb: Callable, kind: String = "normal", fs: int = 14, min_h: int = 34) -> Button:
	var b := Button.new()
	b.text = _em(text)
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(0, min_h)
	b.add_theme_font_size_override("font_size", fs)
	var bg := C_PAPER2
	var bd := C_LINE2
	var tc := C_INK
	var bg_hover := Color("#fffaf0")
	var bg_press := C_GOLD_SOFT
	match kind:
		"primary":
			bg = Color("#b08a34"); bd = C_GOLD2; tc = Color.WHITE; bg_hover = Color("#c19a3e"); bg_press = Color("#9a7728")
		"ghost":
			bg = Color(1, 1, 1, 0.0); bd = C_LINE; tc = C_INK2; bg_hover = C_PAPER2; bg_press = C_GOLD_SOFT
		"danger":
			bg = Color("#fbeae5"); bd = Color("#d9a294"); tc = C_BAD; bg_hover = Color("#f8ded7"); bg_press = Color("#f3cfc6")
		"warn":
			bg = C_GOLD_SOFT; bd = Color("#d9b95f"); tc = C_GOLD2; bg_hover = Color("#f7efd9"); bg_press = Color("#efe2c2")
		"life":
			bg = Color("#f7d9d2"); bd = C_BAD; tc = C_BAD; bg_hover = Color("#f3c8be"); bg_press = Color("#eeb8ac")
		"on":
			bg = C_GOLD_SOFT; bd = C_GOLD; tc = C_GOLD2; bg_hover = C_GOLD_SOFT; bg_press = C_GOLD_SOFT
		_:
			pass
	b.add_theme_stylebox_override("normal", _sb(bg, bd, 1.5, 9, 12, 5))
	b.add_theme_stylebox_override("hover", _sb(bg_hover, C_GOLD, 1.5, 9, 12, 5))
	b.add_theme_stylebox_override("pressed", _sb(bg_press, C_GOLD, 1.5, 9, 12, 5))
	b.add_theme_stylebox_override("disabled", _sb(Color("#f0ece2"), C_LINE, 1.5, 9, 12, 5))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_color_override("font_color", tc)
	b.add_theme_color_override("font_hover_color", tc)
	b.add_theme_color_override("font_pressed_color", tc)
	b.add_theme_color_override("font_focus_color", tc)
	b.add_theme_color_override("font_disabled_color", C_DIM)
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


## 界面正文统一居中排版（换行时按容器宽度居中）
func _lab(text: String, fs: int, color: Color = C_INK, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = _em(text)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _lab_c(text: String, fs: int, color: Color = C_INK, wrap: bool = false) -> Label:
	return _lab(text, fs, color, wrap)


func _panel(bg: Color = C_PAPER2, border: Color = C_LINE, radius: int = 12, pad: float = 8.0, bw: float = 1.2) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(bg, border, bw, radius, pad, pad * 0.7))
	return p


func _chip(text: String, bg: Color = C_PAPER2, border: Color = C_LINE, color: Color = C_INK2) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(bg, border, 1.2, 10, 8, 3))
	var l := _lab(text, _fs(12), color)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	p.add_child(l)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


func _card(c: Variant, small: bool, badge: String = "", back: bool = false) -> CardView:
	var cv := CardView.new()
	var mode := int(Game.S["modeId"]) if Game.has_game() else 1
	cv.setup(c, mode, small, badge, back, _compact)
	return cv


func _card_sz(c: Variant, small: bool, badge: String, back: bool, sz: Vector2) -> CardView:
	var cv := CardView.new()
	var mode := int(Game.S["modeId"]) if Game.has_game() else 1
	cv.setup(c, mode, small, badge, back, _compact, sz)
	return cv


func _build_root() -> void:
	if _root_layer != null and is_instance_valid(_root_layer):
		_root_layer.queue_free()
	_bg = ColorRect.new()
	_bg.color = C_PAPER
	_bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	_root_layer = Control.new()
	_root_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root_layer)
	_margin = MarginContainer.new()
	_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_layer.add_child(_margin)
	_content = VBoxContainer.new()
	_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_margin.add_child(_content)


func _apply_margins() -> void:
	var side := 10 if _compact else 22
	_margin.add_theme_constant_override("margin_left", side)
	_margin.add_theme_constant_override("margin_right", side)
	_margin.add_theme_constant_override("margin_top", int(round(_top_inset_l() + (6.0 if _compact else 14.0))))
	_margin.add_theme_constant_override("margin_bottom", int(round(_bottom_inset + (6.0 if _compact else 14.0))))
	if OS.has_feature("web"):
		var js: Variant = Engine.get_singleton("JavaScriptBridge")
		if js != null:
			js.eval("window.__EVOL_INSETS=" + str([_top_inset, _bottom_inset, _margin.get_theme_constant("margin_top"), _margin.get_theme_constant("margin_bottom")]) + ";", true)


# ============================================================
# 渲染入口
# ============================================================
func _render() -> void:
	if _content == null:
		return
	_apply_margins()
	_clear(_content)
	if _screen == "rogue" and Rogue.has_run():
		_build_rogue()
	elif _screen == "table" and Game.has_game():
		_build_table()
	else:
		_screen = "menu"
		_build_menu()
	_drain_ach_toasts()


## 把刚落袋的成就（Rogue/Ach 写进 Ach.toasts）以一条 toast 报出来
func _drain_ach_toasts() -> void:
	if Ach.toasts.is_empty():
		return
	var names: Array = []
	while not Ach.toasts.is_empty():
		var t: Dictionary = Ach.toasts.pop_front()
		if t.has("name"):
			names.append(str(t["name"]))
	if names.size() > 0:
		_toast("解锁成就 · " + "、".join(names))


# ============================================================
# 菜单
# ============================================================
func _build_menu() -> void:
	var land: bool = _compact and not _is_portrait()
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", _fs(6 if land else (8 if _compact else 12)))
	_content.add_child(col)

	# 顶部工具条：只常驻「规则」，其余低频入口折进「更多」
	var top := HFlowContainer.new()
	top.alignment = FlowContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("h_separation", _fs(6))
	top.add_theme_constant_override("v_separation", _fs(4))
	var tb := _fs(13)
	var th := _fs(30)
	top.add_child(_btn("规则", _on_menu_rules, "normal", tb, th))
	top.add_child(_btn("收起" if _menu_more else "更多 ⋯", _toggle_menu_more, "ghost", tb, th))
	if _menu_more:
		top.add_child(_btn("故事", _on_menu_story, "normal", tb, th))
		top.add_child(_btn("成就", _on_menu_ach, "normal", tb, th))
		top.add_child(_btn("战报", _on_menu_reports, "normal", tb, th))
		top.add_child(_btn(_music_label(), _on_music_cycle, "normal", tb, th))
	col.add_child(top)

	# 紧凑横屏（手机横握）可用高度只有 ~300：主视觉 + 模式卡放进可上下拖动的滚动区，
	# 顶部工具条与底部「人数 + 进入」固定在视口内，永远不被挤出屏幕。
	var mid_box: Container = col
	if land:
		var mid_scroll := DragScroll.new()
		mid_scroll.drag_vertical = true
		mid_scroll.drag_horizontal = false
		mid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		mid_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		mid_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		col.add_child(mid_scroll)
		var mid_v := VBoxContainer.new()
		mid_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid_v.add_theme_constant_override("separation", _fs(6))
		mid_scroll.add_child(mid_v)
		mid_box = mid_v

	# 主视觉横幅（对应 HTML 版 .menu-head：月相夜景封面 + 金线内框 + 标题）
	var hero := HeroBanner.new()
	var hero_h := 240.0 if not _compact else (126.0 if _is_portrait() else 84.0)
	hero.setup(_fs(30 if not _compact else 22), _fs(12 if not _compact else 10), hero_h)
	mid_box.add_child(hero)

	# 模式卡片：竖屏纵向、横屏并排
	var cards_box: BoxContainer
	if _is_portrait():
		cards_box = VBoxContainer.new()
	else:
		cards_box = HBoxContainer.new()
	cards_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards_box.add_theme_constant_override("separation", _fs(8 if _compact else 14))
	for id in [1, 2, 3]:
		cards_box.add_child(_mode_card(id))
	mid_box.add_child(cards_box)

	# 弹性留白（滚动区里不需要）
	if not land:
		var spacer := Control.new()
		spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
		spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mid_box.add_child(spacer)

	# 底部：人数 + 进入
	var foot := HFlowContainer.new()
	foot.alignment = FlowContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("h_separation", _fs(8))
	foot.add_theme_constant_override("v_separation", _fs(6))
	if _selected_mode != 3:
		if _selected_mode != 4:
			var pc_lab := _lab("人数", _fs(13), C_INK2)
			pc_lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			foot.add_child(pc_lab)
			for n in [2, 3, 4, 5]:
				var b := _btn(str(n), _on_pick_count.bind(n), "on" if n == _player_count else "normal", _fs(13), _fs(32))
				b.custom_minimum_size.x = _fs(38)
				foot.add_child(b)
	foot.add_child(_btn("每日挑战", _on_menu_daily, "warn", _fs(14 if not _compact else 13), _fs(36 if _compact else 42)))
	var enter := _btn("进 入", _on_enter, "primary", _fs(16), _fs(42 if not _compact else 36))
	enter.custom_minimum_size.x = _fs(112)
	foot.add_child(enter)
	col.add_child(foot)


func _mode_card(id: int) -> Control:
	var M: Dictionary = Game.MODES[id]
	var sel := id == _selected_mode
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(Color("#fffbf0") if sel else C_PAPER2, C_GOLD if sel else C_LINE, 2.5 if sel else 1.4, 14, 12, 9))
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var nm := _lab_c(str(M["name"]), _fs(16 if not _compact else 14), C_INK)
	v.add_child(nm)
	v.add_child(_lab_c(str(M["sub"]), _fs(11), C_GOLD))
	v.add_child(_lab_c(str(M["desc"]), _fs(11), C_INK2, true))
	v.add_child(_lab_c(str(M["meta"]), _fs(10), C_DIM, true))
	p.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_on_pick_mode(id))
	return p


func _toggle_menu_more() -> void:
	_menu_more = not _menu_more
	_render()


func _toggle_table_more() -> void:
	_table_more = not _table_more
	_render()


func _toggle_rogue_more() -> void:
	_rogue_more = not _rogue_more
	_render()


func _on_pick_mode(id: int) -> void:
	if _selected_mode == id:
		return
	_selected_mode = id
	Data.CFG["last_mode"] = id
	Data.save_cfg()
	_render()


func _on_pick_count(n: int) -> void:
	_player_count = n
	_render()


func _on_menu_rules() -> void:
	_show_rules(_selected_mode)


func _on_menu_story() -> void:
	_show_comic(0)


func _on_menu_ach() -> void:
	_show_achievements()


func _on_menu_reports() -> void:
	_show_reports()


func _on_menu_daily() -> void:
	_show_daily_entry()


func _on_enter() -> void:
	if _selected_mode == 3:
		_enter_rogue(false)
		return
	_start_game(_selected_mode, _player_count)


## 进入「衍时纪」（无尽 or 每日挑战）
func _enter_rogue(daily: bool = false) -> void:
	_close_modal(false)
	_table_gen += 1
	Game.S = {}
	_screen = "rogue"
	if daily:
		Rogue.start({"daily": Daily.today()})
	else:
		Rogue.start({})
	_render()


func _start_game(mode: int, players: int, seed_val: int = -1) -> void:
	_close_modal(false)
	_table_gen += 1
	_screen = "table"
	_ro_open = false
	Game.start_game(mode, players, seed_val)
	_render()
	_drive()


func _go_menu() -> void:
	_table_gen += 1
	_close_modal(false)
	Game.S = {}
	_screen = "menu"
	_render()


# ============================================================
# 牌桌
# ============================================================
func _build_table() -> void:
	var S: Dictionary = Game.S
	var me: Dictionary = S["players"][0]
	var sep := _fs(5 if _compact else 8)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", sep)
	_content.add_child(col)

	# --- 顶栏（居中；记录 / 规则 / 音乐折进「更多」） ---
	var top := HFlowContainer.new()
	top.alignment = FlowContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("h_separation", _fs(6))
	top.add_theme_constant_override("v_separation", _fs(4))
	var mname := _lab_c(str(S["mode"]["name"]), _fs(13 if _compact else 15), C_INK)
	mname.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(mname)
	if not _compact:
		var rchip := _lab_c(Game.rule_chip_text(), _fs(11), C_GOLD2)
		rchip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		top.add_child(rchip)
	var b_h := _fs(26 if _compact else 30)
	var b_fs := _fs(11 if _compact else 13)
	top.add_child(_btn("牌库", _show_deck, "normal", b_fs, b_h))
	top.add_child(_btn("收起" if _table_more else "更多 ⋯", _toggle_table_more, "ghost", b_fs, b_h))
	top.add_child(_btn("退出", _leave_table, "ghost", b_fs, b_h))
	if _table_more:
		top.add_child(_btn("记录", _show_history, "normal", b_fs, b_h))
		top.add_child(_btn("规则", _on_table_rules, "normal", b_fs, b_h))
		top.add_child(_btn(_music_label(), _on_music_cycle, "normal", b_fs, b_h))
	col.add_child(top)

	# 紧凑横屏（手机横握）高度只有 ~300：顶栏与行动栏固定，中间信息区放进可上下拖动的滚动区
	var mid_box: Container = col
	if _compact and not _is_portrait():
		var mid_scroll := DragScroll.new()
		mid_scroll.drag_vertical = true
		mid_scroll.drag_horizontal = false
		mid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		mid_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		mid_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		col.add_child(mid_scroll)
		var mid_v := VBoxContainer.new()
		mid_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid_v.add_theme_constant_override("separation", sep)
		mid_scroll.add_child(mid_v)
		mid_box = mid_v

	# --- HUD ---
	var hud := HFlowContainer.new()
	hud.alignment = FlowContainer.ALIGNMENT_CENTER
	hud.add_theme_constant_override("h_separation", _fs(5))
	hud.add_theme_constant_override("v_separation", _fs(4))
	hud.add_child(_chip("第 %d/%d 回合" % [int(S["round"]), int(S["mode"]["rounds"])]))
	hud.add_child(_chip(Game.phase_text(), C_GOLD_SOFT, Color("#d9b95f"), C_GOLD2))
	hud.add_child(_chip("爆线 %d" % int(S["mode"]["bustLine"])))
	hud.add_child(_chip("奖池 %d 金币" % int(S["pot"])))
	hud.add_child(_chip("你有 %d 金币" % int(me["chips"])))
	hud.add_child(_chip("当前注 %d" % int(S["currentBet"])))
	hud.add_child(_chip(Game.dealer_text()))
	mid_box.add_child(hud)

	# --- 对手 ---
	var opp_wrap := DragScroll.new()
	opp_wrap.drag_vertical = false
	opp_wrap.drag_horizontal = true
	opp_wrap.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	opp_wrap.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	opp_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opp_wrap.custom_minimum_size = Vector2(0, _fs(104 if _compact else 150))
	var opp_row := HBoxContainer.new()
	opp_row.alignment = BoxContainer.ALIGNMENT_CENTER
	opp_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opp_row.add_theme_constant_override("separation", _fs(6 if _compact else 12))
	for pl in S["players"]:
		if int(pl["idx"]) == 0:
			continue
		opp_row.add_child(_opp_panel(pl, S))
	opp_wrap.add_child(opp_row)

	# --- 我：手牌 + 公共牌 / 时间轴 ---
	# 紧凑横屏先排自己（手牌 / 时间轴必须首屏可见），对手横滑区排在其后随滚动查看
	var me_p := _me_panel(me, S)
	if _compact and not _is_portrait():
		mid_box.add_child(me_p)
		mid_box.add_child(opp_wrap)
	else:
		mid_box.add_child(opp_wrap)
		mid_box.add_child(me_p)

	# --- 算分明细 ---
	var ro := _readout()
	if ro["lines"].size() > 0 or str(ro["peek"]) != "":
		var ro_panel := _panel(C_PAPER2, C_LINE, 10, 6)
		var ro_v := VBoxContainer.new()
		ro_v.add_theme_constant_override("separation", 2)
		ro_panel.add_child(ro_v)
		var tog := _btn("算分明细" + (("　" + str(ro["peek"])) if str(ro["peek"]) != "" else "") + ("　收起" if _ro_open else "　展开"),
			_on_toggle_readout, "ghost", _fs(12), _fs(24))
		tog.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ro_v.add_child(tog)
		if _ro_open:
			for line in ro["lines"]:
				ro_v.add_child(_lab_c(str(line), _fs(12), C_INK2, true))
		mid_box.add_child(ro_panel)

	# --- 行动 ---
	if not bool(S["locked"]) and not me["out"] and not me["folded"] and int(S["turn"]) == 0:
		col.add_child(_actions_bar(me, S))

	# --- 日志（紧凑横屏高度紧张，隐藏） ---
	if not _compact or _is_portrait():
		var log_panel := _panel(C_PAPER2, C_LINE, 10, 6)
		log_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
		log_panel.custom_minimum_size = Vector2(0, _fs(46 if _compact else 70))
		var sc := DragScroll.new()
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		log_panel.add_child(sc)
		var lv := VBoxContainer.new()
		lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		lv.add_theme_constant_override("separation", 1)
		sc.add_child(lv)
		var logs: Array = S["log"]
		var start_i := maxi(0, logs.size() - 10)
		for i in range(start_i, logs.size()):
			var entry: Dictionary = logs[i]
			var c := C_INK2
			if str(entry["cls"]) == "hi":
				c = C_GOLD2
			elif str(entry["cls"]) == "warn":
				c = C_BAD
			lv.add_child(_lab_c(str(entry["t"]), _fs(11), c, true))
		col.add_child(log_panel)
		sc.set_deferred("scroll_vertical", 99999)


func _opp_panel(pl: Dictionary, S: Dictionary) -> Control:
	var is_turn: bool = int(S["turn"]) == int(pl["idx"]) and not pl["folded"] and not pl["out"]
	var cp: bool = _compact and _is_portrait() and _logical.x < 500.0
	var p := _panel(C_PAPER2, C_GOLD if is_turn else C_LINE, 12, 5.0 if cp else 6.0, 2.0 if is_turn else 1.2)
	p.custom_minimum_size.x = 118.0 if cp else _fs(104 if _compact else 150)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", _fs(2))
	p.add_child(v)
	var h := HFlowContainer.new()
	h.alignment = FlowContainer.ALIGNMENT_CENTER
	h.add_theme_constant_override("h_separation", 4)
	h.add_theme_constant_override("v_separation", 0)
	var nm := _lab_c(str(pl["name"]) + (" 庄" if int(S["modeId"]) == 2 and int(pl["idx"]) == int(S["dealer"]) else ""), _fs(12 if not cp else 11), C_INK)
	h.add_child(nm)
	h.add_child(_lab_c(str(int(pl["chips"])) + " 金币", _fs(11 if not cp else 10), C_GOLD2))
	v.add_child(h)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 4 if cp else 5)
	if pl["out"]:
		row.add_child(_lab("已出局", _fs(11), C_DIM))
	elif pl["folded"]:
		row.add_child(_lab("已弃牌", _fs(11), C_DIM))
	elif cp:
		row.add_child(_card_sz(pl["open"], true, "", false, Vector2(50, 75)))
		row.add_child(_card_sz(null, true, "", true, Vector2(50, 75)))
	else:
		row.add_child(_card(pl["open"], true))
		row.add_child(_card(null, true, "", true))
	v.add_child(row)
	var act := _lab_c(str(pl["lastAction"]) if str(pl["lastAction"]) != "" else "—", _fs(10), C_DIM)
	act.clip_text = true
	v.add_child(act)
	if not pl["out"] and not pl["folded"]:
		var acc := _btn("喝破", _on_accuse.bind(int(pl["idx"])), "normal", _fs(10), _fs(22))
		acc.disabled = bool(S["players"][0]["accuseUsed"])
		v.add_child(acc)
	return p


func _me_panel(me: Dictionary, S: Dictionary) -> Control:
	var p := _panel(C_PAPER2, C_LINE, 14, 8)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", _fs(10 if _compact else 18))
	p.add_child(row)

	var hand_col := VBoxContainer.new()
	hand_col.add_theme_constant_override("separation", 3)
	var hand_head := _lab("你的手牌" + (" 庄" if int(S["modeId"]) == 2 and int(S["dealer"]) == 0 else ""), _fs(11), C_INK2)
	hand_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hand_col.add_child(hand_head)
	# 紧凑竖屏进阶（过去满 2 张时公共区 4 张小牌）最宽处最容易超屏，按可用内宽收敛牌宽
	var tight_tl: bool = int(S["modeId"]) == 2 and _compact and _is_portrait() and _logical.x < 500.0
	if tight_tl:
		row.add_theme_constant_override("separation", 8)
	var hand_row := HBoxContainer.new()
	hand_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hand_row.add_theme_constant_override("separation", 5 if tight_tl else 6)
	if me["open"] != null:
		hand_row.add_child(_card_sz(me["open"], false, "明", false, Vector2(76, 114)) if tight_tl else _card(me["open"], false, "明"))
	if me["hole"] != null:
		hand_row.add_child(_card_sz(me["hole"], false, "暗", false, Vector2(76, 114)) if tight_tl else _card(me["hole"], false, "暗"))
	hand_col.add_child(hand_row)
	row.add_child(hand_col)

	var comm: Dictionary = S["community"]
	var tl_col := VBoxContainer.new()
	tl_col.add_theme_constant_override("separation", 3)
	var tl_head := _lab("时间轴" if int(S["modeId"]) == 2 else "公共牌", _fs(11), C_INK2)
	tl_head.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tl_col.add_child(tl_head)
	var tl_row := HBoxContainer.new()
	tl_row.alignment = BoxContainer.ALIGNMENT_CENTER
	tl_row.add_theme_constant_override("separation", 4 if tight_tl else _fs(6))
	var tl_sz := Vector2(45, 68) if tight_tl else Vector2.ZERO
	if int(S["modeId"]) == 2:
		tl_row.add_child(_tl_col("过去", comm["past"], tl_sz))
		tl_row.add_child(_tl_col("现在", [comm["present"]] if comm["present"] != null else [], tl_sz))
		tl_row.add_child(_tl_col("未来", [comm["future"]] if comm["future"] != null else [], tl_sz))
	else:
		tl_row.add_child(_tl_col("", [comm["present"]] if comm["present"] != null else [], tl_sz))
	tl_col.add_child(tl_row)
	row.add_child(tl_col)
	return p


func _tl_col(label: String, cards: Array, csize: Vector2 = Vector2.ZERO) -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	if label != "":
		var l := _lab(label, _fs(10), C_DIM)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(l)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 3 if csize != Vector2.ZERO else 4)
	if cards.is_empty():
		row.add_child(_card_sz(null, true, "", false, csize) if csize != Vector2.ZERO else _card(null, true))
	else:
		for c in cards:
			row.add_child(_card_sz(c, true, "", false, csize) if csize != Vector2.ZERO else _card(c, true))
	v.add_child(row)
	return v


func _actions_bar(me: Dictionary, S: Dictionary) -> Control:
	var acts := HFlowContainer.new()
	acts.alignment = FlowContainer.ALIGNMENT_CENTER
	acts.add_theme_constant_override("h_separation", _fs(6))
	acts.add_theme_constant_override("v_separation", _fs(5))
	var fs := _fs(13 if _compact else 15)
	var h := _fs(34 if _compact else 40)
	var need := maxi(0, int(S["currentBet"]) - int(me["roundBet"]))
	acts.add_child(_btn("弃牌", _on_fold, "ghost", fs, h))
	var call_b := _btn("跟注 %d" % need, _on_call, "primary", fs, h)
	call_b.disabled = need > int(me["chips"])
	acts.add_child(call_b)
	var raise_b := _btn("加注", _show_raise, "normal", fs, h)
	raise_b.disabled = int(me["chips"]) <= need
	acts.add_child(raise_b)
	var allin_b := _btn("梭哈 %d" % int(me["chips"]), _on_allin, "danger", fs, h)
	allin_b.disabled = int(me["chips"]) <= 0
	acts.add_child(allin_b)
	var has_tools: bool = not me["usedCheat"] or not me["usedLife"] or (int(S["modeId"]) == 2 and int(S["dealer"]) == 0 and int(S["swapsLeft"]) > 0 and bool(S["phaseHidden"]))
	if has_tools:
		acts.add_child(_btn("手段 ⋯", _show_tools, "warn", fs, h))
	return acts


func _on_toggle_readout() -> void:
	_ro_open = not _ro_open
	_render()


func _readout() -> Dictionary:
	var S: Dictionary = Game.S
	var me: Dictionary = S["players"][0]
	if me["open"] == null or me["out"]:
		return {"peek": "", "lines": []}
	var own: Array = []
	for c in [me["open"], me["hole"]]:
		if c != null:
			own.append(c)
	var hidden: bool = int(S["modeId"]) == 2 and bool(S["phaseHidden"])
	var lines: Array = []
	var peek := ""
	if hidden:
		lines.append("扣置中：本段规则未揭晓。")
	var show_shape: bool = hidden or str(S["phaseRule"]) == "shape"
	var show_number: bool = hidden or str(S["phaseRule"]) == "number"
	if show_shape:
		var all: Array = own.duplicate()
		all.append(S["community"]["present"])
		var pool := Rules.build_pool(all, int(S["modeId"]))
		var hands := Rules.detect_hands(pool)
		var combos: Array = Game._combos_for(me, all, pool, hands)
		var digs: Array = []
		for d in pool["digits"]:
			digs.append("万能" if d["wild"] else str(d["v"]))
		lines.append(("？若为形　" if hidden else "数字池　") + " ".join(digs))
		if int(S["modeId"]) == 1:
			var b := Rules.best_poker(pool)
			lines.append("牌型：" + ("　".join(hands) if hands.size() > 0 else "散牌") + "　→ " + str(b["name"]))
		else:
			var r := Rules.score_shape(all, pool, hands, combos, int(S["modeId"]))
			peek = "得分 " + str(r["score"])
			lines.append("成立牌型：" + ("　".join(hands) if hands.size() > 0 else "散牌"))
			lines.append("底分 %d × 倍率 %s%s = %d" % [int(r["chips"]), str(r["mult"]), (" × " + str(r["times"])) if float(r["times"]) != 1.0 else "", int(r["score"])])
			if combos.size() > 0:
				var cs: Array = []
				for c in combos:
					var t := str(c["name"])
					if c.has("chips"):
						t += " 底分 +%d" % int(c["chips"])
					if c.has("mult"):
						t += " 倍率 +%s" % str(c["mult"])
					if c.has("plusMult"):
						t += " 倍率 +%s" % str(c["plusMult"])
					if c.has("times"):
						t += " 倍率 ×%s" % str(c["times"])
					cs.append(t)
				lines.append("Combo：" + "　".join(cs))
	if show_number:
		var no_pub := 0
		for c in own:
			no_pub += int(c["sum"]) if int(S["modeId"]) == 1 else int(c["dayPoint"])
		var pub: Dictionary = S["community"]["present"]
		var pubv := int(pub["sum"]) if int(S["modeId"]) == 1 else int(pub["dayPoint"])
		var L := int(S["mode"]["bustLine"])
		var r16 := Rules.best_sixteen(own, pub, int(S["modeId"]), L)
		peek = ("爆 " if r16["bust"] else "") + str(r16["total"]) + " 点"
		lines.append(("？若为和　" if hidden else "明+暗　") + "%d 点　加公共牌(%d) 则 %d 点" % [no_pub, pubv, no_pub + pubv])
		lines.append("最佳取值 %d 点　爆线 %d%s" % [int(r16["total"]), L, "　→ 爆，本回合出局" if r16["bust"] else ("　→ 圆满封顶！" if int(r16["total"]) == L else "")])
	return {"peek": peek, "lines": lines}


# ============================================================
# 行动与回合推进
# ============================================================
func _on_fold() -> void:
	if not Game.has_game() or bool(Game.S["locked"]):
		return
	Game.human_fold()
	_render()
	_drive()


func _on_call() -> void:
	if not Game.has_game() or bool(Game.S["locked"]):
		return
	Game.human_call()
	_render()
	_drive()


func _on_allin() -> void:
	if not Game.has_game() or bool(Game.S["locked"]):
		return
	Game.human_allin()
	_render()
	_drive()


func _on_accuse(idx: int) -> void:
	if not Game.has_game():
		return
	Game.accuse(idx)
	_render()


func _on_continue() -> void:
	_close_modal(false)
	Game.continue_round()
	if Game.is_over():
		_render()
		_show_end()
		return
	_render()
	_drive()


func _leave_table() -> void:
	_go_menu()


## 推进行动循环：人类等待点击，AI 按延迟自动行动
func _drive() -> void:
	if not Game.has_game() or _screen != "table":
		return
	var gen := _table_gen
	while is_inside_tree() and gen == _table_gen:
		var r: String = Game.step()
		if r == "human":
			_render()
			return
		if r == "ai":
			var delay := float(Game.S.get("aiDelay", 560)) / 1000.0 * _ai_speed
			await get_tree().create_timer(maxf(0.001, delay)).timeout
			if not is_inside_tree() or gen != _table_gen or not Game.has_game():
				return
			Game.ai_act()
			_render()
			await get_tree().create_timer(maxf(0.001, 0.3 * _ai_speed)).timeout
			if not is_inside_tree() or gen != _table_gen or not Game.has_game():
				return
			continue
		if r == "skip":
			await get_tree().create_timer(maxf(0.001, 0.05 * _ai_speed)).timeout
			if not is_inside_tree() or gen != _table_gen or not Game.has_game():
				return
			continue
		if r == "showdown":
			_render()
			_show_showdown()
			return
		_render()
		return


# ============================================================
# 弹窗
# ============================================================
func _make_body_text(lines: Array) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", _fs(6))
	for t in lines:
		v.add_child(_lab_c(str(t), _fs(13), C_INK2, true))
	return v


func _modal(title: String, body: Control, btns: Array, pref_h: float = 0.0) -> void:
	_close_modal(false)
	_modal_more_open = false
	_modal_root = Control.new()
	_modal_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_modal_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_modal_root)
	var dim := ColorRect.new()
	dim.color = Color(0.05, 0.07, 0.12, 0.5)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_modal_root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.offset_top = _top_inset_l()
	_modal_root.add_child(center)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _sb(C_PAPER2, C_LINE2, 1.5, 16, 14, 12))
	var max_w := minf(_logical.x - 24.0, 720.0)
	var max_h := _logical.y - _top_inset_l() - 24.0
	panel.custom_minimum_size = Vector2(max_w, 0)
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", _fs(8))
	panel.add_child(v)
	var tl := _lab(title, _fs(19), C_INK)
	tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(tl)
	var sc := DragScroll.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = ScrollContainer.SIZE_EXPAND_FILL
	v.add_child(sc)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(body)
	var cap := maxf(_fs(120), max_h - _fs(160))
	sc.custom_minimum_size = Vector2(0, clampf(_fs(120), _fs(50), cap))
	_fit_modal_later(sc, body, cap, pref_h)
	var foot := HFlowContainer.new()
	foot.alignment = FlowContainer.ALIGNMENT_CENTER
	foot.add_theme_constant_override("h_separation", _fs(8))
	foot.add_theme_constant_override("v_separation", _fs(6))
	v.add_child(foot)
	_fill_modal_foot(foot, btns)


## 弹窗底栏：常驻按钮直接显示；标了 hidden 的低频按钮折进「更多 ⋯」
func _fill_modal_foot(foot: HFlowContainer, btns: Array) -> void:
	for c in foot.get_children():
		foot.remove_child(c)
		c.queue_free()
	var extras: Array = []
	for b in btns:
		if bool(b.get("hidden", false)):
			extras.append(b)
		else:
			foot.add_child(_modal_btn(b))
	if extras.is_empty():
		return
	if _modal_more_open:
		for b in extras:
			foot.add_child(_modal_btn(b))
		var cb_less := func() -> void:
			_modal_more_open = false
			_fill_modal_foot(foot, btns)
		foot.add_child(_btn("收起", cb_less, "ghost", _fs(14), _fs(36)))
	else:
		var cb_more := func() -> void:
			_modal_more_open = true
			_fill_modal_foot(foot, btns)
		foot.add_child(_btn("更多 ⋯", cb_more, "ghost", _fs(14), _fs(36)))


func _modal_btn(b: Dictionary) -> Button:
	var btn := _btn(str(b["t"]), b["fn"], str(b.get("cls", "normal")), _fs(14), _fs(36))
	if b.has("disabled"):
		btn.disabled = bool(b["disabled"])
	return btn


## 内容最小高度要等一帧布局后才准确（HFlowContainer 按可用宽度换行），先给临时高度再收敛
func _fit_modal_later(sc: DragScroll, body: Control, cap: float, pref_h: float) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if not is_inside_tree() or not is_instance_valid(sc) or not is_instance_valid(body):
		return
	if sc.size.x > 1.0 and absf(body.size.x - sc.size.x) > 1.0:
		body.size.x = sc.size.x
		await get_tree().process_frame
		if not is_inside_tree() or not is_instance_valid(sc) or not is_instance_valid(body):
			return
	var need := body.get_combined_minimum_size().y
	var h := need if pref_h <= 0.0 else pref_h
	if OS.get_environment("EVOLSOLA_DEBUG_MODAL") != "":
		print("modal need=", need, " body=", body.size, " sc=", sc.size, " cap=", cap)
	sc.custom_minimum_size = Vector2(0, clampf(h, _fs(50), cap))


func _close_modal(after: bool = true) -> void:
	if _modal_root != null and is_instance_valid(_modal_root):
		_modal_root.queue_free()
	_modal_root = null
	if after:
		_after_modal_close()


func _after_modal_close() -> void:
	if _screen != "table" or not Game.has_game():
		return
	if bool(Game.S.get("over", false)):
		return
	if bool(Game.S.get("awaitingContinue", false)):
		_show_showdown()


func _show_showdown() -> void:
	if not Game.has_game():
		return
	var S: Dictionary = Game.S
	var d: Variant = S.get("lastShowdown")
	if d == null or (d as Dictionary).is_empty():
		return
	var dd: Dictionary = d
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", _fs(6))
	var sub := _lab_c(("🌙 朔段" if dd["phase"] == "朔" else "🌕 望段") + " · " + Game.rule_name(str(dd["rule"])) + ("（本回合扣置，现已揭晓）" if bool(dd["hidden"]) else "") + " 结算", _fs(13), C_GOLD2)
	body.add_child(sub)
	var grid := HFlowContainer.new()
	grid.alignment = FlowContainer.ALIGNMENT_CENTER
	grid.add_theme_constant_override("h_separation", _fs(8))
	grid.add_theme_constant_override("v_separation", _fs(8))
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for row in dd["rows"]:
		grid.add_child(_sd_card(row, S))
	body.add_child(grid)
	var is_last: bool = int(S["modeId"]) == 1 and str(S["outcome"]) != ""
	_modal("摊牌", body, [
		{"t": "看最终结果" if is_last else "下一回合", "fn": _on_continue, "cls": "primary"},
		{"t": "回看牌局记录", "fn": _show_history, "cls": "ghost", "hidden": true},
		{"t": "查看牌库", "fn": _show_deck, "cls": "ghost", "hidden": true}
	])


func _sd_card(row: Dictionary, S: Dictionary) -> Control:
	var win: bool = bool(row["win"])
	var p := _panel(Color("#fff8e2") if win else C_PAPER2, C_GOLD if win else C_LINE, 12, 8, 2.0 if win else 1.2)
	p.custom_minimum_size.x = _fs(140 if _compact else 168)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	p.add_child(v)
	var nm := _lab_c(str(row["pl"]["name"]) + (" 胜" if win else ""), _fs(14), C_GOLD2 if win else C_INK)
	v.add_child(nm)
	if win and str(row.get("note", "")) != "":
		v.add_child(_lab_c("⚖ " + str(row["note"]), _fs(10), C_DIM, true))
	var cards_row := HFlowContainer.new()
	cards_row.alignment = FlowContainer.ALIGNMENT_CENTER
	cards_row.add_theme_constant_override("h_separation", 4)
	for c in row["r"]["cards"]:
		var season_col := Color("#3f8050")
		match str(c["season"]):
			"夏": season_col = Color("#bc5236")
			"秋": season_col = Color("#ad7d1e")
			"冬": season_col = Color("#3f6389")
		var mini := _chip(str(c["name"]), C_CARD, season_col, season_col)
		cards_row.add_child(mini)
	v.add_child(cards_row)
	var r: Dictionary = row["r"]
	if r["kind"] == "shape":
		if int(S["modeId"]) == 1:
			v.add_child(_lab_c("牌型　" + str(r["poker"]["name"]), _fs(13), C_INK, true))
			v.add_child(_lab_c("成立：" + ("　".join(r["hands"]) if r["hands"].size() > 0 else "散牌"), _fs(11), C_DIM, true))
		else:
			var sc: Dictionary = r["score"]
			v.add_child(_lab_c("成立：" + ("　".join(r["hands"]) if r["hands"].size() > 0 else "散牌"), _fs(11), C_DIM, true))
			v.add_child(_lab_c("底分 %d × 倍率 %s%s = %d" % [int(sc["chips"]), str(sc["mult"]), (" × " + str(sc["times"])) if float(sc["times"]) != 1.0 else "", int(sc["score"])], _fs(13), C_INK, true))
			if r["combos"].size() > 0:
				var cn: Array = []
				for c in r["combos"]:
					cn.append(c["name"])
				v.add_child(_lab_c("　".join(cn), _fs(10), C_DIM, true))
	else:
		var s16: Dictionary = r["sixteen"]
		var parts: Array = []
		for c in r["cards"]:
			parts.append(str(c["sub"]) + "(" + str(int(c["sum"]) if int(S["modeId"]) == 1 else int(c["dayPoint"])) + ")")
		var txt := " + ".join(parts) + (" + 公共" if s16["withPublic"] else "") + " = " + str(s16["total"]) + " 点" + ("　爆" if s16["bust"] else "")
		v.add_child(_lab_c(txt, _fs(12), C_BAD if s16["bust"] else C_GOOD, true))
	return p


func _show_end() -> void:
	if not Game.has_game():
		return
	var S: Dictionary = Game.S
	if not bool(S.get("over", false)):
		return
	var me: Dictionary = S["players"][0]
	var won: bool = bool(S["won"])
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", _fs(6))
	var head_txt := ""
	if int(S["modeId"]) == 1:
		head_txt = "🌕 你赢下了地猴。" if won else "🌙 你没能赢下地猴。"
	else:
		head_txt = "你赢下了这一局。" if won else "这一局没能赢。"
	body.add_child(_lab_c(head_txt, _fs(16), C_GOOD if won else C_BAD))
	var score_txt := "本局成绩 %d 金币" % int(me["chips"])
	if int(S["bestRoundScore"]) > 0:
		score_txt += "　·　最高单回合 %d" % int(S["bestRoundScore"])
	body.add_child(_lab_c(score_txt, _fs(13), C_INK, true))
	var rank: Array = S["rank"]
	var rl: Array = []
	for i in range(rank.size()):
		var p: Dictionary = rank[i]
		var tag := "（地猴）" if int(S["modeId"]) == 1 and int(p["idx"]) == int(S["monkeyIdx"]) else ""
		rl.append("%d. %s%s　%d 金币" % [i + 1, str(p["name"]), tag, int(p["chips"])])
	body.add_child(_lab_c("\n".join(rl), _fs(13), C_INK2, true))
	var newly: Array = S.get("newAch", [])
	var new_names: Array = []
	for k in newly:
		var adef: Dictionary = Ach.by_id(str(k))
		if not adef.is_empty():
			new_names.append(str(adef["name"]))
	if new_names.size() > 0:
		body.add_child(_lab_c("本局解锁 %d 个成就：%s" % [new_names.size(), "、".join(new_names)], _fs(12), C_GOLD2, true))
	_modal("本局胜利" if won else "本局落败", body, [
		{"t": "再来一局", "fn": _on_again, "cls": "primary"},
		{"t": "返回菜单", "fn": _go_menu, "cls": "ghost"},
		{"t": "复制挑战链接", "fn": _copy_seed_link, "cls": "normal", "hidden": true}
	])


func _on_again() -> void:
	if not Game.has_game():
		_go_menu()
		return
	var m := int(Game.S["modeId"])
	var n: int = Game.S["players"].size()
	_close_modal(false)
	_start_game(m, n)


func _copy_seed_link() -> void:
	if not Game.has_game():
		return
	var link := "%s?seed=%d&mode=%d" % [SHARE_BASE, int(Game.S["seed"]), int(Game.S["modeId"])]
	DisplayServer.clipboard_set(link)
	_toast("已复制挑战链接 ✓")


func _toast(text: String) -> void:
	if _toast_label == null or not is_instance_valid(_toast_label):
		_toast_label = Label.new()
		_toast_label.add_theme_font_size_override("font_size", _fs(13))
		_toast_label.add_theme_color_override("font_color", Color.WHITE)
		_toast_label.add_theme_stylebox_override("normal", _sb(Color(0.18, 0.16, 0.12, 0.92), Color(0.18, 0.16, 0.12, 0.92), 1, 10, 12, 6))
		_toast_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(_toast_label)
	_toast_label.text = text
	_toast_label.position = Vector2((_logical.x - 170.0) * 0.5, _logical.y - 70.0)
	_toast_label.visible = true
	_toast_label.move_to_front()
	_toast_until = Time.get_ticks_msec() + 1500
	_auto_hide_toast()


func _auto_hide_toast() -> void:
	var until := _toast_until
	await get_tree().create_timer(1.6).timeout
	if is_inside_tree() and _toast_label != null and is_instance_valid(_toast_label) and Time.get_ticks_msec() >= until:
		_toast_label.visible = false


func _show_raise() -> void:
	if not Game.has_game():
		return
	var S: Dictionary = Game.S
	var me: Dictionary = S["players"][0]
	var need := maxi(0, int(S["currentBet"]) - int(me["roundBet"]))
	var can2: bool = not (int(S["modeId"]) == 2 and int(me["idx"]) == int(S["dealer"]))
	var btns: Array = [
		{"t": "取消", "fn": _close_modal.bind(true), "cls": "ghost"},
		{"t": "加注 +1", "fn": _do_raise.bind(1), "cls": "primary"}
	]
	if can2:
		btns.append({"t": "加注 +2", "fn": _do_raise.bind(2), "cls": "normal"})
	_modal("加注", _make_body_text(["当前注 %d，你还差 %d 金币。" % [int(S["currentBet"]), need]]), btns)

func _do_raise(n: int) -> void:
	_close_modal(false)
	if not Game.has_game() or bool(Game.S["locked"]):
		return
	Game.human_raise(n)
	_render()
	_drive()


func _show_tools() -> void:
	if not Game.has_game():
		return
	var S: Dictionary = Game.S
	var me: Dictionary = S["players"][0]
	var btns: Array = [{"t": "取消", "fn": _close_modal.bind(true), "cls": "ghost"}]
	if not me["usedCheat"]:
		btns.append({"t": "出千（1 次）", "fn": _do_cheat, "cls": "warn"})
	if not me["usedLife"]:
		btns.append({"t": "赌命（1 次）", "fn": _show_life_confirm, "cls": "life"})
	if int(S["modeId"]) == 2 and int(S["dealer"]) == 0 and int(S["swapsLeft"]) > 0 and bool(S["phaseHidden"]):
		btns.append({"t": "改判朔望", "fn": _do_swap, "cls": "warn"})
	_modal("手段", _make_body_text(["一整局限次使用，用掉就没有了。"]), btns)


func _do_cheat() -> void:
	_close_modal(false)
	if not Game.has_game():
		return
	Game.human_cheat()
	_render()


func _do_swap() -> void:
	_close_modal(false)
	if not Game.has_game():
		return
	Game.human_swap()
	_render()
	_drive()


func _show_life_confirm() -> void:
	_modal("赌命", _make_body_text([
		"把这一回合的胜负，押上性命。",
		"· 本回合你不需要再投任何金币，直接跟到底。",
		"· 赢下本回合：除了奖池，还从其他每位玩家手里各夺 3 枚金币。",
		"· 输掉本回合：你的金币立刻清零，当场出局。",
		"· 一整局只能用一次，用了就收不回来。"
	]), [
		{"t": "取消", "fn": _close_modal.bind(true), "cls": "ghost"},
		{"t": "赌命", "fn": _do_life, "cls": "life"}
	])


func _do_life() -> void:
	_close_modal(false)
	if not Game.has_game() or bool(Game.S["locked"]):
		return
	Game._act(Game.S["players"][0], "life", 0, "你把这一回合的胜负押上了命。")
	_render()
	_drive()


# ============================================================
# 说明类弹窗
# ============================================================
func _show_rules(mode_id: int) -> void:
	var M: Dictionary = Game.MODES.get(mode_id, Game.MODES[2])
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", _fs(6))
	v.add_child(_lab_c(str(M["name"]), _fs(16), C_GOLD2))
	v.add_child(_lab_c(str(M["desc"]) + "（" + str(M["meta"]) + "）", _fs(13), C_INK2, true))
	var common := [
		"【回合】每回合每人发 1 张明牌 + 1 张暗牌，桌心 1 张公共牌（进阶另有「过去 / 现在 / 未来」三时纵轴），每人先交 1 枚金币门票进奖池。",
		"【朔段 · 比牌型】前半局比「形」：牌面数字摊成数字池，同时成立几种牌型就全部累加。经典取最高牌型；进阶按「底分 × 倍率 × 连乘」算分。",
		"【望段 · 比十六点】后半局比「和」：明牌、暗牌必算，公共牌可选；越接近爆线越大，超过爆线出局。经典爆线 16，进阶爆线 20。",
		"【下注】弃牌 / 跟注 / 加注 / 梭哈；「手段」里有限次使用的出千、赌命（庄家还能改判朔望）。对手出千时可点他的「喝破」抓现行。",
		"【决胜】牌型 / 分数相同，依次比数值、牌序、明牌点数、座位，必定分出唯一赢家。"
	]
	for t in common:
		v.add_child(_lab_c(t, _fs(12), C_INK2, true))
	if mode_id == 1:
		v.add_child(_lab_c("【胜负】地猴出局你获胜，你先出局你落败。", _fs(12), C_INK2, true))
		v.add_child(_lab_c("牌型（强到弱）：" + "、".join(Data.POKER_ORDER), _fs(12), C_INK2, true))
	else:
		v.add_child(_lab_c("【胜负】6 回合后金币最多者胜；庄家整局固定，可改判朔望一次。", _fs(12), C_INK2, true))
		var rows: Array = []
		for h in Data.SCORE_TABLE.keys():
			var t: Dictionary = Data.SCORE_TABLE[h]
			rows.append("%s：底分 +%d　倍率 +%s" % [str(h), int(t["time"]), str(t["mult"])])
		v.add_child(_lab_c("【牌型分值】" + "　".join(rows), _fs(12), C_INK2, true))
		var cl: Array = []
		for c in Data.COMBO_LIST:
			cl.append("%s（%s）→ %s" % [str(c["name"]), str(c["cond"]), str(c["eff"])])
		v.add_child(_lab_c("【Combo】\n" + "\n".join(cl), _fs(12), C_INK2, true))
		var ft: Array = []
		for k in Data.FESTIVAL_TEXT.keys():
			ft.append("%s：%s" % [str(k), str(Data.FESTIVAL_TEXT[k])])
		v.add_child(_lab_c("【节日牌】\n" + "\n".join(ft), _fs(12), C_INK2, true))
	_modal("玩法规则", v, [{"t": "知道了", "fn": _close_modal.bind(true), "cls": "primary"}])


func _on_table_rules() -> void:
	if Game.has_game():
		_show_rules(int(Game.S["modeId"]))


func _show_deck() -> void:
	if not Game.has_game():
		return
	var S: Dictionary = Game.S
	var seen: Dictionary = {}
	var mine: Dictionary = {}
	var mark := func(c: Variant, is_mine: bool) -> void:
		if c == null:
			return
		seen[c["uid"]] = true
		if is_mine:
			mine[c["uid"]] = true
	mark.call(S["community"]["present"], false)
	mark.call(S["community"]["future"], false)
	for c in S["community"]["past"]:
		mark.call(c, false)
	for pl in S["players"]:
		if pl["out"] and pl["open"] == null:
			continue
		if pl["open"] != null:
			mark.call(pl["open"], int(pl["idx"]) == 0)
		if pl["hole"] != null and int(pl["idx"]) == 0:
			mark.call(pl["hole"], true)
	var all: Array = S["deckAll"]
	var seen_n := 0
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", _fs(6))
	var grid := HFlowContainer.new()
	grid.alignment = FlowContainer.ALIGNMENT_CENTER
	grid.add_theme_constant_override("h_separation", _fs(5))
	grid.add_theme_constant_override("v_separation", _fs(5))
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for c in all:
		var is_seen: bool = seen.has(c["uid"])
		if is_seen:
			seen_n += 1
		var col := C_DIM
		match str(c["season"]):
			"春": col = Color("#3f8050")
			"夏": col = Color("#bc5236")
			"秋": col = Color("#ad7d1e")
			"冬": col = Color("#3f6389")
		var chip := PanelContainer.new()
		var border := C_GOLD if mine.has(c["uid"]) else (col if is_seen else C_LINE)
		var bg := Color("#fffbf0") if is_seen else Color("#f4efe2")
		chip.add_theme_stylebox_override("panel", _sb(bg, border, 1.6 if mine.has(c["uid"]) else 1.2, 8, 6, 3))
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 0)
		chip.add_child(cv)
		var nl := _lab(str(c["name"]), _fs(12), col if is_seen else C_DIM)
		nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(nl)
		var digs: Array = []
		for x in c["digits"]:
			digs.append(str(int(x)))
		var dl := _lab("·".join(digs), _fs(10), C_INK2 if is_seen else C_DIM)
		dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(dl)
		var pt := int(c["sum"]) if int(S["modeId"]) == 1 else int(c["dayPoint"])
		var pl_lab := _lab(str(pt), _fs(11), C_GOLD2 if is_seen else C_DIM)
		pl_lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(pl_lab)
		grid.add_child(chip)
	v.add_child(_lab_c("已经露面 %d 张，未见 %d 张" % [seen_n, 36 - seen_n], _fs(12), C_INK2, true))
	v.add_child(grid)
	_modal("牌库（36 张）", v, [{"t": "关闭", "fn": _close_modal.bind(true), "cls": "primary"}])


func _show_history() -> void:
	if not Game.has_game():
		return
	var S: Dictionary = Game.S
	var h: Array = S["history"]
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", _fs(4))
	if h.is_empty():
		v.add_child(_lab_c("这一局还没有任何记录。", _fs(12), C_DIM))
	else:
		var cur := -1
		for e in h:
			if int(e["round"]) != cur:
				cur = int(e["round"])
				v.add_child(_lab_c("第 %d 回合 · %s" % [cur, "朔段" if e["phase"] == "朔" else "望段"], _fs(13), C_GOLD2))
			if e["kind"] == "deal":
				v.add_child(_lab_c(str(e["text"]), _fs(12), C_INK, true))
				v.add_child(_lab_c(str(e["detail"]), _fs(11), C_INK2, true))
			elif e["kind"] == "action":
				v.add_child(_lab_c(str(e["who"]) + "　" + str(e["action"]), _fs(12), C_INK, true))
				if str(e.get("why", "")) != "":
					v.add_child(_lab_c("想法：" + str(e["why"]), _fs(11), C_GOLD2, true))
				v.add_child(_lab_c("所见：" + str(e.get("view", "")), _fs(11), C_DIM, true))
			elif e["kind"] == "result":
				v.add_child(_lab_c(str(e["text"]), _fs(12), C_INK, true))
				v.add_child(_lab_c(str(e["detail"]), _fs(11), C_INK2, true))
	_modal("牌局记录", v, [{"t": "关闭", "fn": _close_modal.bind(true), "cls": "primary"}])


func _show_comic(idx: int) -> void:
	_comic_idx = clampi(idx, 0, 3)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", _fs(6))
	var tr := TextureRect.new()
	var path := "res://assets/comic/p%d.jpg" % (_comic_idx + 1)
	if ResourceLoader.exists(path):
		tr.texture = load(path)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(0, _fs(300 if not _compact else 210))
	tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(tr)
	var caps := ["壹 · 立局", "贰 · 比形", "叁 · 满月", "肆 · 绝杀"]
	var cap := _lab_c("%s　·　%d / 4" % [caps[_comic_idx], _comic_idx + 1], _fs(12), C_GOLD2)
	v.add_child(cap)
	var btns: Array = [{"t": "跳过", "fn": _do_comic_done, "cls": "ghost", "hidden": true}]
	if _comic_idx > 0:
		btns.append({"t": "上一页", "fn": _show_comic.bind(_comic_idx - 1), "cls": "normal"})
	btns.append({"t": "看完，入局" if _comic_idx == 3 else "下一页", "fn": (_do_comic_done if _comic_idx == 3 else _show_comic.bind(_comic_idx + 1)), "cls": "primary"})
	_modal("朔望月 · 缘起", v, btns)


func _do_comic_done() -> void:
	Data.CFG["comic_seen"] = true
	Data.save_cfg()
	_close_modal(true)


# ============================================================
# 衍时纪 · 单人闯关（无尽 / 每日挑战）
# ============================================================
func _rarity_color(r: int) -> Color:
	match r:
		1: return Color("#3f8050")
		2: return Color("#3f6389")
		3: return Color("#a8842c")
		_: return Color("#a79d8a")


func _rogue_card(c: Dictionary, sel: bool, idx: int) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(Color("#fff8e2") if sel else Color(1, 1, 1, 0.0),
		C_GOLD if sel else Color(1, 1, 1, 0.0), 3.0 if sel else 0.0, 12, 2, 2))
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var cv := CardView.new()
	cv.setup(c, 2, _compact, "", false, _compact)
	p.add_child(cv)
	p.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			Rogue.toggle_sel(idx)
			_render())
	return p


func _rogue_hand_row() -> Control:
	var B: Dictionary = Rogue.B
	var wrap := DragScroll.new()
	wrap.drag_vertical = false
	wrap.drag_horizontal = true
	wrap.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	wrap.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", _fs(4 if _compact else 8))
	var hand: Array = B["hand"]
	for i in range(hand.size()):
		row.add_child(_rogue_card(hand[i], (B["sel"] as Array).has(i), i))
	wrap.add_child(row)
	return wrap


func _rogue_jokers_panel() -> Control:
	var R: Dictionary = Rogue.R
	var p := _panel(C_PAPER2, C_LINE, 10, 6)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", _fs(4))
	p.add_child(v)
	var t := _lab_c("节令牌 %d / %d" % [R["jokers"].size(), int(R["jokerMax"])], _fs(11), C_INK2)
	v.add_child(t)
	var flow := HFlowContainer.new()
	flow.alignment = FlowContainer.ALIGNMENT_CENTER
	flow.add_theme_constant_override("h_separation", _fs(5))
	flow.add_theme_constant_override("v_separation", _fs(5))
	for i in range(int(R["jokerMax"])):
		if i < R["jokers"].size():
			var d: Dictionary = R["jokers"][i]["def"]
			var col := _rarity_color(int(d["r"]))
			var tile := PanelContainer.new()
			tile.add_theme_stylebox_override("panel", _sb(Color("#fffbf0"), col, 1.8, 9, 7, 4))
			tile.mouse_filter = Control.MOUSE_FILTER_STOP
			tile.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			var tv := VBoxContainer.new()
			tv.add_theme_constant_override("separation", 0)
			tv.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tile.add_child(tv)
			var nm := _lab_c("%s · %s" % [str(d["n"]), str(d["s"])], _fs(11 if _compact else 12), col if int(d["r"]) >= 2 else C_INK)
			tv.add_child(nm)
			var tl := _lab_c(str(d["text"]), _fs(10), C_INK2, true)
			tl.custom_minimum_size = Vector2(_fs(112 if _compact else 138), 0)
			tv.add_child(tl)
			var idx := i
			tile.gui_input.connect(func(ev: InputEvent) -> void:
				if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
					_rogue_joker_click(idx))
			flow.add_child(tile)
		else:
			var tile := PanelContainer.new()
			tile.add_theme_stylebox_override("panel", _sb(Color("#f4efe2"), C_LINE, 1.2, 9, 8, 4))
			tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var el := _lab_c("空", _fs(11), C_DIM)
			el.custom_minimum_size = Vector2(_fs(44), _fs(28))
			el.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			tile.add_child(el)
			flow.add_child(tile)
	v.add_child(flow)
	if R["relics"].size() > 0:
		var rf := HFlowContainer.new()
		rf.alignment = FlowContainer.ALIGNMENT_CENTER
		rf.add_theme_constant_override("h_separation", _fs(5))
		rf.add_theme_constant_override("v_separation", _fs(4))
		var rl := _lab_c("遗物", _fs(11), C_DIM)
		rl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		rf.add_child(rl)
		for r in R["relics"]:
			rf.add_child(_chip("%s · %s" % [str(r["n"]), str(r["text"])], Color("#eef4fa"), Color("#9fb6cf"), Color("#3f6389")))
		v.add_child(rf)
	return p


func _rogue_joker_click(i: int) -> void:
	if not Rogue.has_run() or i < 0 or i >= Rogue.R["jokers"].size():
		return
	if str(Rogue.pending.get("kind", "")) == "shop":
		return
	var d: Dictionary = Rogue.R["jokers"][i]["def"]
	var price: int = int(RogueDefs.RARITY[int(d["r"])]["sell"])
	_modal("卖出节令牌", _make_body_text(["卖出「%s · %s」可得 %d 金币。" % [str(d["n"]), str(d["s"]), price], str(d["text"])]), [
		{"t": "取消", "fn": _render, "cls": "ghost"},
		{"t": "卖出 +%d" % price, "fn": _on_rogue_do_sell.bind(i), "cls": "primary"}
	])


func _on_rogue_do_sell(i: int) -> void:
	Rogue.sell_joker(i)
	_render()


func _rogue_preview_text() -> String:
	var B: Dictionary = Rogue.B
	var sel: Array = B["sel"]
	if sel.is_empty():
		return "点选 1–5 张手牌预览得分"
	var ids: Array = sel.duplicate()
	ids.sort()
	var played: Array = []
	var held: Array = []
	for i in range(B["hand"].size()):
		if ids.has(i):
			played.append(B["hand"][i])
		else:
			held.append(B["hand"][i])
	var r: Dictionary = Rogue.score_of(played, held)
	var hands_txt: String = " · ".join(r["hands"]) if r["hands"].size() > 0 else "散牌"
	return "%s　底分 %s × 倍率 %s%s = %s" % [hands_txt, Rogue.nfmt(int(r["chips"])), Rogue.fmt_mult(float(r["mult"])),
		(" × 令牌倍率 " + Rogue.fmt_mult(float(r["xmult"]))) if float(r["xmult"]) != 1.0 else "", Rogue.nfmt(int(r["score"]))]


func _rogue_result_panel() -> Control:
	var B: Dictionary = Rogue.B
	var p := _panel(C_PAPER2, C_LINE, 10, 6)
	p.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", _fs(3))
	p.add_child(v)
	var res: Variant = B.get("last_res")
	if res != null and res is Dictionary and not (res as Dictionary).is_empty():
		var r: Dictionary = res
		var hands_txt: String = " · ".join(r["hands"]) if r["hands"].size() > 0 else "散牌"
		var h := HFlowContainer.new()
		h.alignment = FlowContainer.ALIGNMENT_CENTER
		h.add_theme_constant_override("h_separation", _fs(8))
		h.add_theme_constant_override("v_separation", _fs(2))
		var hl := _lab_c(hands_txt, _fs(13), C_GOLD2)
		h.add_child(hl)
		h.add_child(_lab_c("底分 %s × 倍率 %s%s = %s" % [Rogue.nfmt(int(r["chips"])), Rogue.fmt_mult(float(r["mult"])),
			(" × 令牌倍率 " + Rogue.fmt_mult(float(r["xmult"]))) if float(r["xmult"]) != 1.0 else "", Rogue.nfmt(int(r["score"]))], _fs(13), C_INK))
		v.add_child(h)
		var tags := HFlowContainer.new()
		tags.alignment = FlowContainer.ALIGNMENT_CENTER
		tags.add_theme_constant_override("h_separation", _fs(4))
		tags.add_theme_constant_override("v_separation", _fs(3))
		var shown := 0
		var log_arr: Array = r["log"]
		for j in range(1, log_arr.size()):
			if shown >= 13:
				break
			var x: Dictionary = log_arr[j]
			var k := str(x["k"])
			if not (k == "x" or (k == "mult" and str(x["label"]) != "") or k == "chip"):
				continue
			var txt := str(x["label"])
			if k == "chip":
				txt += " 底分"
			elif k == "mult":
				txt += " 倍率"
			if str(x["v"]) != "":
				txt += (" ×" if k == "x" else " +") + Rogue.fmt_mult(float(x["v"]))
			var bg := Color("#f3e7c6")
			var bd := Color("#c8ba99")
			var tc := Color("#5c4712")
			if k == "mult":
				bg = Color("#fbeae5"); bd = Color("#d9a294"); tc = C_BAD
			elif k == "x":
				bg = C_GOLD_SOFT; bd = Color("#d9b95f"); tc = C_GOLD2
			tags.add_child(_chip(txt, bg, bd, tc))
			shown += 1
		if shown > 0:
			v.add_child(tags)
	if Rogue.last_msg != "":
		v.add_child(_lab_c(Rogue.last_msg, _fs(11), C_DIM, true))
	return p


func _rogue_actions() -> Control:
	var B: Dictionary = Rogue.B
	var acts := HFlowContainer.new()
	acts.alignment = FlowContainer.ALIGNMENT_CENTER
	acts.add_theme_constant_override("h_separation", _fs(6))
	acts.add_theme_constant_override("v_separation", _fs(5))
	var fs := _fs(13 if _compact else 15)
	var h := _fs(34 if _compact else 40)
	var done: bool = bool(B["done"])
	var no_sel: bool = (B["sel"] as Array).is_empty()
	var pb := _btn("打 出（%d）" % int(B["playsLeft"]), _on_rogue_play, "primary", fs, h)
	pb.disabled = done or no_sel or int(B["playsLeft"]) <= 0
	acts.add_child(pb)
	var db := _btn("弃 牌（%d）" % int(B["discardsLeft"]), _on_rogue_discard, "normal", fs, h)
	db.disabled = done or no_sel or int(B["discardsLeft"]) <= 0
	acts.add_child(db)
	var vb := _btn("手牌", _show_rogue_cards, "ghost", fs, h)
	vb.disabled = done
	acts.add_child(vb)
	return acts


func _build_rogue() -> void:
	var R: Dictionary = Rogue.R
	var B: Dictionary = Rogue.B
	var sep := _fs(5 if _compact else 7)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", sep)
	_content.add_child(col)

	# --- 顶栏（居中；战报 / 规则 / 音乐折进「更多」；手牌只留底部操作栏一个入口） ---
	var top := HFlowContainer.new()
	top.alignment = FlowContainer.ALIGNMENT_CENTER
	top.add_theme_constant_override("h_separation", _fs(6))
	top.add_theme_constant_override("v_separation", _fs(4))
	var b_h := _fs(26 if _compact else 30)
	var b_fs := _fs(11 if _compact else 13)
	var title := _lab_c(("每日挑战 · 衍时纪" if bool(R.get("daily", false)) else "无尽 · 衍时纪"), _fs(13 if _compact else 15), C_INK)
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(title)
	top.add_child(_btn("收起" if _rogue_more else "更多 ⋯", _toggle_rogue_more, "ghost", b_fs, b_h))
	top.add_child(_btn("退出", _on_rogue_quit, "ghost", b_fs, b_h))
	if _rogue_more:
		top.add_child(_btn("战报", _show_reports, "normal", b_fs, b_h))
		top.add_child(_btn("规则", _show_rogue_rules, "normal", b_fs, b_h))
		top.add_child(_btn(_music_label(), _on_music_cycle, "normal", b_fs, b_h))
	col.add_child(top)

	# 紧凑横屏（手机横握）：中间信息区放进可上下拖动的滚动区
	var mid_box: Container = col
	if _compact and not _is_portrait():
		var mid_scroll := DragScroll.new()
		mid_scroll.drag_vertical = true
		mid_scroll.drag_horizontal = false
		mid_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		mid_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
		mid_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		col.add_child(mid_scroll)
		var mid_v := VBoxContainer.new()
		mid_v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mid_v.add_theme_constant_override("separation", sep)
		mid_scroll.add_child(mid_v)
		mid_box = mid_v

	# --- HUD ---
	var hud := HFlowContainer.new()
	hud.alignment = FlowContainer.ALIGNMENT_CENTER
	hud.add_theme_constant_override("h_separation", _fs(5))
	hud.add_theme_constant_override("v_separation", _fs(4))
	var tier_txt := "第 %d 大轮%s" % [int(R["tier"]) + 1, (" / %d" % RogueDefs.BASE_TIERS) if int(R["tier"]) < RogueDefs.BASE_TIERS else " · 无尽"]
	if not B.is_empty():
		tier_txt += "　·　" + str(RogueDefs.BLIND_NAME[int(B["blind"])])
	hud.add_child(_chip(tier_txt, C_GOLD_SOFT, Color("#d9b95f"), C_GOLD2))
	if not B.is_empty():
		hud.add_child(_chip("得分 %s / 目标 %s" % [Rogue.nfmt(int(B["score"])), Rogue.nfmt(int(B["target"]))]))
	hud.add_child(_chip("金币 %d" % int(R["coins"]), C_GOLD_SOFT, Color("#d9b95f"), C_GOLD2))
	if not B.is_empty():
		hud.add_child(_chip("牌堆 %d" % (B["deck"].size() - int(B["ptr"]))))
		if B["neg"] != null:
			var neg: Dictionary = B["neg"]
			hud.add_child(_chip("劫 · %s：%s" % [str(neg["n"]), str(neg["text"])], Color("#fbeae5"), Color("#d9a294"), C_BAD))
	if bool(R.get("daily", false)) and R.has("dailyPos") and R.has("dailyNeg"):
		hud.add_child(_chip("天时 %s：%s" % [str(R["dailyPos"]["id"]), str(R["dailyPos"]["text"])], Color("#eef7ee"), Color("#9cc4a4"), C_GOOD))
		hud.add_child(_chip("天罚 %s：%s" % [str(R["dailyNeg"]["id"]), str(R["dailyNeg"]["text"])], Color("#fbeae5"), Color("#d9a294"), C_BAD))
	mid_box.add_child(hud)

	mid_box.add_child(_rogue_jokers_panel())

	if not B.is_empty():
		mid_box.add_child(_rogue_hand_row())
		var pv := _panel(Color("#fffbf0"), Color("#e6d9b8"), 10, 6)
		pv.add_child(_lab_c(_rogue_preview_text(), _fs(12), C_INK2, true))
		mid_box.add_child(pv)
		mid_box.add_child(_rogue_result_panel())

	if not B.is_empty() and not bool(B["done"]):
		col.add_child(_rogue_actions())

	_rogue_pending_modal()


# ---------- 浮层：按 Rogue.pending 分发 ----------
func _rogue_pending_modal() -> void:
	_close_modal(false)
	var p: Dictionary = Rogue.pending
	var kind := str(p.get("kind", ""))
	if kind == "":
		return
	var R: Dictionary = Rogue.R
	var B: Dictionary = Rogue.B
	match kind:
		"blind_select":
			var info: Dictionary = Rogue.next_blind_info()
			var t := int(info["t"])
			var b := int(info["b"])
			var v := VBoxContainer.new()
			v.add_theme_constant_override("separation", _fs(6))
			v.add_child(_lab_c("目标分 %s　·　%s" % [Rogue.nfmt(int(info["target"])), str(RogueDefs.BLIND_SUB[b])], _fs(15), C_INK, true))
			if b == 2:
				var neg: Dictionary = info["neg"]
				v.add_child(_lab_c("劫 · %s：%s" % [str(neg["n"]), str(neg["text"])], _fs(13), C_BAD, true))
			else:
				v.add_child(_lab_c("过关 +%d 金币，进商店购物" % int(info["coin"]), _fs(11), C_DIM, true))
			if bool(R.get("daily", false)) and R.has("dailyPos") and R.has("dailyNeg"):
				v.add_child(_lab_c("天时 · %s：%s　｜　天罚 · %s：%s" % [str(R["dailyPos"]["id"]), str(R["dailyPos"]["text"]), str(R["dailyNeg"]["id"]), str(R["dailyNeg"]["text"])], _fs(11), C_GOLD2, true))
			var btns: Array = [{"t": "开始这一关", "fn": _on_rogue_begin_blind, "cls": "primary"}]
			if b != 2:
				btns.append({"t": "跳过 · 换 1 符箓", "fn": _on_rogue_skip, "cls": "ghost"})
			_modal("第 %d 大轮 · %s" % [t + 1, str(RogueDefs.BLIND_NAME[b])], v, btns)

		"skip_reward":
			var tl: Dictionary = p["t"]
			var v := VBoxContainer.new()
			v.add_theme_constant_override("separation", _fs(6))
			v.add_child(_lab_c("绕过这一关：没有金币，换到一张符箓", _fs(12), C_INK2, true))
			v.add_child(_lab_c("%s · %s" % [str(tl["n"]), str(tl["s"])], _fs(16), C_GOLD2))
			v.add_child(_lab_c(str(tl["text"]), _fs(13), C_INK, true))
			_modal("跳过 " + str(p.get("skipped_name", "")), v, [
				{"t": "用掉它", "fn": _on_rogue_skip_use, "cls": "primary"},
				{"t": "换成 8 金币", "fn": _on_rogue_skip_coins, "cls": "ghost"}
			])

		"clear_result":
			var passed_name: String = str(RogueDefs.BLIND_NAME[maxi(0, int(R["blind"]) - 1)])
			var v := VBoxContainer.new()
			v.add_theme_constant_override("separation", _fs(4))
			v.add_child(_lab_c("本关得分 %s / 目标 %s" % [Rogue.nfmt(int(B["score"])), Rogue.nfmt(int(B["target"]))], _fs(14), C_INK, true))
			v.add_child(_lab_c("通关金币 +%d" % int(p.get("base", 0)), _fs(12), C_INK2))
			if int(p.get("bonus", 0)) > 0:
				v.add_child(_lab_c("节令牌与遗物 +%d" % int(p["bonus"]), _fs(12), C_INK2))
			v.add_child(_lab_c("利息（每 5 金币 +1，上限 %d）+%d" % [Rogue.interest_cap(), int(p.get("interest", 0))], _fs(12), C_INK2, true))
			v.add_child(_lab_c("超额奖励 +%d" % int(p.get("over", 0)), _fs(12), C_INK2))
			v.add_child(_lab_c("共得 %d 金币　·　现有 %d" % [int(p.get("total", 0)), int(R["coins"])], _fs(14), C_GOLD2, true))
			_modal("第 %d 大轮 · %s 通过" % [int(R["tier"]) + 1, passed_name], v,
				[{"t": "进入商店", "fn": _on_rogue_open_shop, "cls": "primary"}])

		"cashout":
			var base_cleared: bool = bool(p.get("base_cleared", false))
			var v := VBoxContainer.new()
			v.add_theme_constant_override("separation", _fs(6))
			v.add_child(_lab_c(("基础 24 关已全通。可以收手结算，或踏入无尽。" if base_cleared else "这一轮的劫破了。见好就收，还是继续加注？"), _fs(13), C_INK2, true))
			v.add_child(_lab_c("已过 %d 关，抵达第 %d 大轮" % [int(R["blindsCleared"]), int(R["tier"]) + 1], _fs(12), C_INK, true))
			v.add_child(_lab_c("累计得分 %s，剩余金币 %d" % [Rogue.nfmt(int(R["totalScore"])), int(R["coins"])], _fs(12), C_INK, true))
			v.add_child(_lab_c("继续失败则本局结束。", _fs(11), C_DIM, true))
			_modal(("破局 · 24 关全通" if base_cleared else "第 %d 大轮 · 劫已破" % (int(R["tier"]) + 1)), v, [
				{"t": "收手结算", "fn": _on_rogue_cashout, "cls": "primary"},
				{"t": "踏入无尽" if base_cleared else "继续加注", "fn": _on_rogue_continue, "cls": "normal"}
			])

		"relic":
			var opts: Array = p["options"]
			var v := VBoxContainer.new()
			v.add_theme_constant_override("separation", _fs(6))
			v.add_child(_lab_c("遗物为全局被动，最多 4 件", _fs(11), C_DIM, true))
			var btns: Array = []
			for i in range(opts.size()):
				var r: Dictionary = opts[i]
				btns.append({"t": "%s：%s" % [str(r["n"]), str(r["text"])], "fn": _on_rogue_pick_relic.bind(i), "cls": "primary"})
			btns.append({"t": "都不要", "fn": _on_rogue_pick_relic.bind(-1), "cls": "ghost"})
			_modal("劫已破 · 收一件遗物", v, btns)

		"tier_done":
			var v := VBoxContainer.new()
			v.add_theme_constant_override("separation", _fs(6))
			v.add_child(_lab_c("本轮三关已通过，去商店花掉金币吧。", _fs(13), C_INK2, true))
			_modal("第 %d 大轮走完" % (int(R["tier"]) + 1), v, [{"t": "进入商店", "fn": _on_rogue_enter_shop, "cls": "primary"}])

		"shop":
			_modal("商店 · 第 %d 大轮" % (int(R["tier"]) + 1), _build_shop_body(), [
				{"t": "刷新（%d 金币）" % int(R["rerollCost"]), "fn": _on_rogue_reroll, "cls": "normal", "disabled": int(R["coins"]) < int(R["rerollCost"])},
				{"t": "下一关", "fn": _on_rogue_leave_shop, "cls": "primary"}
			])

		"end":
			_show_rogue_end(p)

		_:
			pass


func _show_rogue_end(p: Dictionary) -> void:
	var R: Dictionary = Rogue.R
	var win: bool = bool(p.get("win", false))
	var tier_i: int = int(p.get("tier", 1))
	var blinds_n := int(R["blindsCleared"])
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", _fs(5))
	v.add_child(_lab_c(str(p.get("body1", "")), _fs(13), C_INK2, true))
	var lines: Array = [
		"抵达 第 %d 大轮 · %s" % [tier_i, str(RogueDefs.BLIND_NAME[int(R["blind"])])],
		"累计得分 %s，单次最高 %s" % [Rogue.nfmt(int(R["totalScore"])), Rogue.nfmt(int(R["bestPlay"]))],
		"剩余金币 %d，节令牌 %d 张" % [int(R["coins"]), R["jokers"].size()],
		"通过关卡 %d%s" % [blinds_n, ("（基础 24 关 + 无尽 %d 关）" % maxi(0, blinds_n - 24)) if win else ""]
	]
	for s in lines:
		v.add_child(_lab_c(s, _fs(13), C_INK, true))
	if R["bestHand"] != null and R["bestHand"] is Dictionary:
		var bh: Dictionary = R["bestHand"]
		var hs: Array = bh.get("hands", [])
		var cn: Array = []
		for c in bh.get("cards", []):
			cn.append(str(c.get("name", "")))
		v.add_child(_lab_c("最得意的一手：%s　%s" % [" · ".join(hs) if hs.size() > 0 else "散牌", "、".join(cn)], _fs(11), C_GOLD2, true))
	v.add_child(_lab_c("成绩计入" + ("每日挑战榜" if bool(R.get("daily", false)) else "无尽榜"), _fs(11), C_DIM, true))
	_modal(str(p.get("head", "")), v, [
		{"t": "再来一局", "fn": _on_rogue_again, "cls": "primary"},
		{"t": "返回菜单", "fn": _on_rogue_quit, "cls": "ghost"},
		{"t": "战报 · 复盘", "fn": _on_rogue_last_replay, "cls": "normal", "hidden": true},
		{"t": "复制战绩", "fn": _on_rogue_copy_summary, "cls": "normal", "hidden": true},
		{"t": "复制挑战链接", "fn": _on_rogue_copy_link, "cls": "normal", "hidden": true}
	])


# ---------- 衍时纪：按钮处理 ----------
func _on_rogue_begin_blind() -> void:
	Rogue.begin_blind()
	_render()


func _on_rogue_skip() -> void:
	Rogue.skip_blind()
	_render()


func _on_rogue_skip_use() -> void:
	Rogue.skip_reward_use()
	_render()


func _on_rogue_skip_coins() -> void:
	Rogue.skip_reward_coins()
	_render()


func _on_rogue_open_shop() -> void:
	Rogue.open_shop()
	_render()


func _on_rogue_enter_shop() -> void:
	Rogue.enter_shop_after_tier()
	_render()


func _on_rogue_leave_shop() -> void:
	Rogue.leave_shop()
	_render()


func _on_rogue_reroll() -> void:
	Rogue.reroll_shop()
	_render()


func _on_rogue_cashout() -> void:
	Rogue.cashout_end()
	_render()


func _on_rogue_continue() -> void:
	Rogue.cashout_continue()
	_render()


func _on_rogue_pick_relic(i: int) -> void:
	Rogue.pick_relic(i)
	_render()


func _on_rogue_play() -> void:
	Rogue.play_cards()
	_render()


func _on_rogue_discard() -> void:
	Rogue.discard_cards()
	_render()


func _on_rogue_again() -> void:
	var was_daily: bool = bool(Rogue.R.get("daily", false))
	_close_modal(false)
	_enter_rogue(was_daily)


func _on_rogue_quit() -> void:
	_table_gen += 1
	_close_modal(false)
	Rogue.R = {}
	Rogue.B = {}
	Rogue.SHOP = {}
	Rogue.pending = {}
	Rogue.last_msg = ""
	Replay.cur = null
	_go_menu()


func _on_rogue_copy_link() -> void:
	if not Rogue.has_run():
		return
	var link := "%s?seed=%d&mode=%d" % [SHARE_BASE, int(Rogue.R["seed"]), 4 if bool(Rogue.R["daily"]) else 3]
	DisplayServer.clipboard_set(link)
	_toast("已复制挑战链接 ✓")


func _on_rogue_copy_summary() -> void:
	if not Rogue.has_run():
		return
	var R: Dictionary = Rogue.R
	var tier_i := int(R["tier"]) + 1
	var lines: Array = [
		"《衍时纪 · 朔望新章》" + ("每日挑战" if bool(R["daily"]) else "无尽 · 衍时纪"),
		"抵达 第 %d 大轮 · %s" % [tier_i, str(RogueDefs.BLIND_NAME[int(R["blind"])])],
		"累计得分 %s　·　单次最高 %s" % [Rogue.nfmt(int(R["totalScore"])), Rogue.nfmt(int(R["bestPlay"]))],
		"通过关卡 %d　·　剩余金币 %d" % [int(R["blindsCleared"]), int(R["coins"])],
		"种子 %d" % int(R["seed"])
	]
	DisplayServer.clipboard_set("\n".join(lines))
	_toast("已复制战绩 ✓")


func _on_rogue_last_replay() -> void:
	var run: Variant = Replay.last()
	if run == null or not (run is Dictionary):
		_toast("还没有战报")
		return
	_show_replay_run(run, 1)


# ---------- 商店 ----------
func _rogue_item(title: String, badge: String, desc: String, footer: String, afford: bool, on_click: Callable, gone: bool = false) -> Control:
	var p := PanelContainer.new()
	if gone:
		p.add_theme_stylebox_override("panel", _sb(Color("#f4efe2"), C_LINE, 1.2, 10, 8, 6))
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var gl := _lab(footer, _fs(11), C_DIM)
		gl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		gl.custom_minimum_size = Vector2(_fs(76 if _compact else 96), 0)
		p.add_child(gl)
		return p
	var w := _fs(150 if _compact else 194)
	p.add_theme_stylebox_override("panel", _sb(Color("#fffbf0") if afford else Color("#f7f2e6"), C_LINE2 if afford else C_LINE, 1.4, 10, 9, 7))
	if afford and on_click.is_valid():
		p.mouse_filter = Control.MOUSE_FILTER_STOP
		p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		p.gui_input.connect(func(ev: InputEvent) -> void:
			if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
				on_click.call())
	else:
		p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var head := HFlowContainer.new()
	head.alignment = FlowContainer.ALIGNMENT_CENTER
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	head.add_theme_constant_override("h_separation", _fs(5))
	head.add_theme_constant_override("v_separation", _fs(2))
	head.add_child(_lab_c(title, _fs(12), C_INK))
	if badge != "":
		head.add_child(_chip(badge, C_GOLD_SOFT, Color("#d9b95f"), C_GOLD2))
	v.add_child(head)
	if desc != "":
		var dl := _lab_c(desc, _fs(10), C_INK2, true)
		dl.custom_minimum_size = Vector2(w, 0)
		v.add_child(dl)
	if footer != "":
		v.add_child(_lab_c(footer, _fs(11), C_GOLD2 if afford else C_BAD))
	p.custom_minimum_size = Vector2(w, 0)
	return p


func _shop_section(parent: VBoxContainer, title: String, items: Array) -> void:
	parent.add_child(_lab_c(title, _fs(12), C_GOLD2))
	var flow := HFlowContainer.new()
	flow.alignment = FlowContainer.ALIGNMENT_CENTER
	flow.add_theme_constant_override("h_separation", _fs(6))
	flow.add_theme_constant_override("v_separation", _fs(6))
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for it in items:
		flow.add_child(it)
	parent.add_child(flow)


func _build_shop_body() -> Control:
	var R: Dictionary = Rogue.R
	var SH: Dictionary = Rogue.SHOP
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", _fs(8))
	v.add_child(_lab_c("金币 %d　·　令牌 %d / %d　·　出 %d　弃 %d　·　手牌 %d" % [
		int(R["coins"]), R["jokers"].size(), int(R["jokerMax"]), int(R["playsMax"]), int(R["discardsMax"]), int(R["handMax"])], _fs(11), C_INK2, true))

	var its: Array = []
	for i in range(SH["jokers"].size()):
		var def: Variant = SH["jokers"][i]
		if def == null:
			its.append(_rogue_item("", "", "", "已售出", true, Callable(), true))
			continue
		var d: Dictionary = def
		var cost: int = Rogue.joker_cost(d)
		var rar: Dictionary = RogueDefs.RARITY[int(d["r"])]
		its.append(_rogue_item("%s · %s" % [str(d["n"]), str(d["s"])], str(rar["n"]), str(d["text"]),
			"%d 金币" % cost, int(R["coins"]) >= cost, _on_shop_buy_joker.bind(i)))
	_shop_section(v, "节令牌", its)

	its = []
	for i in range(SH["talismans"].size()):
		var tv: Variant = SH["talismans"][i]
		if tv == null:
			its.append(_rogue_item("", "", "", "已用掉", true, Callable(), true))
			continue
		var t: Dictionary = tv
		var tcost: int = Rogue.scale_cost(int(t["cost"]))
		its.append(_rogue_item("%s · %s" % [str(t["n"]), str(t["s"])], "一次性", str(t["text"]),
			"%d 金币" % tcost, int(R["coins"]) >= tcost, _on_shop_buy_talisman.bind(i)))
	_shop_section(v, "符箓（一次性）", its)

	its = []
	if SH["upgrades"].is_empty():
		its.append(_rogue_item("", "", "", "这一类都强化满了", true, Callable(), true))
	for name in SH["upgrades"]:
		var lv: int = int(R["up"].get(name, 0))
		var ucost: int = Rogue.scale_cost(40 + 25 * lv)
		its.append(_rogue_item("%s 谱" % str(name), "Lv.%d → %d" % [lv, lv + 1],
			"这个牌型：底分 +%d，倍率 +%s" % [RogueDefs.UP_TIME, Rogue.fmt_mult(RogueDefs.UP_MULT)],
			"%d 金币" % ucost, int(R["coins"]) >= ucost, _on_shop_buy_upgrade.bind(str(name))))
	_shop_section(v, "牌型强化（永久）", its)

	its = []
	if SH.get("voucher") == null:
		its.append(_rogue_item("", "", "", "这一轮的券卖完了", true, Callable(), true))
	else:
		var vch: Dictionary = SH["voucher"]
		var vcost: int = Rogue.scale_cost(int(vch["cost"]))
		its.append(_rogue_item(str(vch["n"]), "永久", str(vch["text"]), "%d 金币" % vcost, int(R["coins"]) >= vcost, _on_shop_buy_voucher))
	_shop_section(v, "优惠券（永久）", its)

	its = []
	if R["jokers"].is_empty():
		its.append(_rogue_item("", "", "", "还没有节令牌", true, Callable(), true))
	for i in range(R["jokers"].size()):
		var jd: Dictionary = R["jokers"][i]["def"]
		var sell: int = int(RogueDefs.RARITY[int(jd["r"])]["sell"])
		its.append(_rogue_item("%s · %s" % [str(jd["n"]), str(jd["s"])], str(RogueDefs.RARITY[int(jd["r"])]["n"]), str(jd["text"]),
			"卖出 +%d" % sell, true, _on_shop_sell_joker.bind(i)))
	_shop_section(v, "手上的节令牌", its)
	return v


func _on_shop_buy_joker(i: int) -> void:
	Rogue.buy_joker(i)
	_render()


func _on_shop_buy_talisman(i: int) -> void:
	Rogue.buy_talisman(i)
	_render()


func _on_shop_buy_upgrade(name: String) -> void:
	Rogue.buy_upgrade(name)
	_render()


func _on_shop_buy_voucher() -> void:
	Rogue.buy_voucher()
	_render()


func _on_shop_sell_joker(i: int) -> void:
	Rogue.sell_joker(i)
	_render()


# ---------- 手牌 / 牌堆 查看 ----------
func _chip_flow(cards: Array) -> Control:
	var f := HFlowContainer.new()
	f.alignment = FlowContainer.ALIGNMENT_CENTER
	f.add_theme_constant_override("h_separation", _fs(4))
	f.add_theme_constant_override("v_separation", _fs(4))
	f.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for c in cards:
		var col := Color("#3f8050")
		match str(c.get("season", "")):
			"夏": col = Color("#bc5236")
			"秋": col = Color("#ad7d1e")
			"冬": col = Color("#3f6389")
		if str(c.get("type", "")) == "节日":
			col = C_GOLD2
		var ds: Array = []
		for d in c.get("digits", []):
			ds.append(str(int(d)))
		f.add_child(_chip("%s %s" % [str(c.get("name", "")), "·".join(ds)], C_CARD, col, col))
	return f


func _show_rogue_cards() -> void:
	var B: Dictionary = Rogue.B
	if B.is_empty():
		return
	var rest: Array = B["deck"].slice(int(B["ptr"]))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", _fs(5))
	v.add_child(_lab("手上 %d 张　·　牌堆剩余 %d 张　·　本关已翻出 %d 张" % [B["hand"].size(), rest.size(), int(B["ptr"])], _fs(12), C_INK2, true))
	v.add_child(_lab("手上的牌", _fs(12), C_GOLD2))
	v.add_child(_chip_flow(B["hand"]))
	v.add_child(_lab("牌堆还剩（按抽牌顺序）", _fs(12), C_GOLD2))
	if rest.size() > 0:
		v.add_child(_chip_flow(rest))
	else:
		v.add_child(_lab("牌堆已空，下次抽牌会重新洗过。", _fs(11), C_DIM))
	_modal("手牌 · 牌堆", v, [{"t": "知道了", "fn": _close_modal.bind(true), "cls": "primary"}])


# ---------- 规则（衍时纪） ----------
func _grid_table(head: Array, rows: Array) -> Control:
	var p := _panel(Color("#fffdf7"), C_LINE, 8, 5, 1.0)
	var g := GridContainer.new()
	g.columns = head.size()
	g.add_theme_constant_override("h_separation", _fs(10))
	g.add_theme_constant_override("v_separation", _fs(2))
	for h in head:
		g.add_child(_lab(str(h), _fs(11), C_GOLD2))
	for row in rows:
		for cell in row:
			g.add_child(_lab(str(cell), _fs(11), C_INK2))
	p.add_child(g)
	return p


func _show_rogue_rules() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", _fs(5))
	v.add_child(_lab("30 秒上手", _fs(15), C_GOLD2))
	for t in [
		"1. 点选 1–5 张手牌，按「打出」。得分 ＝ 底分 × 倍率 × 令牌倍率。",
		"2. 每关只有 4 次出牌，打到目标分就过关，打不到就结束。",
		"3. 过关拿金币，进商店买节令牌，让后面的每一手更值钱。"]:
		v.add_child(_lab(t, _fs(13), C_INK, true))

	v.add_child(_lab("一、这一关怎么打", _fs(14), C_GOLD2))
	for t in [
		"没有对手，只有你、目标分和有限的出牌次数。全程 8 个大轮 × 3 关 ＝ 24 关，每轮依次是 小关 → 大关 → 劫（Boss 关，多一条限制）。每过一关发金币并进商店；一局结束时，买到的所有东西清零重来。",
		"出牌：选 1–5 张打出去，立刻得分，并补进新牌。",
		"弃牌：选 1–5 张扔掉换新的，不得分，纯粹换手牌。",
		"手牌：查看手上和牌堆里的牌，不会改变你当前的选择。",
		"选牌时下方会实时预览这一手的得分，先比一比再决定打哪几张。"]:
		v.add_child(_lab(t, _fs(12), C_INK2, true))

	v.add_child(_lab("二、分数怎么算：底分 × 倍率 × 令牌倍率", _fs(14), C_GOLD2))
	for t in [
		"一手牌能同时成立好几种牌型，成立的全部一起算分，不是只挑最大的一种。",
		"底分 ＝ 打出的数字之和 ＋ 各牌型的底分 ＋ 令牌加的底分（全是加法）",
		"倍率 ＝ 1 ＋ 各牌型的倍率 ＋ 令牌加的倍率（先把这些倍率相加）",
		"令牌倍率 ＝ 令牌写的「×N」逐个连乘；没有触发时就是 ×1",
		"总分 ＝ 底分 × 倍率 × 令牌倍率",
		"想拿高分主要靠叠倍率：底分只是地板，倍率与令牌倍率才决定这手牌能翻多大。"]:
		v.add_child(_lab(t, _fs(12), C_INK2, true))

	v.add_child(_lab("三、牌型与分值", _fs(14), C_GOLD2))
	v.add_child(_lab("牌型给出两样东西：底分（加进去）和倍率（乘上去）。带 ★ 的是稀有牌型，只有打满 5 张才判定；其余牌型任意张数都能成立。", _fs(12), C_INK2, true))
	var rows: Array = []
	for n in Data.POKER_ORDER:
		var st: Dictionary = Data.SCORE_TABLE[n]
		rows.append([("★ " if bool(st.get("rare", false)) else "") + str(n), str(int(st["time"])), Rogue.fmt_mult(float(st["mult"])), str(st.get("p", ""))])
	v.add_child(_grid_table(["牌型", "底分", "倍率", "出现率"], rows))
	v.add_child(_lab("出现率只是「这副牌里有多难得」的参考。注意它和普通扑克不一样：这里顺子比四条更难得，所以分值也更高。", _fs(11), C_DIM, true))

	v.add_child(_lab("四、稀有牌型：一手翻几百倍", _fs(14), C_GOLD2))
	for t in [
		"打满 5 张时，牌面会摊出十几个数字，而数字只有 0–12 这 13 种，重复非常多。所以下面这些「看起来很夸张」的牌型，其实是可以主动去凑的：",
		"九同 / 八同 / 七同：同一个数字出现 ≥9 / 8 / 7 次",
		"十三 / 十二 / 十一连顺：数字能连成对应长度的一串",
		"十连 / 九连 / 八连同花顺：同一季里连出对应长度的一串",
		"十三花：13 个数字同属一季",
		"关键：稀有牌型会「一族连档」。成立九同，八同、七同也一起成立，倍率叠着算。比如 九同 ＋ 八同 ＋ 七同 ＝ 倍率 +86，还没算其他牌型和令牌。",
		"想把它翻成天文数字，就配专门吃稀有牌型的令牌：重楼（同数档连乘）、极数（每种稀有 ×2）、周天（数字覆盖 ×8）、八音 / 问鼎（牌型越多越好）。"]:
		v.add_child(_lab(t, _fs(12), C_INK2, true))

	v.add_child(_lab("五、节令牌与商店", _fs(14), C_GOLD2))
	v.add_child(_lab("节令牌是常驻被动：买到后排在上方，每次出牌都会触发。最多带 5 张（优惠券可加到 8 张），想换新的先卖旧的，卖出价是买价的一半。", _fs(12), C_INK2, true))
	var rrows: Array = []
	var rn := ["普通", "罕见", "稀有", "传说"]
	var rfeat := ["加底分、给金币", "条件倍率", "成型流派的核心", "很强，但常带代价"]
	for i in range(RogueDefs.RARITY.size()):
		var rr: Dictionary = RogueDefs.RARITY[i]
		rrows.append([str(rr["n"]), "%d 金币" % int(rr["cost"]), "%d 金币" % int(rr["sell"]), rfeat[i]])
	v.add_child(_grid_table(["稀有度", "售价", "卖出", "特点"], rrows))
	for t in [
		"每家商店的第三格必出稀有或传说。前期买不起很正常，攒钱拿下一张核心令牌，通常比见便宜就买更划算。",
		"符箓：一次性，买了立刻生效，比如加一次出牌、本关倍率 ×1.5。",
		"牌型强化：本局永久提高某个牌型的底分与倍率，最多 3 级。只卖普通牌型，适合专心堆一种。",
		"优惠券：本局永久改规则，比如令牌上限 +1、出牌次数 +1。",
		"遗物：每打赢一个劫，三选一，最多带 4 件，都是小幅加强。"]:
		v.add_child(_lab(t, _fs(12), C_INK2, true))

	v.add_child(_lab("六、金币怎么来", _fs(14), C_GOLD2))
	for t in [
		"通关金币：第 1 大轮 32，之后每轮递增（45 / 60 / 78 / 100 / 126 / 158 / 195）。",
		"利息：结算时手上每 5 金币多给 1 金币，上限 5（丰年券、算筹能提高上限）。",
		"超额奖励：得分超出目标越多，最多再拿 8 金币。",
		"元宵 · 灯市、市集 · 丰穰、铜壶 等令牌与遗物也会额外发金币。"]:
		v.add_child(_lab(t, _fs(12), C_INK2, true))

	v.add_child(_lab("七、劫（Boss 关）", _fs(14), C_GOLD2))
	v.add_child(_lab("每轮第 3 关是劫，固定附加一条限制。它不直接扣你的分，而是逼你这一关换打法：", _fs(12), C_INK2, true))
	var nrows: Array = []
	for i in range(RogueDefs.NEGS.size()):
		var ng: Dictionary = RogueDefs.NEGS[i]
		nrows.append(["第 %d 轮" % (i + 1), str(ng["n"]), str(ng["text"])])
	v.add_child(_grid_table(["大轮", "劫", "限制"], nrows))

	v.add_child(_lab("八、目标分为什么越来越离谱", _fs(14), C_GOLD2))
	v.add_child(_lab("目标分每大轮整体抬高约 2.6 倍，轮内三关也一关比一关高。只靠底分是追不上的，必须一边打一边把倍率滚起来。", _fs(12), C_INK2, true))
	var trows: Array = []
	for i in range(RogueDefs.TIER_TARGET.size()):
		var tr: Array = RogueDefs.TIER_TARGET[i]
		trows.append(["第 %d 轮" % (i + 1), Rogue.nfmt(int(tr[0])), Rogue.nfmt(int(tr[1])), Rogue.nfmt(int(tr[2]))])
	v.add_child(_grid_table(["大轮", "小关", "大关", "劫"], trows))
	v.add_child(_lab("走完基础 8 大轮（24 关）之后进入「无尽」：目标分继续按同样的曲线指数加码、不再封顶。每打完一轮的劫，都可以在「收手结算」和「继续加注」之间选一次 —— 收手就按当前进度结算，继续则带着现有构筑冲更难的一轮，一旦打不到目标就前功尽弃。", _fs(12), C_INK2, true))

	v.add_child(_lab("九、牌面与数字", _fs(14), C_GOLD2))
	for t in [
		"整副牌 36 张：二十四节气 ＋ 十二节日，春 / 夏 / 秋 / 冬 就是花色。月号是 1–12 的完整数字（10 就是 10，不拆成 1 和 0），日号逐位拆开，所以一张牌给出 2–4 个数字，范围是 0–12。",
		"节日牌额外送 1 个万能数字，可以当成 0–12 里的任意一个，一手最多算 2 个。顺子是 0–12 里的任意 5 连，8-9-10-11-12 也算。"]:
		v.add_child(_lab(t, _fs(12), C_INK2, true))

	_modal("无尽 · 衍时纪 · 玩法规则", v, [{"t": "知道了", "fn": _close_modal.bind(true), "cls": "primary"}])


# ---------- 每日挑战入口 ----------
func _show_daily_entry() -> void:
	var d: Dictionary = Daily.today()
	var date_s := str(d["date"])
	var done: Variant = Daily.played(date_s)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", _fs(6))
	v.add_child(_lab("日期 %s　·　同一套固定条件，所有玩家一致；每人每天只有第一次成绩有效。" % date_s, _fs(12), C_INK2, true))
	var cf := HFlowContainer.new()
	cf.add_theme_constant_override("h_separation", _fs(6))
	cf.add_theme_constant_override("v_separation", _fs(4))
	cf.add_child(_chip("天时 · %s：%s" % [str(d.get("pos", "")), str(d.get("posText", ""))], Color("#eef7ee"), Color("#9cc4a4"), C_GOOD))
	cf.add_child(_chip("天罚 · %s：%s" % [str(d.get("neg", "")), str(d.get("negText", ""))], Color("#fbeae5"), Color("#d9a294"), C_BAD))
	v.add_child(cf)
	v.add_child(_lab("当前连胜 %d 天　·　最长连胜 %d 天" % [Daily.streak(), Daily.best_streak()], _fs(12), C_INK2, true))
	var btns: Array = []
	if done != null and done is Dictionary:
		var rs: Dictionary = done
		v.add_child(_lab("今日已挑战", _fs(14), C_GOLD2))
		var lines: Array = [
			"抵达 第 %d 大轮 · %s" % [int(rs.get("tier", 0)) + 1, str(RogueDefs.BLIND_NAME[clampi(int(rs.get("blind", 0)), 0, 2)])],
			"累计得分 %s　·　剩余金币 %d" % [Rogue.nfmt(int(rs.get("totalScore", 0))), int(rs.get("coins", 0))],
			"通过关卡 %d　·　%s" % [int(rs.get("blindsCleared", 0)), "通关收手" if bool(rs.get("win", false)) else "止步"]
		]
		for s in lines:
			v.add_child(_lab(s, _fs(13), C_INK, true))
		btns.append({"t": "关闭", "fn": _close_modal.bind(true), "cls": "primary"})
	else:
		btns.append({"t": "取消", "fn": _close_modal.bind(true), "cls": "ghost"})
		btns.append({"t": "开始今日挑战", "fn": _on_daily_start, "cls": "primary"})
	_modal("每日挑战 · 衍时纪", v, btns)


func _on_daily_start() -> void:
	_enter_rogue(true)


# ---------- 成就 ----------
func _show_achievements() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", _fs(5))
	v.add_child(_lab("已解锁 %d / %d　·　成长分 %d" % [Ach.count(), Ach.LIST.size(), Ach.growth_score()], _fs(13), C_GOLD2, true))
	var st: Dictionary = Ach.stats
	v.add_child(_lab("对局 %d　·　赢下回合 %d　·　最高金币 %d" % [
		int(st.get("games", 0)), int(st.get("roundsWon", 0)), int(st.get("bestCoins", 0))], _fs(11), C_DIM, true))
	v.add_child(_lab("赌命 %d　·　出千 %d　·　爆点 %d　·　最佳牌型分 %d" % [
		int(st.get("lifeWins", 0)), int(st.get("cheats", 0)), int(st.get("busts", 0)), int(st.get("bestScore", 0))], _fs(11), C_DIM, true))
	if Ach.follow_gift_on():
		v.add_child(_lab("关注回馈已领取：限定节令牌「观天」已加入商店牌池。", _fs(11), C_GOOD, true))
	for a in Ach.LIST:
		var got: bool = Ach.is_unlocked(str(a["id"]))
		var p := _panel(Color("#fffbf0") if got else Color("#f4efe2"), C_GOLD if got else C_LINE, 9, 6, 1.6 if got else 1.0)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", _fs(6))
		p.add_child(h)
		var mk := _lab("✓" if got else "·", _fs(13), C_GOLD if got else C_DIM)
		mk.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		h.add_child(mk)
		var tv := VBoxContainer.new()
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tv.add_theme_constant_override("separation", 0)
		h.add_child(tv)
		tv.add_child(_lab(str(a["name"]), _fs(13 if got else 12), C_INK if got else C_DIM))
		tv.add_child(_lab(str(a["desc"]), _fs(11), C_INK2 if got else C_DIM, true))
		v.add_child(p)
	_modal("我的成就", v, [{"t": "关闭", "fn": _close_modal.bind(true), "cls": "primary"}])


# ---------- 战报 · 复盘 ----------
func _show_reports() -> void:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", _fs(6))
	var runs: Array = Replay.list()
	if runs.is_empty():
		v.add_child(_lab("还没有战报。打完一局「衍时纪」后，这里会留下逐手记录。", _fs(12), C_DIM, true))
	else:
		v.add_child(_lab("最近 %d 局 · 每一步都是当时的快照" % runs.size(), _fs(11), C_DIM, true))
		for run in runs:
			if not (run is Dictionary):
				continue
			var rd: Dictionary = run
			var r: Dictionary = rd.get("result", {}) if rd.get("result") is Dictionary else {}
			var p := _panel(C_PAPER2, C_LINE, 10, 7)
			var h := HBoxContainer.new()
			h.add_theme_constant_override("separation", _fs(8))
			p.add_child(h)
			var tv := VBoxContainer.new()
			tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tv.add_theme_constant_override("separation", 1)
			h.add_child(tv)
			tv.add_child(_lab("%s　·　%s" % [str(rd.get("modeName", "")), Replay.fmt_time(rd.get("createdAt", ""))], _fs(12), C_INK, true))
			var sub := str(r.get("headline", "—"))
			var sc: Variant = r.get("score")
			if sc != null:
				sub += "　·　%s %s" % [str(r.get("scoreLabel", "成绩")), Rogue.nfmt(int(sc))]
			var steps_arr: Array = rd.get("steps", []) if rd.get("steps", []) is Array else []
			sub += "　·　%d 步" % steps_arr.size()
			tv.add_child(_lab(sub, _fs(11), C_INK2, true))
			h.add_child(_btn("复盘", _show_replay_run.bind(rd, 1), "primary", _fs(12), _fs(30)))
			v.add_child(p)
	_modal("战报 · 复盘", v, [{"t": "关闭", "fn": _close_modal.bind(true), "cls": "primary"}])


func _show_replay_run(run: Dictionary, idx: int = 1) -> void:
	var steps: Array = run.get("steps", []) if run.get("steps", []) is Array else []
	var r: Dictionary = run.get("result", {}) if run.get("result") is Dictionary else {}
	var n := steps.size()
	idx = clampi(idx, 1, maxi(1, n))
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", _fs(5))
	var dur := Replay.duration(run)
	v.add_child(_lab("%s　·　%s%s" % [str(run.get("modeName", "")), Replay.fmt_time(run.get("createdAt", "")), ("（" + dur + "）") if dur != "" else ""], _fs(12), C_INK2, true))
	var head := "结果：" + str(r.get("headline", "—"))
	var sc: Variant = r.get("score")
	if sc != null:
		head += "　·　" + str(r.get("scoreLabel", "成绩")) + " " + Rogue.nfmt(int(sc))
	v.add_child(_lab(head, _fs(13), C_INK, true))
	if n == 0:
		v.add_child(_lab("这局没有记录到步骤。", _fs(12), C_DIM))
	else:
		var s: Dictionary = steps[idx - 1]
		var box := _panel(C_PAPER2, C_LINE2, 10, 8)
		var bv := VBoxContainer.new()
		bv.add_theme_constant_override("separation", _fs(3))
		box.add_child(bv)
		var top := HFlowContainer.new()
		top.add_theme_constant_override("h_separation", _fs(5))
		top.add_theme_constant_override("v_separation", _fs(3))
		top.add_child(_chip("第 %d / %d 步" % [idx, n], C_GOLD_SOFT, Color("#d9b95f"), C_GOLD2))
		top.add_child(_chip(Replay.kind_label(str(s.get("k", "")))))
		if str(s.get("g", "")) != "":
			top.add_child(_chip(str(s["g"])))
		bv.add_child(top)
		bv.add_child(_lab(str(s.get("t", "")), _fs(14), C_INK, true))
		var cards: Array = s.get("cards", []) if s.get("cards", []) is Array else []
		if cards.size() > 0:
			var cf := HFlowContainer.new()
			cf.add_theme_constant_override("h_separation", _fs(4))
			cf.add_theme_constant_override("v_separation", _fs(3))
			for c in cards:
				cf.add_child(_chip("%s %s" % [str(c.get("n", "")), str(c.get("d", ""))], C_CARD, C_LINE2, C_INK))
			bv.add_child(cf)
		var hands: Array = s.get("hands", []) if s.get("hands", []) is Array else []
		if hands.size() > 0:
			bv.add_child(_lab("牌型：" + " · ".join(hands), _fs(12), C_GOLD2, true))
		if str(s.get("formula", "")) != "":
			bv.add_child(_lab(str(s["formula"]), _fs(12), C_INK, true))
		var lines: Array = s.get("lines", []) if s.get("lines", []) is Array else []
		if lines.size() > 0:
			var ls: Array = []
			for x in lines:
				ls.append("%s：%s" % [str(x.get("label", "")), str(x.get("value", ""))])
			bv.add_child(_lab("　｜　".join(ls), _fs(11), C_INK2, true))
		if s.get("best", null) != null and s["best"] is Dictionary and str(s["best"].get("text", "")) != "":
			bv.add_child(_lab("最优对比：" + str(s["best"]["text"]), _fs(11), C_GOLD2, true))
		if str(s.get("body", "")) != "":
			bv.add_child(_lab("说明：" + str(s["body"]), _fs(11), C_INK2, true))
		if str(s.get("note", "")) != "":
			bv.add_child(_lab("备注：" + str(s["note"]), _fs(11), C_DIM, true))
		if s.get("table", null) != null and s["table"] is Dictionary and s["table"].has("head"):
			bv.add_child(_grid_table(s["table"]["head"], s["table"]["rows"]))
		v.add_child(box)
	var btns: Array = []
	btns.append({"t": "上一步", "fn": _show_replay_run.bind(run, idx - 1), "cls": "normal", "disabled": idx <= 1})
	btns.append({"t": "下一步", "fn": _show_replay_run.bind(run, idx + 1), "cls": "normal", "disabled": idx >= n})
	btns.append({"t": "导出 JSON", "fn": _export_replay.bind(run, "json"), "cls": "normal"})
	btns.append({"t": "导出 Markdown", "fn": _export_replay.bind(run, "md"), "cls": "normal"})
	btns.append({"t": "返回列表", "fn": _show_reports, "cls": "primary"})
	_modal("战报 · " + str(run.get("modeName", "")), v, btns)


func _export_replay(run: Dictionary, fmt: String) -> void:
	var text := Replay.to_json(run) if fmt == "json" else Replay.to_markdown(run)
	var fname := Replay.file_name(run, fmt)
	var saved := ""
	var f := FileAccess.open("user://" + fname, FileAccess.WRITE)
	if f != null:
		f.store_string(text)
		f.close()
		saved = "，并存到 user://" + fname
	DisplayServer.clipboard_set(text)
	_toast("已导出「%s」并复制到剪贴板%s" % [fname, saved])


## 供测试使用：直接设置视口形态并重排（模拟真机窗口尺寸 = CSS 尺寸）
func debug_set_viewport(css: Vector2, inset: float) -> void:
	OS.set_environment("EVOLSOLA_CSS_SIZE", "%dx%d" % [int(css.x), int(css.y)])
	OS.set_environment("EVOLSOLA_TOP_INSET", str(inset))
	var w := get_window()
	if w != null and w.size != Vector2i(int(css.x), int(css.y)):
		w.size = Vector2i(int(css.x), int(css.y))
	_apply_responsive_mode()
	_top_inset = _compute_top_inset()
	_bottom_inset = _compute_bottom_inset()
	_render()
