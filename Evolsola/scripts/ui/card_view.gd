class_name CardView
extends Control
## 牌面控件：纯绘制、不接收输入（外层 Button / 面板负责点击）。

var card: Dictionary = {}
var mode_id := 1
var small := false
var badge := ""
var is_back := false
var is_empty := false
var _tex: Texture2D = null

const SEASON := {
	"春": {"edge": Color("#4e9463"), "bg": Color("#f2f9f3"), "text": Color("#3f8050"), "art": Color("#f3efe2")},
	"夏": {"edge": Color("#c96a4e"), "bg": Color("#fdf1ed"), "text": Color("#bc5236"), "art": Color("#f8ece6")},
	"秋": {"edge": Color("#c99a3a"), "bg": Color("#fdf6e6"), "text": Color("#ad7d1e"), "art": Color("#f8f1dc")},
	"冬": {"edge": Color("#5a82ab"), "bg": Color("#eef4fa"), "text": Color("#3f6389"), "art": Color("#e6f0f7")},
}
const C_GOLD := Color("#a8842c")
const C_GOLD2 := Color("#8a6a1c")
const C_INK := Color("#2f2a21")
const C_DIM := Color("#8b8272")
const C_CARD := Color("#fffefa")
const C_LINE2 := Color("#c8ba99")
const C_MOON := Color("#e9cd82")


static func dims(p_small: bool, compact: bool) -> Vector2:
	if compact:
		return Vector2(56, 98) if p_small else Vector2(78, 130)
	return Vector2(68, 120) if p_small else Vector2(92, 152)


func setup(c: Variant, p_mode := 1, p_small := false, p_badge := "", p_back := false, compact := false) -> void:
	is_back = p_back
	is_empty = (c == null) and not p_back
	mode_id = p_mode
	small = p_small
	badge = p_badge
	if not is_back and not is_empty:
		card = c
		var path := Data.card_art_path(str(card["name"]))
		if path != "" and ResourceLoader.exists(path):
			_tex = load(path)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = dims(small, compact)
	size = custom_minimum_size
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 4.0 or h < 4.0:
		return
	var font := get_theme_default_font()
	if is_back:
		_draw_back(w, h, font)
		return
	if is_empty:
		_draw_empty(w, h)
		return

	var season: String = str(card.get("season", "春"))
	var pal: Dictionary = SEASON.get(season, SEASON["春"])
	var festival: bool = str(card.get("type", "")) == "节日"
	var edge: Color = C_GOLD if festival else pal["edge"]
	var bg: Color = Color("#fff8e2") if festival else pal["bg"]
	var radius := int(w * 0.12)

	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.border_color = edge
	sb.set_border_width_all(2)
	draw_style_box(sb, Rect2(0, 0, w, h))

	var pad := 4.0 if small else 5.0
	var art_h := (h * 0.42) if not small else (h * 0.44)
	var art_rect := Rect2(pad, pad, w - pad * 2.0, art_h)
	if _tex != null:
		draw_texture_rect(_tex, art_rect, false)
	else:
		var ab := StyleBoxFlat.new()
		ab.bg_color = pal["art"]
		ab.set_corner_radius_all(int(radius * 0.6))
		draw_style_box(ab, art_rect)

	# 季序角标
	var ord_txt := ""
	if int(card.get("order", 0)) > 0:
		ord_txt = season + str(int(card["order"]))
	else:
		ord_txt = "彩"
	var ord_fs := int(clampf(w * 0.13, 8.0, 11.0))
	var ord_w := font.get_string_size(ord_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, ord_fs).x + 8.0
	var ord_rect := Rect2(pad + 2.0, pad + 2.0, ord_w, ord_fs + 5.0)
	var osb := StyleBoxFlat.new()
	osb.bg_color = Color(1, 0.996, 0.98, 0.92)
	osb.border_color = edge
	osb.set_border_width_all(1)
	osb.set_corner_radius_all(4)
	draw_style_box(osb, ord_rect)
	draw_string(font, Vector2(ord_rect.position.x + 4.0, ord_rect.position.y + ord_fs + 1.0), ord_txt,
		HORIZONTAL_ALIGNMENT_LEFT, -1, ord_fs, C_GOLD2 if festival else pal["text"])

	# 明/暗角标
	if badge != "":
		var b_fs := int(clampf(w * 0.13, 8.0, 11.0))
		var b_w := font.get_string_size(badge, HORIZONTAL_ALIGNMENT_LEFT, -1, b_fs).x + 10.0
		var b_rect := Rect2(w - b_w, 0, b_w, b_fs + 7.0)
		var bsb := StyleBoxFlat.new()
		bsb.bg_color = C_GOLD
		bsb.set_corner_radius_all(4)
		bsb.corner_radius_top_left = 0
		bsb.corner_radius_bottom_right = radius
		bsb.corner_radius_bottom_left = 6
		bsb.corner_radius_top_right = radius
		draw_style_box(bsb, b_rect)
		draw_string(font, Vector2(b_rect.position.x, b_rect.position.y + b_fs + 2.0), badge,
			HORIZONTAL_ALIGNMENT_CENTER, b_w, b_fs, Color.WHITE)

	var plain := mode_id == 1
	var y := art_rect.position.y + art_rect.size.y + (4.0 if small else 7.0)
	var name_fs := int(clampf(w * (0.19 if small else 0.2), 10.0, 19.0))
	var name_txt := str(card.get("name", ""))
	draw_string(font, Vector2(0, y + name_fs), name_txt, HORIZONTAL_ALIGNMENT_CENTER, w, name_fs, C_INK)
	y += name_fs + (2.0 if small else 3.0)

	if plain:
		var p_fs := int(clampf(w * 0.12, 8.0, 11.0))
		draw_string(font, Vector2(0, y + p_fs), ord_txt, HORIZONTAL_ALIGNMENT_CENTER, w, p_fs, C_GOLD2 if festival else pal["text"])
		y += p_fs + 2.0

	var date_fs := int(clampf(w * 0.115, 7.0, 10.5))
	var date_txt := str(card.get("sub", ""))
	draw_string(font, Vector2(0, y + date_fs), date_txt, HORIZONTAL_ALIGNMENT_CENTER, w, date_fs, C_DIM)
	y += date_fs + 2.0

	if not plain:
		# 数字药丸
		var d_arr: Array = []
		for v in card.get("digits", []):
			d_arr.append(str(int(v)))
		var d_txt := "·".join(d_arr)
		var d_fs := int(clampf(w * 0.135, 8.0, 14.0))
		var d_w := minf(w - pad * 2.0, font.get_string_size(d_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, d_fs).x + (10.0 if small else 14.0))
		var d_h := d_fs + 5.0
		var d_rect := Rect2((w - d_w) * 0.5, h - d_h - 4.0, d_w, d_h)
		var dsb := StyleBoxFlat.new()
		dsb.bg_color = Color("#f3e7c6")
		dsb.border_color = Color("#c8ba99")
		dsb.set_border_width_all(1)
		dsb.set_corner_radius_all(5)
		draw_style_box(dsb, d_rect)
		draw_string(font, Vector2(d_rect.position.x, d_rect.position.y + d_fs + 1.0), d_txt,
			HORIZONTAL_ALIGNMENT_CENTER, d_w, d_fs, Color("#5c4712"))


func _draw_empty(w: float, h: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = C_LINE2
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(int(w * 0.1))
	draw_style_box(sb, Rect2(0, 0, w, h))
	var font := get_theme_default_font()
	draw_string(font, Vector2(0, h * 0.55), "—", HORIZONTAL_ALIGNMENT_CENTER, w, int(w * 0.2), C_LINE2)


func _draw_back(w: float, h: float, font: Font) -> void:
	var radius := int(w * 0.12)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#141b2e")
	sb.border_color = Color("#3a4769")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(radius)
	draw_style_box(sb, Rect2(0, 0, w, h))
	# 月相四点
	var cy := h * 0.78
	for i in range(4):
		var cx := w * (0.14 + 0.24 * i)
		var filled := i == 1 or i == 2
		draw_circle(Vector2(cx, cy), w * 0.035, C_MOON if filled else Color(0.914, 0.804, 0.51, 0.45))
	# 月轮
	var c := Vector2(w * 0.5, h * 0.46)
	draw_arc(c, w * 0.2, 0.0, TAU, 28, Color(0.914, 0.804, 0.51, 0.6), 1.5, true)
	draw_string(font, Vector2(0, c.y + w * 0.085), "衍", HORIZONTAL_ALIGNMENT_CENTER, w, int(w * 0.24), C_MOON)
