class_name HudStyle
extends RefCounted
## Shared look of the HUD: colours, font and the chamfered neon panel.

const FONT: Font = preload("res://assets/fonts/PT_Sans-Web-Bold.ttf")
const PANEL: Color = Color(0.02, 0.035, 0.06, 0.62)
const PANEL_BRIGHT: Color = Color(0.05, 0.1, 0.15, 0.85)
const TEXT: Color = Color(0.9, 0.97, 1.0)
const DIM: Color = Color(0.62, 0.72, 0.8, 0.75)
const DANGER: Color = Color(1.0, 0.22, 0.25)
const HEADSHOT: Color = Color(1.0, 0.85, 0.25)

## How far down the top left corner is taken by the FPS counter and what is under it (`PerfOverlay`), 0 while it is off. What else wants
## that corner goes below. Here, and not there, because `Net` compiles `NetSession` before the autoloads exist.
static var corner_taken: float = 0.0


## Dark panel with two cut corners and a glowing edge along the bottom.
static func draw_panel(on: CanvasItem, rect: Rect2, accent: Color, bright: bool = false) -> void:
	var cut: float = minf(10.0, rect.size.y * 0.25)
	var a: Vector2 = rect.position
	var b: Vector2 = rect.end
	var points: PackedVector2Array = PackedVector2Array([
		Vector2(a.x + cut, a.y), Vector2(b.x, a.y), Vector2(b.x, b.y - cut),
		Vector2(b.x - cut, b.y), Vector2(a.x, b.y), Vector2(a.x, a.y + cut)])
	on.draw_colored_polygon(points, PANEL_BRIGHT if bright else PANEL)
	points.append(points[0])
	on.draw_polyline(points, Color(accent, 0.75 if bright else 0.28), 1.0, true)
	var edge: float = 2.0 if bright else 1.5
	on.draw_line(Vector2(a.x, b.y), Vector2(b.x - cut, b.y), Color(accent, 0.95), edge, true)
	on.draw_line(Vector2(a.x, b.y), Vector2(b.x - cut, b.y), Color(accent, 0.18), edge * 4.0, true)


## `at` is the left end of the baseline.
static func text(on: CanvasItem, at: Vector2, value: String, size: int, color: Color) -> void:
	on.draw_string(FONT, at + Vector2(1, 1), value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0, 0, 0, color.a * 0.6))
	on.draw_string(FONT, at, value, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


static func text_right(on: CanvasItem, at: Vector2, value: String, size: int, color: Color) -> void:
	text(on, at - Vector2(text_width(value, size), 0), value, size, color)


static func text_centered(on: CanvasItem, at: Vector2, value: String, size: int, color: Color) -> void:
	text(on, at - Vector2(text_width(value, size) * 0.5, 0), value, size, color)


static func text_width(value: String, size: int) -> float:
	return FONT.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x


## Weapon silhouette scaled to `width`, vertically centred on `center`.
static func draw_weapon(on: CanvasItem, def: WeaponDef, center: Vector2, width: float, color: Color) -> void:
	if def.icon_polygon.size() < 3:
		text_centered(on, center + Vector2(0, width * 0.08), def.display_name, int(width * 0.2), color)
		return
	var points: PackedVector2Array = PackedVector2Array()
	for p: Vector2 in def.icon_polygon:
		points.append(center + (p - Vector2(50, 20)) * width / 100.0)
	on.draw_colored_polygon(points, color)
