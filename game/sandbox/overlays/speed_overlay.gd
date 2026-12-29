extends Control
## The player's speed over the ground and up or down, and stamina: at the bottom of the screen, above the stamina bar.

const EXTENT: Vector2 = Vector2(330, 32)
## Above the bottom edge.
const BOTTOM: float = 100.0

var text: String = ""

var _tools: SandboxTools


func _init(of: SandboxTools) -> void:
	_tools = of


func _process(_delta: float) -> void:
	var player: Character = _tools.player
	var now: String = "%.1f m/s    UP %+.1f    STAMINA %d" % [player.get_horizontal_speed(), player.velocity.y if not player.is_on_floor() else 0.0,
			roundi(player.stamina.value)]
	if now != text:
		text = now
		queue_redraw()


func get_text_rect() -> Rect2:
	return Rect2(Vector2((size.x - EXTENT.x) * 0.5, size.y - BOTTOM - EXTENT.y), EXTENT)


func _draw() -> void:
	var rect: Rect2 = get_text_rect()
	HudStyle.draw_panel(self, rect, Game.team_color(_tools.player.team))
	HudStyle.text_centered(self, rect.position + Vector2(rect.size.x * 0.5, 22), text, 18, HudStyle.TEXT)
