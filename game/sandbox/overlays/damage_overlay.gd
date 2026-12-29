extends Control
## Numbers that rise beside each hit (headshots larger, yellow, with an H), and over every dummy what it has taken so far.
## `damage_reset` sets that back.

const LIFE_SEC: float = 1.1
const RISE: float = 90.0
const MAX_NUMBERS: int = 40
## Quick hits take turns in columns, so that they do not cover each other.
const COLUMNS: int = 4
const COLUMN_WIDTH: float = 34.0
const SIDE: float = 30.0
const HIT_COLOR: Color = Color(1.0, 1.0, 1.0)
const READOUT_SIZE: int = 15

## {at, text, headshot, age, column}, oldest first.
var numbers: Array[Dictionary] = []

var _tools: SandboxTools
var _count: int = 0


func _init(of: SandboxTools) -> void:
	_tools = of
	of.log.damage_recorded.connect(_on_damage)
	of.log.cleared.connect(_on_cleared)


func _on_cleared() -> void:
	numbers.clear()


func _on_damage(event: Dictionary) -> void:
	if event["victim"] == _tools.player: # Their own chest is where the camera is.
		return
	var text: String = str(roundi(event["amount"]))
	numbers.append({"at": event["at"], "text": text + " H" if event["headshot"] else text, "headshot": event["headshot"], "age": 0.0,
			"column": _count % COLUMNS})
	_count += 1
	if numbers.size() > MAX_NUMBERS:
		numbers.pop_front()


func _process(delta: float) -> void:
	if not get_tree().paused:
		for number: Dictionary in numbers:
			number["age"] += delta
		while not numbers.is_empty() and numbers[0]["age"] > LIFE_SEC:
			numbers.pop_front()
	queue_redraw()


func _draw() -> void:
	var camera: Camera3D = get_viewport().get_camera_3d()
	if camera == null:
		return
	for number: Dictionary in numbers:
		if not camera.is_position_behind(number["at"]):
			_draw_number(number, get_number_rect(number, camera.unproject_position(number["at"])))
	for c: Character in _tools.bots.get_all():
		var text: String = get_readout(c)
		if not text.is_empty() and not camera.is_position_behind(c.global_position):
			_draw_readout(camera.unproject_position(c.get_global_transform_interpolated().origin + Vector3.UP * (c.get_hull_height() + 0.25)), text)


## What a dummy has taken, or "" for others and for one that was not hit yet.
func get_readout(c: Character) -> String:
	var taken: Dictionary = _tools.log.get_damage_taken(c)
	if not c.alive or taken["hits"] == 0 or not _tools.bots.get_directives(c).get("dummy", false):
		return ""
	return "LAST %d    TOTAL %d    HITS %d" % [roundi(taken["last"]), roundi(taken["total"]), taken["hits"]]


func get_number_rect(number: Dictionary, point: Vector2) -> Rect2:
	var font_size: int = _get_font_size(number)
	var place: Vector2 = point + Vector2(SIDE + number["column"] * COLUMN_WIDTH, -10.0 - number["age"] * RISE)
	return SandboxOverlays.keep_clear(Rect2(place, Vector2(HudStyle.text_width(number["text"], font_size), font_size)), size, false)


func get_readout_rect(point: Vector2, text: String) -> Rect2:
	var extent: Vector2 = Vector2(HudStyle.text_width(text, READOUT_SIZE) + 16.0, READOUT_SIZE + 8.0)
	return SandboxOverlays.keep_clear(Rect2(point - Vector2(extent.x * 0.5, extent.y), extent), size, true)


func _draw_number(number: Dictionary, rect: Rect2) -> void:
	var alpha: float = clampf((LIFE_SEC - number["age"]) / 0.35, 0.0, 1.0)
	HudStyle.text(self, rect.position + Vector2(0, rect.size.y * 0.8), number["text"], _get_font_size(number),
			Color(HudStyle.HEADSHOT if number["headshot"] else HIT_COLOR, alpha))


func _draw_readout(point: Vector2, text: String) -> void:
	var rect: Rect2 = get_readout_rect(point, text)
	draw_rect(rect, HudStyle.PANEL)
	HudStyle.text(self, rect.position + Vector2(8, READOUT_SIZE + 1), text, READOUT_SIZE, HudStyle.TEXT)


static func _get_font_size(number: Dictionary) -> int:
	return 26 if number["headshot"] else 20
