class_name CardView
extends Control
## 牌面控件：纯绘制、不接收输入（外层 Button / 面板负责点击）。
## 结构：圆角底托 + 插画（铺进拱窗）+ 即梦卡框（拱窗透明）+ 宋体牌名/季序角标/明暗角标/底部铭牌。
## FRAMES 里的几何来自 art/gothic/frames_layout.json（make_card_frames.py 生成）。

var card: Dictionary = {}
var mode_id := 1
var small := false
var badge := ""
var is_back := false
var is_empty := false
var _tex: Texture2D = null
var _frame: Texture2D = null

const CORNER := 0.048
const SERIF_FONT := preload("res://assets/fonts/NotoSerifSC-Card.woff2")
const FRAME_DIR := "res://assets/frames/"

const SEASON := {
	"春": {"edge": Color("#4e9463"), "text": Color("#3f8050")},
	"夏": {"edge": Color("#c96a4e"), "text": Color("#bc5236")},
	"秋": {"edge": Color("#c99a3a"), "text": Color("#ad7d1e")},
	"冬": {"edge": Color("#5a82ab"), "text": Color("#3f6389")},
}
const SEASON_KEY := {"春": "spring", "夏": "summer", "秋": "autumn", "冬": "winter"}
const FRAMES := {
	"spring": {"name_cy": 0.699, "plate_cy": 0.862, "plate_h": 0.120, "plate_w": 0.64, "art": [0.3125, 0.1478, 0.7037, 0.6190]},
	"summer": {"name_cy": 0.722, "plate_cy": 0.878, "plate_h": 0.112, "plate_w": 0.60, "art": [0.2620, 0.1322, 0.7386, 0.8389]},
	"autumn": {"name_cy": 0.700, "plate_cy": 0.860, "plate_h": 0.116, "plate_w": 0.64, "art": [0.2554, 0.1494, 0.7452, 0.6595]},
	"winter": {"name_cy": 0.778, "plate_cy": 0.884, "plate_h": 0.104, "plate_w": 0.62, "art": [0.2464, 0.1366, 0.7542, 0.7059]},
	"festival": {"name_cy": 0.776, "plate_cy": 0.870, "plate_h": 0.106, "plate_w": 0.60, "art": [0.2668, 0.1362, 0.7344, 0.6907]},
}
const C_GOLD := Color("#a8842c")
const C_GOLD2 := Color("#8a6a1c")
const C_INK := Color("#2f2a21")
const C_DIM := Color("#6e5f46")
const C_NUM := Color("#5c4712")
const C_CARD := Color("#f9f3e4")
const C_LINE2 := Color("#c8ba99")
const C_MOON := Color("#e9cd82")



static func dims(p_small: bool, compact: bool) -> Vector2:
	if compact:
		return Vector2(56, 84) if p_small else Vector2(78, 117)
	return Vector2(68, 102) if p_small else Vector2(92, 138)


func setup(c: Variant, p_mode := 1, p_small := false, p_badge := "", p_back := false, compact := false, p_size := Vector2.ZERO) -> void:
	is_back = p_back
	is_empty = (c == null) and not p_back
	mode_id = p_mode
	small = p_small
	badge = p_badge
	_tex = null
	_frame = null
	if is_back:
		_frame = _load_tex(FRAME_DIR + "card_back.png")
	elif not is_empty:
		card = c
		var path := Data.card_art_path(str(card["name"]))
		if path != "" and ResourceLoader.exists(path):
			_tex = load(path)
		_frame = _load_tex(FRAME_DIR + "frame_" + _frame_key() + ".png")
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	custom_minimum_size = p_size if p_size != Vector2.ZERO else dims(small, compact)
	size = custom_minimum_size
	queue_redraw()


func _frame_key() -> String:
	if str(card.get("type", "")) == "节日":
		return "festival"
	return str(SEASON_KEY.get(str(card.get("season", "春")), "spring"))


func _load_tex(p: String) -> Texture2D:
	if ResourceLoader.exists(p):
		return load(p) as Texture2D
	return null


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 4.0 or h < 4.0:
		return
	if is_back:
		_draw_back(w, h)
		return
	if is_empty:
		_draw_empty(w, h)
		return
	var season: String = str(card.get("season", "春"))
	var festival: bool = str(card.get("type", "")) == "节日"
	var lay: Dictionary = FRAMES.get(_frame_key(), FRAMES["spring"])

	# 1) 圆角底托 + 投影（卡框四角透明，露出这一层）
	_draw_base(w, h)

	# 2) 插画铺进拱窗（cover 裁切，不拉伸变形）
	var art: Array = lay["art"]
	var g := 0.012
	var dst := Rect2((float(art[0]) - g) * w, (float(art[1]) - g) * h,
		(float(art[2]) - float(art[0]) + g * 2.0) * w, (float(art[3]) - float(art[1]) + g * 2.0) * h)
	if _tex != null:
		_draw_art_cover(_tex, dst)
	else:
		var pal0: Dictionary = SEASON.get(season, SEASON["春"])
		draw_rect(dst, pal0["text"].lerp(Color("#f3ead2"), 0.82))

	# 3) 卡框；没有卡框素材时退化为素色纸底
	if _frame != null:
		draw_texture_rect(_frame, Rect2(0, 0, w, h), false)
	else:
		var pal1: Dictionary = SEASON.get(season, SEASON["春"])
		var fsb := StyleBoxFlat.new()
		fsb.bg_color = Color("#fbf6e8")
		fsb.border_color = C_GOLD if festival else pal1["edge"]
		fsb.set_border_width_all(2)
		fsb.set_corner_radius_all(int(round(w * CORNER)))
		draw_style_box(fsb, Rect2(0, 0, w, h))

	# 4) 文字层
	_draw_texts(w, h, lay, season, festival)


func _draw_base(w: float, h: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = C_CARD
	sb.set_corner_radius_all(int(round(w * CORNER)))
	sb.border_color = Color(0.55, 0.47, 0.32, 0.45)
	sb.set_border_width_all(1)
	sb.shadow_color = Color(0.24, 0.18, 0.08, 0.22)
	sb.shadow_size = maxi(1, int(round(w * 0.035)))
	sb.shadow_offset = Vector2(0, maxf(1.0, w * 0.02))
	draw_style_box(sb, Rect2(0, 0, w, h))


func _draw_art_cover(tex: Texture2D, dst: Rect2) -> void:
	var ts := tex.get_size()
	if ts.x <= 0.0 or ts.y <= 0.0 or dst.size.x <= 0.0 or dst.size.y <= 0.0:
		return
	var src_aspect := ts.x / ts.y
	var dst_aspect := dst.size.x / dst.size.y
	var src: Rect2
	if src_aspect > dst_aspect:
		var sw := ts.y * dst_aspect
		src = Rect2((ts.x - sw) * 0.5, 0, sw, ts.y)
	else:
		var sh := ts.x / dst_aspect
		src = Rect2(0, (ts.y - sh) * 0.5, ts.x, sh)
	draw_texture_rect_region(tex, dst, src)


func _text_w(font: Font, txt: String, fs: int) -> float:
	return font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


func _draw_at(font: Font, cx: float, cy: float, txt: String, fs: int, col: Color) -> void:
	var tw := _text_w(font, txt, fs)
	var asc := font.get_ascent(fs)
	var desc := font.get_descent(fs)
	var base := cy + (asc - desc) * 0.5 - fs * 0.035
	draw_string(font, Vector2(cx - tw * 0.5, base), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _draw_texts(w: float, h: float, lay: Dictionary, season: String, festival: bool) -> void:
	var sans := get_theme_default_font()
	var tf: Font = SERIF_FONT if SERIF_FONT != null else sans
	var pal: Dictionary = SEASON.get(season, SEASON["春"])

	# --- 牌名：落在绶带正面，字号受“绶带中心 → 铭牌上沿”的余量约束
	var name_txt := str(card.get("name", ""))
	var cy := float(lay["name_cy"]) * h
	var plate_top := (float(lay["plate_cy"]) - float(lay["plate_h"]) * 0.5) * h
	var avail := (plate_top - cy) * 0.92
	var nfs := maxi(6, int(floor(minf(w * 0.19, avail / 0.48))))
	while nfs > 6 and _text_w(tf, name_txt, nfs) > w * 0.56:
		nfs -= 1
	_draw_at(tf, w * 0.5, cy, name_txt, nfs, C_INK)

	# --- 左上：季序角标（彩 = 节日）
	var ord_txt := ""
	if int(card.get("order", 0)) > 0:
		ord_txt = season + str(int(card["order"]))
	else:
		ord_txt = "彩"
	var ofs := int(round(clampf(w * 0.125, 8.0, 11.0)))
	var padx := ofs * 0.40
	var pady := ofs * 0.26
	var tag_h := ofs + pady * 2.0
	var tag_w := _text_w(sans, ord_txt, ofs) + padx * 2.0
	var tx0 := w * 0.05
	var ty0 := h * 0.027
	var tsb := StyleBoxFlat.new()
	tsb.bg_color = Color(1.0, 0.988, 0.957, 0.94)
	tsb.border_color = C_GOLD if festival else pal["edge"]
	tsb.set_border_width_all(1)
	tsb.set_corner_radius_all(int(round(ofs * 0.36)))
	draw_style_box(tsb, Rect2(tx0, ty0, tag_w, tag_h))
	_draw_at(sans, tx0 + tag_w * 0.5, ty0 + tag_h * 0.5, ord_txt, ofs, C_GOLD2 if festival else pal["text"])

	# --- 右上：明 / 暗角标
	if badge != "":
		var btw := _text_w(sans, badge, ofs) + padx * 2.0
		var bx1 := w * 0.95
		var bsb := StyleBoxFlat.new()
		bsb.bg_color = C_GOLD
		bsb.set_corner_radius_all(int(round(ofs * 0.36)))
		draw_style_box(bsb, Rect2(bx1 - btw, ty0, btw, tag_h))
		_draw_at(sans, bx1 - btw * 0.5, ty0 + tag_h * 0.5, badge, ofs, Color.WHITE)

	# --- 底部铭牌：数字（非经典）或日期（经典）
	var plain := mode_id == 1
	var txt := ""
	var ps := 0.0
	if plain:
		txt = str(card.get("sub", ""))
		ps = clampf(w * 0.115, 7.0, 11.0)
	else:
		var d_arr: Array = []
		for v in card.get("digits", []):
			d_arr.append(str(int(v)))
		txt = "·".join(d_arr)
		ps = minf(w * 0.16, float(lay["plate_h"]) * h * 0.74)
	if txt == "":
		return
	var ph := float(lay["plate_h"]) * h
	var max_pw := float(lay["plate_w"]) * w
	var max_txt_w := max_pw - w * 0.12
	var pfs := maxi(5, int(round(ps)))
	while pfs > 5 and _text_w(tf, txt, pfs) > max_txt_w:
		pfs -= 1
	var tw := _text_w(tf, txt, pfs)
	var pw := minf(max_pw, tw + w * 0.16)
	var pcx := w * 0.5
	var pcy := float(lay["plate_cy"]) * h
	var rad := int(round(ph * 0.30))

	var sh := StyleBoxFlat.new()
	sh.bg_color = Color(0.42, 0.32, 0.16, 0.20)
	sh.set_corner_radius_all(rad)
	draw_style_box(sh, Rect2(pcx - pw * 0.5 + w * 0.008, pcy - ph * 0.5 + h * 0.007, pw, ph))

	var pb := StyleBoxFlat.new()
	pb.bg_color = Color(0.98, 0.953, 0.882, 0.96)
	pb.border_color = Color("#b08a34")
	pb.set_border_width_all(1)
	pb.set_corner_radius_all(rad)
	draw_style_box(pb, Rect2(pcx - pw * 0.5, pcy - ph * 0.5, pw, ph))

	var ins := maxf(1.4, w * 0.015)
	var ib := StyleBoxFlat.new()
	ib.bg_color = Color(0, 0, 0, 0)
	ib.border_color = Color(0.69, 0.54, 0.20, 0.5)
	ib.set_border_width_all(1)
	ib.set_corner_radius_all(maxi(1, rad - int(round(ins))))
	draw_style_box(ib, Rect2(pcx - pw * 0.5 + ins, pcy - ph * 0.5 + ins, pw - ins * 2.0, ph - ins * 2.0))

	_draw_at(tf, pcx, pcy, txt, pfs, C_DIM if plain else C_NUM)


func _draw_empty(w: float, h: float) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.96, 0.93, 0.87, 0.5)
	sb.border_color = C_LINE2
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(int(round(w * CORNER)))
	draw_style_box(sb, Rect2(0, 0, w, h))
	var font := get_theme_default_font()
	draw_string(font, Vector2(0, h * 0.56), "—", HORIZONTAL_ALIGNMENT_CENTER, w, int(w * 0.2), C_LINE2)


func _draw_back(w: float, h: float) -> void:
	_draw_base(w, h)
	if _frame != null:
		draw_texture_rect(_frame, Rect2(0, 0, w, h), false)
		return
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#141b2e")
	sb.border_color = Color("#3a4769")
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(int(round(w * CORNER)))
	draw_style_box(sb, Rect2(0, 0, w, h))
	_draw_at(SERIF_FONT, w * 0.5, h * 0.5, "衍", int(round(w * 0.24)), C_MOON)
