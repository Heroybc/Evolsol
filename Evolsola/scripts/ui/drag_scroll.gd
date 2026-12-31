class_name DragScroll
extends ScrollContainer
## 触屏/鼠标拖拽滚动（Godot 的 ScrollContainer 在 Web 触屏上不响应滑动）。
## 只在位移超过阈值后接管事件，避免吞掉子按钮的点击。

@export var drag_vertical := true
@export var drag_horizontal := false
@export var threshold := 8.0

var _pressing := false
var _moved := false
var _start_pos := Vector2.ZERO
var _start_v := 0
var _start_h := 0


func _to_canvas(p: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform().affine_inverse() * p


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var pos := Vector2.ZERO
	var press_event := false
	var pressed := false
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pos = _to_canvas(event.position)
		press_event = true
		pressed = event.pressed
	elif event is InputEventScreenTouch:
		pos = _to_canvas(event.position)
		press_event = true
		pressed = event.pressed
	elif event is InputEventMouseMotion and _pressing and (event.button_mask & MOUSE_BUTTON_MASK_LEFT):
		pos = _to_canvas(event.position)
	elif event is InputEventScreenDrag and _pressing:
		pos = _to_canvas(event.position)
	else:
		return

	if press_event:
		if pressed:
			if get_global_rect().has_point(pos):
				_pressing = true
				_moved = false
				_start_pos = pos
				_start_v = scroll_vertical
				_start_h = scroll_horizontal
		elif _pressing:
			var was_moved := _moved
			_pressing = false
			_moved = false
			if was_moved:
				get_viewport().set_input_as_handled()
		return

	if not _pressing:
		return
	var delta := pos - _start_pos
	if not _moved:
		if absf(delta.y) > threshold or absf(delta.x) > threshold:
			_moved = true
	if _moved:
		if drag_vertical:
			scroll_vertical = int(_start_v - delta.y)
		if drag_horizontal:
			scroll_horizontal = int(_start_h - delta.x)
		get_viewport().set_input_as_handled()
