class_name Backdrop
extends Control
## Menu background: a dark sky over a scrolling neon floor grid.

const HORIZON: float = 0.62
const SPEED: float = 0.35

var _time: float = 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(delta: float) -> void:
	_time += delta
	queue_redraw()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), MenuStyle.BACKGROUND)
	var horizon: float = size.y * HORIZON
	for i: int in 24:
		var t: float = i / 24.0
		draw_rect(Rect2(0, horizon - 140.0 * (1.0 - t), size.x, 6), Color(MenuStyle.CYAN, 0.006 * t * 4.0))
	for i: int in 14:
		var depth: float = fposmod(i / 14.0 + _time * SPEED / 14.0, 1.0)
		var y: float = horizon + (size.y - horizon) * depth * depth
		draw_line(Vector2(0, y), Vector2(size.x, y), Color(MenuStyle.CYAN, 0.04 + 0.2 * depth), 1.0, true)
	var vanishing: Vector2 = Vector2(size.x * 0.5, horizon)
	for i: int in range(-12, 13):
		draw_line(vanishing, Vector2(size.x * 0.5 + i * size.x * 0.14, size.y), Color(MenuStyle.CYAN, 0.12), 1.0, true)
	draw_line(Vector2(0, horizon), Vector2(size.x, horizon), Color(MenuStyle.AMBER, 0.55), 1.5, true)
	draw_line(Vector2(0, horizon), Vector2(size.x, horizon), Color(MenuStyle.AMBER, 0.12), 8.0, true)
