class_name HeroBanner
extends Control
## 菜单主视觉横幅：月相夜景封面（cover 裁切）+ 暗色纱罩 + 金线内框 + 标题（对应 HTML 版 .menu-head）。

var title := "衍时纪 · 朔望新章"
var tag := "二十四节气与十二节日"
var title_fs := 34
var tag_fs := 14
var _tex: Texture2D = null


func setup(p_title_fs: int, p_tag_fs: int, height: float) -> void:
	title_fs = p_title_fs
	tag_fs = p_tag_fs
	custom_minimum_size = Vector2(0, height)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var path := "res://assets/menu-hero.jpg"
	if ResourceLoader.exists(path):
		_tex = load(path)
	queue_redraw()


func _draw() -> void:
	var w := size.x
	var h := size.y
	if w < 4.0 or h < 4.0:
		return
	if _tex != null:
		var ts := _tex.get_size()
		var want := w / h
		var src := Rect2(Vector2.ZERO, ts)
		if ts.x / ts.y > want:
			src.size.x = ts.y * want
			src.position.x = (ts.x - src.size.x) * 0.5
		else:
			src.size.y = ts.x / want
			src.position.y = (ts.y - src.size.y) * 0.38
		draw_texture_rect_region(_tex, Rect2(0, 0, w, h), src)
	else:
		draw_rect(Rect2(0, 0, w, h), Color("#0d1220"))
	# 暗色纱罩：上浅下深
	var bands := 12
	for i in range(bands):
		var t := float(i) / float(bands - 1)
		var a := lerpf(0.22, 0.74, t)
		draw_rect(Rect2(0, h * float(i) / float(bands), w, h / float(bands) + 1.0), Color(0.05, 0.07, 0.125, a))
	# 内框金线 + 外框深蓝
	var isb := StyleBoxFlat.new()
	isb.bg_color = Color(0, 0, 0, 0)
	isb.border_color = Color(0.914, 0.804, 0.51, 0.32)
	isb.set_border_width_all(1)
	draw_style_box(isb, Rect2(8, 8, w - 16, h - 16))
	var osb := StyleBoxFlat.new()
	osb.bg_color = Color(0, 0, 0, 0)
	osb.border_color = Color("#2a3450")
	osb.set_border_width_all(2)
	draw_style_box(osb, Rect2(1, 1, w - 2, h - 2))
	# 标题 + 副标
	var font := get_theme_default_font()
	var cy := h * 0.5
	draw_string(font, Vector2(0, cy - tag_fs * 0.3), title, HORIZONTAL_ALIGNMENT_CENTER, w, title_fs, Color("#e9cd82"))
	draw_string(font, Vector2(0, cy + tag_fs * 1.6), tag, HORIZONTAL_ALIGNMENT_CENTER, w, tag_fs, Color(0.94, 0.89, 0.77, 0.88))
