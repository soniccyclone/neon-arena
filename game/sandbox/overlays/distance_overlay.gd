extends Control
## How far away the thing under the crosshair is, below and to the right of it. The same ray as a bullet without spread.

const OFFSET: Vector2 = Vector2(44, 58)
const RANGE: float = 200.0

var text: String = ""

var _tools: SandboxTools


func _init(of: SandboxTools) -> void:
	_tools = of


func _process(_delta: float) -> void:
	var from: Vector3 = _tools.get_look_origin()
	var seen: ShotResult = Hitscan.shoot(_tools.player, from, _tools.get_look_direction(), RANGE)
	var now: String = "%.1f m" % from.distance_to(seen.end) if seen.hit_anything() else ""
	if seen.victim != null:
		now += "   %s%s" % [seen.victim.display_name, ", head" if seen.headshot else ""]
	if now != text:
		text = now
		queue_redraw()


func get_text_rect() -> Rect2:
	return Rect2(size * 0.5 + OFFSET - Vector2(0, 16), Vector2(HudStyle.text_width(text, 17), 20))


func _draw() -> void:
	HudStyle.text(self, size * 0.5 + OFFSET, text, 17, HudStyle.TEXT)
